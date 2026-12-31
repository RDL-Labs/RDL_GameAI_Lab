"""Show the same resident view and position before and after lifting crowns."""
import argparse
import json
from math import ceil, dist
from pathlib import Path

from PIL import Image, ImageDraw

from plot import BG, GRAY, INK, S, px, text
from plot_passage import GREEN, RED, exposure


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    directory = parser.parse_args().directory
    summary = json.loads((directory/"result.json").read_bytes())
    replay = json.loads((directory/"replay.json").read_bytes())
    start, end = summary["start"], summary["end"]
    pose = summary["pose"]
    width, height = 1440, 850
    page = Image.new("RGB", px(width, height), BG)
    d = ImageDraw.Draw(page)
    text(d, 40, 53, "Ｃの視界と移動　｜　枝の高さを変えた場合", 31, INK, True)
    text(d, width-40, 54, f"開始から {start:,} 秒　同じ位置・向き", 20, GRAY, align="r")
    for idx, (key, field, title) in enumerate((("before", "old", "変更前"),
                                               ("after", "image", "枝と葉の下端を 0.75 LW 以上に調整"))):
        x = 40+idx*696
        text(d, x, 122, title, 22, INK, True)
        panel = exposure(directory, key)
        page.paste(panel.resize(px(664,166), Image.Resampling.NEAREST), px(x,156))
        d.line(px(x+332,156,x+332,322), fill="white", width=2*S)
        for j, ray in enumerate(pose["directions"]):
            ok = ray[field]
            label = ("左","左前","正面","右前","右")[j]
            cx = x + 66 + j*133
            d.rounded_rectangle(px(cx-62,338,cx+62,386),6*S,fill="#dfefe9" if ok else "#fbe5dc")
            text(d, cx, 362, label+(" ○" if ok else " ×"), 19, GREEN if ok else RED, True, "m")
    text(d, 40, 426, "左右のカメラ画像と、画像から判定した５方向の通行可否。実際の地形では左・左前・右が通行可能。", 19, GRAY)
    text(d, 40, 493, "停止地点からの距離（LW）", 23, INK, True)
    text(d, 1130, 493, "変更前", 19, RED, True)
    text(d, 1280, 493, "変更後", 19, GREEN, True)
    distances = [0]+[dist(step["paths"][2][-1],pose["p"]) for step in replay["resolved"][start:end]]
    peak = max(3, 3*ceil(max(distances)/3))
    d.rectangle(px(96,550,1376,754),fill="white")
    for n in range(4):
        y = 754-68*n
        d.line(px(96,y,1376,y),fill="#cededa",width=S)
        text(d, 77, y, str(n*peak//3), 16, GRAY, align="r")
    for n in range(5):
        x = 96+320*n
        text(d, x, 785, f"{start+n*(end-start)//4:,}", 17, GRAY, align="m")
    d.line(px(96,754,1376,754),fill=RED,width=3*S)
    d.line([px(96+1280*i/(end-start),754-204*v/peak) for i,v in enumerate(distances)],fill=GREEN,width=3*S)
    text(d, 1376, 824, "開始からの LW 秒", 16, GRAY, align="r")
    page.resize((width,height),Image.Resampling.LANCZOS).save(directory/"raised.png")


if __name__ == "__main__":
    main()
