"""Plot four live 3D village trajectories. Requires Pillow and a Japanese font."""
import argparse
from functools import lru_cache
from hashlib import sha256
import json
from math import floor
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

S = 2
W, H = 1860, 1220
LEFT, TOP = 40, 223
PW, PH, GAP = 430, 340, 20
ROW = 507
INK, GRAY, BG = "#193741", "#456370", "#f6f5ef"
COLORS = ("#1b65a1", "#c3422d", "#007a64", "#7650a2")


@lru_cache(None)
def font(size, bold):
    for name in ("meiryob.ttc" if bold else "meiryo.ttc", "NotoSansCJK-Regular.ttc",
                 "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
                 "/System/Library/Fonts/ヒラギノ角ゴシック W5.ttc"):
        try:
            return ImageFont.truetype(name, S * size)
        except OSError:
            continue
    raise RuntimeError("Install Meiryo or Noto Sans CJK to plot Japanese text.")


def px(*values):
    return tuple(round(S * v) for v in values)


def box(x, y, r):
    return px(x - r, y - r, x + r, y + r)


def text(draw, x, y, value, size=19, color=INK, bold=False, align="l"):
    draw.text(px(x, y), value, fill=color, font=font(size, bold), anchor=align + "m")


def mark(draw, kind, x, y):
    if kind == "fire":
        draw.ellipse(box(x, y, 9), fill="#ffdbae", outline="#a35023", width=S)
        draw.polygon([px(x - 5, y + 4), px(x, y - 7), px(x + 5, y + 4)], "#b84916")
    elif kind == "start":
        draw.rectangle(box(x, y, 9), fill="white", outline=INK, width=2 * S)
    elif kind == "finish":
        draw.ellipse(box(x, y, 6), fill=INK, outline="white", width=S)
    elif kind == "pick":
        draw.polygon([px(x, y - 9), px(x + 8, y), px(x, y + 9), px(x - 8, y)],
                     fill="#ffca38", outline="#623b02", width=S * 2)


def fit(center, runs, i):
    # The two views of one actor share one orthonormal world-to-pixel mapping.
    fx, fz = center
    points = [(fx - 7, fz - 7), (fx + 7, fz + 7)]
    for run in runs:
        for step in run["resolved"]:
            points.extend(step["paths"][i])
    xs, zs = zip(*points)
    mx, mz = (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2
    scale = min((PW - 56) / (max(xs) - min(xs)), (PH - 52) / (max(zs) - min(zs)))
    return scale, lambda x, z: (PW / 2 + (x - mx) * scale, PH / 2 - (z - mz) * scale)


def panel(geom, center, run, i, projection):
    scale, xy = projection
    panel = Image.new("RGB", px(PW, PH), "#fafcf8")
    draw = ImageDraw.Draw(panel)
    fx, fy = xy(*center)
    for a, n in ((fx, PW), (fy, PH)):
        spacing = 5 * scale
        for k in range(-floor(a / spacing), 1 + floor((n - a) / spacing)):
            v = a + k * spacing
            line = (v, 0, v, PH) if n == PW else (0, v, PW, v)
            draw.line(px(*line), fill="#e8eee9", width=S)
    draw.ellipse(box(fx, fy, scale * 1.25), fill="#ffe9ca")
    for degree in range(0, 360, 12):
        draw.arc(box(fx, fy, scale * 6), degree, degree + 6, "#b5ae9b", width=S)
    for obstacle in geom["obstacles"]:
        if obstacle["kind"] == "house":
            continue
        p = xy(obstacle["x"], obstacle["z"])
        color = "#bcd2bc" if obstacle["kind"] == "tree" else "#cdd1cc"
        draw.ellipse(box(*p, max(1, scale * obstacle["radius"])), fill=color)
    for dx, dz in geom["layout"]["houses"].values():
        p = xy(center[0] + dx, center[1] + dz)
        draw.ellipse(box(*p, scale * .82), fill="#e9d9bb", outline="#bfa376", width=S)

    last = run["resolved"][-1]["paths"][i][-1]
    route = [step["paths"][i] for step in run["resolved"]]
    dark = bytes.fromhex(COLORS[i][1:])
    for t, path in enumerate(route):
        # Keep the sub-second contact solver's vertices, including turns.
        if path[0] == path[-1] and len(path) == 2:
            continue
        fade = .55 * (1 - t / len(route))
        color = tuple(round(c + (255 - c) * fade) for c in dark)
        draw.line([px(*xy(*p)) for p in path], fill=color, width=3 * S)
    mark(draw, "fire", fx, fy)
    mark(draw, "start", *xy(*route[0][0]))
    for event in run["people"][i]["pickups"]:
        mark(draw, "pick", *xy(event["x"], event["z"]))
    mark(draw, "finish", *xy(*last))
    draw.rectangle(px(0, 0, PW - 1, PH - 1), outline="#c6d5d0", width=S)
    return panel


def counts(person):
    trips = person["trips"]
    returns = sum(t["arrival"] is not None for t in trips)
    return len(person["pickups"]), returns, len(trips), person["unloaded"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("geometry", "baseline", "rgbd", "output"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    blob = args.geometry.read_bytes()
    geom = json.loads(blob)
    runs = [json.loads(file.read_bytes()) for file in (args.baseline, args.rgbd)]
    fire, = [o for o in geom["obstacles"] if o["kind"] == "fire"]
    center = (fire["x"], fire["z"])
    for run in runs:
        if run["geometry_sha"] != sha256(blob).hexdigest() or run["layout"] != geom["layout"]:
            raise ValueError("Mismatched village geometry")
        if len(run["resolved"]) != run["seconds"] or [p["actor"] for p in run["people"]] != [
                "npc_a", "npc_b", "npc_c", "npc_d"]:
            raise ValueError("Expected a complete four-person trial")
    if any(runs[0][key] != runs[1][key] for key in ("seconds", "seed", "source_sha")):
        raise ValueError("Trial input, duration and seed must match")
    if runs[0]["trial"][0]["positions"] != runs[1]["trial"][0]["positions"]:
        raise ValueError("Door positions differ between runs")
    seconds = runs[0]["seconds"]
    image = Image.new("RGB", px(W, H), BG)
    draw = ImageDraw.Draw(image)
    text(draw, LEFT, 51, f"四軒村の探索と帰還　｜　{seconds} 秒の移動記録", 35, bold=True)
    for x, k, label in [(1090, "start", "出発位置"), (1260, "finish", "終了位置"),
                        (1430, "fire", "焚き火"), (1580, "pick", "採取成功")]:
        mark(draw, k, x, 51)
        text(draw, x + 19, 51, label, 20)
    text(draw, LEFT, 102, "北が上。上下の地図は同じ範囲で、経路は時間とともに濃くなる。点線は焚き火から 6 LW、橙の範囲は帰還圏。", 20, GRAY)
    text(draw, W - LEFT, 102, f"SEED  {runs[0]['seed']}", 19, GRAY, True, "r")

    maps = [fit(center, runs, i) for i in range(4)]
    for row, (run, name) in enumerate(zip(runs, ("従来の視覚", "3D画像と深度"))):
        y = TOP + row * ROW
        draw.line(px(LEFT, y - 91, W - LEFT, y - 91), fill="#c7d4d1", width=S)
        text(draw, LEFT, y - 62, name, 26, bold=True)
        pick, ret, trips, stored = map(sum, zip(*(counts(p) for p in run["people"])))
        loaded = sum(t["arrival"] is not None and t["load"] > 0
                     for p in run["people"] for t in p["trips"])
        text(draw, W - LEFT, y - 62, f"採取  {pick} 個　　　帰還  {ret} / {trips} 回　（うち食料あり  {loaded} 回）　　　荷下ろし  {stored} 個", 22, INK, True, "r")
        for i, p in enumerate(run["people"]):
            x = LEFT + i * (PW + GAP)
            text(draw, x, y - 23, p["actor"][-1].upper(), 24, COLORS[i], True)
            text(draw, x + 39, y - 22, f"最遠  {p['maximum_lw']:.1f} LW", 16, GRAY)
            bar = 5 * maps[i][0]
            draw.line(px(x + PW - bar, y - 23, x + PW, y - 23), fill=INK, width=S * 2)
            text(draw, x + PW - bar - 10, y - 22, "5 LW", 16, GRAY, align="r")
            image.paste(panel(geom, center, run, i, maps[i]), px(x, y))
            pick, ret, trips, stored = counts(p)
            text(draw, x + PW / 2, y + PH + 27, f"採取 {pick} 個　 帰還 {ret} / {trips} 回　 入庫 {stored} 個", 19, INK, True, "m")
    draw.line(px(LEFT, H - 89, W - LEFT, H - 89), fill="#c7d4d1", width=S)
    text(draw, LEFT, H - 61, "帰還は食料目的で 6 LW の外を移動した後、1.25 LW 以内に戻った回数。分母は外出回数。最遠距離は焚き火から測定。", 19, GRAY)
    text(draw, LEFT, H - 29, "淡い茶色の円は家、緑は樹木、灰色は岩や設備。同じ場所での複数の採取は印が重なる。", 18, GRAY)
    image.resize((W, H), Image.Resampling.LANCZOS).save(args.output)


if __name__ == "__main__":
    main()
