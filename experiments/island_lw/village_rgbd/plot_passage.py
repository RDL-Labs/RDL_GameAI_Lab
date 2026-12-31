"""Show C's recorded candidate directions and diagnostic RGB reconstructions."""
import argparse
from math import cos, radians, sin
import json
from pathlib import Path

from PIL import Image, ImageDraw

from plot import BG, GRAY, INK, S, box, px, text

GREEN, RED, GOLD = "#00785e", "#b8392d", "#995318"


def exposure(directory, name, sec=None):
    # Each RGB grid is indexed by row, then column. No colour normalization.
    stem = name if sec is None else f"{name}_{sec}"
    sample = json.loads((directory / f"{stem}.json").read_bytes())
    width = sample["width"]
    panels = Image.new("RGB", (2 * width, width // 2))
    for side, im in enumerate(sample["images"]):
        rgb = Image.new("RGB", (width, width // 2))
        rgb.putdata([(c >> 16, (c >> 8) & 255, c & 255) for row in im["rgb"] for c in row])
        panels.paste(rgb, (side * width, 0))
    return panels


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    directory = parser.parse_args().directory
    report = json.loads((directory / "passage.json").read_bytes())
    sec = report["stop"]
    by_sec = {s["sec"]: s for s in report["examples"]}
    stop = by_sec[sec]
    tree = report["nearest"]
    width, height = 1700, 1030
    page = Image.new("RGB", px(width, height), BG)
    d = ImageDraw.Draw(page)
    text(d, 46, 49, "Ｃの足が止まった場所", 36, INK, True)
    text(d, 1650, 50, f"四軒村　／　開始から {sec:,} LW 秒", 23, GRAY, True, "r")
    text(d, 47, 102, "同じ立ち位置と向きで、世界の衝突判定と、左右の画像・深度から推定した通り道を比べる。", 22)
    d.rounded_rectangle(px(44, 143, 679, 709), 16*S, fill="#ffffff")
    text(d, 71, 180, "真上から見た幹と身体", 24, INK, True)
    text(d, 650, 181, "上が北", 17, GRAY, align="r")
    cx, cy, scale = 328, 416, 213

    def local(x, z):
        return cx + (x - stop["p"][0]) * scale, cy - (z - stop["p"][1]) * scale

    tx, ty = local(tree["x"], tree["z"])
    d.ellipse(box(tx, ty, (tree["radius"]+.2)*scale), fill="#fbe5dc")
    d.ellipse(box(tx, ty, tree["radius"]*scale), fill="#90613d")
    text(d, tx, ty, "幹", 17, "white", True, "m")
    path = [local(*by_sec[t]["p"]) for t in (sec-2, sec-1, sec)]
    d.line([px(*v) for v in path], fill="#89969f", width=5*S)
    for pt in path[:-1]:
        d.ellipse(box(*pt, 5), fill="#89969f")
    text(d, path[0][0], path[0][1]-24, "直前の２歩", 17, GRAY, align="m")
    for ray in stop["directions"]:
        angle = radians(ray["heading"])
        dx, dy = sin(angle), -cos(angle)
        color = GREEN if ray["probe_clear"] else RED
        d.line(px(cx, cy, cx+scale*dx, cy+scale*dy), fill=color, width=3*S)
        d.ellipse(box(cx+.5*scale*dx, cy+.5*scale*dy, 5), fill=color, outline="white", width=S)
        label = {0:"正面",-90:"左",-45:"左前",45:"右前",90:"右"}[ray["angle"]]
        text(d, cx+(scale+30)*dx, cy+(scale+30)*dy, label, 19, color, True, "m")
    d.ellipse(box(cx, cy, .2*scale), fill=INK)
    text(d, cx, cy, "C", 23, "white", True, "m")
    text(d, 68, 680, "線は１ LW、丸は通常の一歩の判定位置。淡い赤は幹に身体が触れる範囲。", 15, GRAY)
    text(d, 721, 175, "５方向の通行判定", 25, INK, True)
    text(d, 1649, 176, "緑は通行可、赤は通行不可", 18, GRAY, align="r")
    for j, label in enumerate(("左", "左前", "正面", "右前", "右")):
        text(d, 1074+126*j, 236, label, 18, GRAY, True, "m")
    for i, (label, key) in enumerate((("実際の一歩  0.5 LW", "step_clear"),
                                       ("実際の地形  1 LW", "probe_clear"),
                                       ("画像  元の状態", "image"),
                                       ("画像  下層の葉を除く", "leaf_control"),
                                       ("画像  葉と枝を除く", "crown_control"))):
        y = 286 + 62*i
        text(d, 723, y, label, 20, INK, i==2)
        for j, ray in enumerate(stop["directions"]):
            x = 1074 + j*126
            ok = ray[key]
            d.rounded_rectangle(px(x-55, y-25, x+55, y+25), 6*S, fill="#d7ede3" if ok else "#fae0d6")
            text(d, x, y, "通れる" if ok else "不可", 18, GREEN if ok else RED, True, "m")
    text(d, 722, 613, f'目の高さ 0.640 LW　／　葉の下面 {min(stop["heights"]):.3f} LW', 21, GOLD, True)
    text(d, 722, 657, "カメラは葉の内側。見回しても近い面が残り、通れる方向まで塞がって見えた。", 19)
    text(d, 722, 692, "葉と枝を除いた画像は原因の切り分け用。本人の行動には使っていない。", 17, GRAY)
    for i, (label, key, t) in enumerate((("最後の一歩の前", "original", sec-1),
                                         ("停止直後", "original", sec),
                                         ("下層の葉を除く", "without_lower_leaves", sec),
                                         ("下層の葉と枝を除く", "without_lower_crown", sec))):
        x = 45 + i*408
        text(d, x, 772, label, 20, INK, True)
        text(d, x+384, 772, f"{t:,}秒", 16, GRAY, align="r")
        panel = exposure(directory, key, t)
        page.paste(panel.resize(px(384, 96), Image.Resampling.NEAREST), px(x, 810))
        d.line(px(x+192, 810, x+192, 906), fill=BG, width=2*S)
    text(d, 45, 959, "左右の視野を並べたもの。手前の緑は葉、茶色は枝や幹。画像は同じ観測条件で再構成し、元の通行判定との一致を確認。", 18, GRAY)
    page.resize((width, height), Image.Resampling.LANCZOS).save(directory/"passage.png")


if __name__ == "__main__":
    main()
