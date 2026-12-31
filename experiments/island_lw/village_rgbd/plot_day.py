"""Plot one GPU village day from recorded paths and the verified day report."""
import argparse
from hashlib import sha256
import json
from math import dist
from pathlib import Path

from PIL import Image, ImageDraw

from plot import BG, COLORS, GAP, GRAY, INK, LEFT, PW, S, W, box, fit, mark, panel, px, text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    directory = parser.parse_args().directory
    blob = (directory / "geometry.json").read_bytes()
    geom = json.loads(blob)
    run = json.loads((directory / "gpu.json").read_bytes())
    report = json.loads((directory / "day_summary.json").read_bytes())
    if run["geometry_sha"] != sha256(blob).hexdigest() or run["layout"] != geom["layout"]:
        raise ValueError("Mismatched village geometry")
    day = run["seconds"]
    center = report["hearthLW"]
    if day != 17280 or len(run["resolved"]) != day or report["timing"]["seconds"] != day:
        raise ValueError("Expected a complete village day")
    height = 1110
    image = Image.new("RGB", px(W, height), BG)
    draw = ImageDraw.Draw(image)
    text(draw, LEFT, 50, "四軒村の１日   ｜   ４人の移動と採取", 34, INK, True)
    for x, name, label in [(950, "start", "出発位置"), (1130, "fire", "中央焚き火"),
                           (1340, "pick", "採取"), (1490, "finish", "終了位置")]:
        mark(draw, name, x, 48)
        text(draw, x + 20, 49, label)
    text(draw, LEFT, 98, "地図は各自の行動範囲に合わせて拡大。格子は５ LW 間隔、軌跡は後になるほど濃い色。", 19, GRAY)
    for i, actor in enumerate(report["actors"]):
        if actor["actor"] != run["people"][i]["actor"]:
            raise ValueError("Mismatched actor")
        x = LEFT + i * (PW + GAP)
        text(draw, x, 148, "ABCD"[i], 29, COLORS[i], True)
        text(draw, x + 49, 149, f'採取 {actor["harvested"]}　荷あり帰還 {actor["loaded"]}　入庫 {actor["unloaded"]}', 19, INK, True)
        image.paste(panel(geom, center, run, i, fit(center, [run], i)), px(x, 177))
    text(draw, LEFT, 572, "中央焚き火からの距離", 26, INK, True)
    text(draw, 370, 574, "４人共通の縦軸。各段の下端が中央、上端が最遠距離。", 18, GRAY)
    mark(draw, "pick", 1000, 572)
    text(draw, 1022, 574, "採取")
    draw.ellipse(box(1150, 572, 6), fill="#007a64")
    text(draw, 1168, 574, "荷あり帰還")
    draw.rectangle(px(1350, 560, 1384, 583), fill="#dfe6ef")
    text(draw, 1394, 574, "夜間（視覚に減光なし）")
    peak = max(1, max(a["maxHearthDistanceLW"] for a in report["actors"]))

    def tx(sec):
        return 179 + (W - 219) * sec / day

    for i, actor in enumerate(report["actors"]):
        top = 615 + i * 103
        base = top + 85
        draw.rectangle(px(tx(0), top, tx(day), base), fill="white")
        draw.rectangle(px(tx(11520), top, tx(day), base), fill="#dfe6ef")
        text(draw, LEFT, top + 42, "ABCD"[i], 25, COLORS[i], True)
        text(draw, 162, top + 8, f"{peak:.1f} LW", 15, GRAY, align="r")
        text(draw, 162, base - 7, "0", 15, GRAY, align="r")
        for t in range(0, day + 1, 2880):
            draw.line(px(tx(t), top, tx(t), base), fill="#cbd8d9", width=S)
            if i == 3:
                text(draw, tx(t), base + 23, f"{t:,}", 16, GRAY, align="m")
        points = [run["resolved"][0]["paths"][i][0]]
        points.extend(s["paths"][i][-1] for s in run["resolved"])
        ys = [base - 85 * dist(p, center) / peak for p in points]
        draw.line([px(tx(t), y) for t, y in enumerate(ys)], fill=COLORS[i], width=S * 2)
        for p in actor["pickups"]:
            mark(draw, "pick", tx(p["t"]), ys[p["t"]])
        for trip in actor["tripLog"]:
            t = trip["arrival"]
            if t and trip["load"] > 0:
                draw.ellipse(box(tx(t), ys[t], 5), fill="#007a64", outline="white", width=S)
    text(draw, LEFT, height - 27, "横軸は開始からの LW 秒。入庫は今回採取した品のうち、実際に荷下ろしした個数。", 17, GRAY)
    image.resize((W, height), Image.Resampling.LANCZOS).save(directory / "day.png")


if __name__ == "__main__":
    main()
