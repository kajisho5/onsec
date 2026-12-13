#!/usr/bin/env python3
"""iPhone アプリ（ios/）に入れる書体を作る。

Web 版と同じ書体ファイル（web/src/appearance/fontCatalog.ts が読む @fontsource と dseg の配布物）を使う。
- DSEG は配布物の .ttf をそのまま写す。
- @fontsource の .woff2 は、圧縮をほどいて .ttf に戻す（中身の字形は変えない）。
書体の一覧（種類・名前・太さの範囲）は fontCatalog.ts から読み、ios/App/Appearance/FontCatalog.swift を作る。

使い方：fonttools と brotli の入った Python で
  python3 scripts/ios-fonts.py
"""
import json
import re
import shutil
import sys
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "web/src/appearance/fontCatalog.ts"
OUT_DIR = ROOT / "ios/Fonts"
SWIFT = ROOT / "ios/OnSecCore/Sources/OnSecCore/FontCatalog.swift"
NM = ROOT / "node_modules"

# 前から読み込んでいる4書体（fontCatalog.ts では preloaded。場所は main.ts と fonts.css）
PRELOADED = {
    "Inter": [("100 900", "@fontsource-variable/inter/files/inter-latin-wght-normal.woff2")],
    "Noto Sans JP": [("100 900", "@fontsource-variable/noto-sans-jp/files/noto-sans-jp-latin-wght-normal.woff2")],
    "JetBrains Mono": [("100 800", "@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-wght-normal.woff2")],
    # fonts.css の決まり：100〜349 は Light、350〜549 は Regular、550〜900 は Bold
    "DSEG7": [
        ("100 349", "dseg/fonts/DSEG7-Classic/DSEG7Classic-Light.woff2"),
        ("350 549", "dseg/fonts/DSEG7-Classic/DSEG7Classic-Regular.woff2"),
        ("550 900", "dseg/fonts/DSEG7-Classic/DSEG7Classic-Bold.woff2"),
    ],
}
CAT_EN = {
    "標準": "Standard", "細長い": "Condensed", "近未来": "Futuristic", "等幅": "Monospace",
    "明朝・セリフ": "Serif", "丸い": "Rounded", "ドット・7セグ": "Dot / 7-seg",
}


def slug(s: str) -> str:
    return re.sub(r"[^0-9A-Za-z]+", "-", s).strip("-")


def parse_catalog():
    src = CATALOG.read_text(encoding="utf-8")
    imports = dict(re.findall(r"import (f\d+) from '([^']+)\?url';", src))
    cats = re.search(r"FONT_CATS = \[([^\]]+)\]", src).group(1)
    cat_order = re.findall(r"'([^']+)'", cats)
    fonts = []
    for m in re.finditer(r"\{ id: '([^']+)', label: '([^']+)', cat: '([^']+)', (preloaded: true|faces: \[(.*?)\]) \}", src):
        fid, label, cat, rest, faces_src = m.groups()
        if rest.startswith("preloaded"):
            faces = PRELOADED[fid]
        else:
            faces = [(w, imports[f]) for w, f in re.findall(r"\{ weight: '([^']+)', url: (f\d+) \}", faces_src)]
        fonts.append({"id": fid, "label": label, "cat": cat, "faces": faces})
    return cat_order, fonts


def convert(src: Path, dest: Path) -> None:
    """dseg は元の .ttf を写す。fontsource の .woff2 は圧縮をほどいて .ttf にする"""
    ttf = src.with_suffix(".ttf")
    if "/dseg/" in str(src) and ttf.exists():
        shutil.copyfile(ttf, dest)
        return
    f = TTFont(src)
    f.flavor = None
    f.save(dest)


def names(path: Path):
    f = TTFont(path)
    name = f["name"]
    ps = name.getDebugName(6)
    family = name.getDebugName(16) or name.getDebugName(1)
    axis = None
    if "fvar" in f:
        for a in f["fvar"].axes:
            if a.axisTag == "wght":
                axis = (a.minValue, a.maxValue)
    weight = f["OS/2"].usWeightClass
    return ps, family, axis, weight


def main() -> int:
    cat_order, fonts = parse_catalog()
    if len(fonts) != 47:
        print(f"書体の数が想定と違います: {len(fonts)}", file=sys.stderr)
        return 1
    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True)
    rows = []
    for font in fonts:
        faces = []
        for w, rel in font["faces"]:
            src = NM / rel
            lo, _, hi = w.partition(" ")
            lo_i, hi_i = int(lo), int(hi or lo)
            file = f"{slug(font['id'])}-{lo_i}" + (f"-{hi_i}" if hi_i != lo_i else "") + ".ttf"
            convert(src, OUT_DIR / file)
            ps, family, axis, weight = names(OUT_DIR / file)
            faces.append({"file": file, "min": lo_i, "max": hi_i, "ps": ps, "family": family, "axis": axis, "weight": weight})
        rows.append({**font, "faces": faces})

    # ライセンス文（どれも SIL Open Font License 1.1）
    lic = OUT_DIR / "LICENSES"
    lic.mkdir()
    for f in ("fonts-OFL.txt", "DSEG-LICENSE.txt"):
        shutil.copyfile(ROOT / "web/public/licenses" / f, lic / f)

    def sw(s: str) -> str:
        return json.dumps(s, ensure_ascii=False)

    lines = [
        "// このファイルは scripts/ios-fonts.py が作る。手で直さない（書体の一覧は web/src/appearance/fontCatalog.ts）。",
        "",
        "/// 書体の種類（id は日本語のまま。Web と同じ）",
        "public enum FontCat: String, CaseIterable, Sendable {",
    ]
    for c in cat_order:
        lines.append(f"    case {slug(CAT_EN[c]).replace('-', '').lower()} = {sw(c)}")
    lines += [
        "",
        "    public var label: String {",
        "        switch self {",
    ]
    for c in cat_order:
        lines.append(f"        case .{slug(CAT_EN[c]).replace('-', '').lower()}: L({sw(c)}, {sw(CAT_EN[c])})")
    lines += [
        "        }",
        "    }",
        "}",
        "",
        "extension FontDef {",
        "    /// 同梱の47書体（Web と同じ並び）",
        "    public static let all: [FontDef] = [",
    ]
    for r in rows:
        faces = ", ".join(
            "FontFace(file: {f}, minWeight: {mn}, maxWeight: {mx}, postScriptName: {ps}, weightAxis: {ax})".format(
                f=sw(x["file"]), mn=x["min"], mx=x["max"], ps=sw(x["ps"]),
                ax=("nil" if x["axis"] is None else f"{x['axis'][0]:g}...{x['axis'][1]:g}"),
            )
            for x in r["faces"]
        )
        cat = slug(CAT_EN[r["cat"]]).replace("-", "").lower()
        lines.append(f"        FontDef(id: {sw(r['id'])}, label: {sw(r['label'])}, cat: .{cat}, faces: [{faces}]),")
    lines += ["    ]", "}", ""]
    SWIFT.parent.mkdir(parents=True, exist_ok=True)
    SWIFT.write_text("\n".join(lines), encoding="utf-8")
    total = sum(p.stat().st_size for p in OUT_DIR.glob("*.ttf"))
    print(f"{len(rows)} 書体、{sum(len(r['faces']) for r in rows)} ファイル、合計 {total / 1024:.0f} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
