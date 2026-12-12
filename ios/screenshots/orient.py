"""シミュレーターの画面写真の向きを直す（標準ライブラリと sips だけ。Mac の CI で動く）。
使い方：orient.py <入力> <出力> <landscape|portrait>
横向きの画面を撮ると縦長の画像になることがあるので、横向きのときは横長になるよう 90 度回す。"""
import shutil
import struct
import subprocess
import sys

src, dst, orient = sys.argv[1:4]
with open(src, "rb") as f:
    head = f.read(24)
w, h = struct.unpack(">II", head[16:24])
shutil.copyfile(src, dst)
if orient == "landscape" and h > w:
    # 右に倒した向き（ホームボタン側が右）として、反時計回りに 90 度
    subprocess.run(["sips", "--rotate", "270", dst], check=True, capture_output=True)
elif orient == "portrait" and w > h:
    subprocess.run(["sips", "--rotate", "90", dst], check=True, capture_output=True)
with open(dst, "rb") as f:
    head = f.read(24)
print(dst, *struct.unpack(">II", head[16:24]))
