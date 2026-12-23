"""App Store の「検索結果」の画像と「ヘッダー」の動画を API で入れる（iOS 27 からの creative assets）。
docs/appstore/creative/out/<言語>/search.png（3840×2560）・header.mp4（3840×1646、5〜30 秒）を、提出の準備中のバージョンの各言語に置く。
作るのは scripts/appstore/creative.cjs。いま置いてある分は入れ替える。
同じ中身のファイルは上げ直さずに使い回す（公開したバージョンが使っている分は消せないので、消さずに残す）。何回動かしても大丈夫。.github/workflows/appstore-prepare.yml から動く。

元は kajisho5/runway の templates/appstore/asc_creative.py（画像だけ）。ここでは動画も入れられるようにした。
環境変数：ASC_KEY_ID・ASC_ISSUER_ID・ASC_KEY_P8_BASE64（Secrets）。
出典：https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library
      https://developer.apple.com/documentation/appstoreconnectapi/uploading-and-managing-video-assets"""

import hashlib, json, os, time, base64, urllib.error, urllib.parse, urllib.request
import jwt   # pip install pyjwt cryptography

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.seventhwell.onsec"


def key_pem():
    raw = os.environ["ASC_KEY_P8_BASE64"].strip()
    return raw if "BEGIN PRIVATE KEY" in raw else base64.b64decode(raw).decode()


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now - 30, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      key_pem(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})


def call(method, path, body=None, params=None):
    url = (path if path.startswith("http") else API + path) + ("?" + urllib.parse.urlencode(params) if params else "")
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            errs = json.loads(raw).get("errors", [])
            msg = " / ".join(f"{x.get('code')}: {x.get('detail') or x.get('title')}" for x in errs)
        except Exception:
            msg = raw[:300]
        return e.code, {"error": msg}


def app_id():
    return call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})[1]["data"][0]["id"]

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "docs/appstore/creative/out"
KINDS = {"header.mp4": "PRODUCT_PAGE_HEADER_ASSET", "search.png": "APP_STORE_SEARCH_RESULTS_ASSET"}
# 掲載の中身を変えられるバージョンの状態（承認済み・審査中には置けない）
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}
# 処理が終わっていて、差し戻しも保管（archive）もされていない状態（scripts/asc_appstore.py の ASSET_USABLE と同じ）
USABLE = {"COMPLETE", "PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "ACCEPTED", "APPROVED"}
POSTER = "00:00:01:15"   # 動画が動く前に見える絵（時計と見出しの場面）


def library_type(f):
    """（アセットライブラリの種類、パスの最後、置き場所での関係の名前）"""
    return ("appAssetLibraryVideos", "videos", "video") if f.suffix == ".mp4" else ("appAssetLibraryImages", "images", "image")


def must(res, what):
    status, body = res
    if status >= 300:
        sys.exit(f"できなかった：{what}（{status} {body.get('error')}）")
    return body


def groups_for(ref, ptype, spec):
    """この置き場所（ptype）で、この画像の仕様（spec）を受け付ける枠の名前を返す。"""
    entry = next((e for e in ref.get("placementTypes", []) if ptype in [v for v in e.values() if isinstance(v, str)]), None)
    if not entry:
        sys.exit(f"Apple の一覧に {ptype} がない（このアプリではまだ使えない）")
    out = []
    for m in entry.get("specMappings", []):
        names = [v for v in m.values() if isinstance(v, str)]
        specs = next((v for v in m.values() if isinstance(v, list)), [])
        if spec in specs and names:
            out.append(names[0])
    if not out:
        sys.exit(f"{ptype}：この画像の仕様を受け付ける枠がない\n{json.dumps(entry, ensure_ascii=False)[:1500]}")
    return out


def upload(lib, f, lang):
    """このファイルのアセットの id と仕様（spec）を返す。同じ中身がライブラリにあれば、それを使う。"""
    data = f.read_bytes()
    kind, path, _ = library_type(f)
    name = f"creative {f.stem} {lang} {hashlib.md5(data).hexdigest()[:12]}"
    found = None
    for o in must(call("GET", f"/v1/appAssetLibraries/{lib}/{path}", params={"filter[referenceName]": name, "limit": 50}), "上げてある分を読む")["data"]:
        if o["attributes"].get("referenceName") != name:
            continue
        if o["attributes"]["state"] in ("AWAITING_UPLOAD", "FAILED"):   # 前の実行が途中で止まった分
            must(call("DELETE", f"/v1/{kind}/{o['id']}"), "上げかけの分を消す")
        else:
            found = o["id"]
    if found:
        print(f"{lang}：{f.name} は上げてあるものを使う")
    else:
        attrs = {"fileName": f"{lang}-{f.name}", "fileSize": len(data), "category": "CREATIVE_ASSETS", "referenceName": name}
        if f.suffix == ".mp4":
            attrs["previewFrameTimeCode"] = POSTER
        asset = must(call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": attrs,
                     "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": lib}}}}}), f"{lang} {f.name} の場所を取る")["data"]
        found = asset["id"]
        for op in asset["attributes"]["uploadOperations"]:
            req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                         headers={h["name"]: h["value"] for h in op["requestHeaders"]})
            with urllib.request.urlopen(req, timeout=180):
                pass
        must(call("PATCH", f"/v1/{kind}/{found}", {"data": {"type": kind, "id": found, "attributes": {"uploaded": True}}}), f"{lang} {f.name} を確定する")
    for _ in range(150):
        a = must(call("GET", f"/v1/{kind}/{found}"), f"{f.name} の状態を読む")["data"]["attributes"]
        if a["state"] in USABLE:
            return found, a["specId"]
        if a["state"] not in ("AWAITING_UPLOAD", "UPLOAD_COMPLETE"):
            sys.exit(f"{lang} {f.name}：使えない状態（{a['state']}、{a.get('stateDetails')}）")
        time.sleep(6)
    sys.exit(f"{lang} {f.name}：15 分待っても処理が終わらない（状態 {a['state']}）")


def main():
    versions = must(call("GET", f"/v1/apps/{app_id()}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5}), "バージョンを読む")["data"]
    ver = next((v for v in versions if v["attributes"]["appStoreState"] in EDITABLE), None)
    if not ver:
        sys.exit("提出の準備中のバージョンがない")
    lib = must(call("GET", f"/v1/apps/{app_id()}/assetLibrary"), "アセットライブラリを読む")["data"]["id"]
    ref = must(call("GET", "/v1/appAssetLibraryRefData", params={"fields[appAssetLibraryRefData]": "placementTypes", "filter[placementTypes]": ",".join(KINDS.values())}),
               "Apple の一覧を読む")["data"]
    ref = (ref[0] if isinstance(ref, list) else ref)["attributes"]
    locs = must(call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations"), "言語を読む")["data"]
    for loc in locs:
        lang = loc["attributes"]["locale"]
        for name, ptype in KINDS.items():
            f = ROOT / lang / name
            if not f.is_file():
                sys.exit(f"{lang}：{f} がない")
            kind, _, rel = library_type(f)
            asset, spec = upload(lib, f, lang)
            group = groups_for(ref, ptype, spec)
            # 枠に入るのは1つなので、いまの分を外してから置く
            for o in must(call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/placements", params={"filter[placementType]": ptype}), "いまの置き場所を読む")["data"]:
                must(call("DELETE", f"/v1/appAssetLibraryPlacements/{o['id']}"), "いまの置き場所を外す")
            p = must(call("POST", "/v1/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
                     "attributes": {"placementType": ptype, "placementGroup": group[0]},
                     "relationships": {rel: {"data": {"type": kind, "id": asset}},
                                       "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}}), f"{lang} {name} を置く")["data"]
            print(f"{lang}：{name} を入れた（{ptype}・枠 {group[0]}・状態 {p['attributes']['state']}）")


if __name__ == "__main__":
    main()
