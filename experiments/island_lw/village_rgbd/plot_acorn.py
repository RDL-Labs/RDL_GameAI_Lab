"""Display the RGB grids recorded by acorn_checks.jl in reading order."""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw
from plot import BG, INK, GRAY, S, px, text

report = Path(sys.argv[1])
trace = json.loads(report.read_bytes())["sample"]
photos = json.loads(Path(str(report) + ".rgb.json").read_bytes())
page = Image.new("RGB", px(1248, 674), BG)
draw = ImageDraw.Draw(page)
text(draw, 30, 36, "Ｃの視界　｜　ドングリの採取研修と別の木での実習", 26, INK, True)
text(draw, 30, 88, "教官の実演　　指さしの向きはジェスチャーとして別に伝える", 18, GRAY)
text(draw, 30, 364, "単独試験　　右の木へ接近し、同じ位置で視線を下げる", 18, GRAY)
captions = [("point", "２本の木を見比べる"), ("reach", "教官が手を伸ばす"),
            ("display", "教官の手に実が移る")]
for row in (trace[0], trace[-2], trace[-1]):
    label = {"walk": "接近", "look_down": "足元を確認", "pickup": "拾う"}[row["act"]]
    captions.append((str(row["tick"]), f'{row["tick"]} 秒目　実の候補 {row["nuts"]}　→　{label}'))
for i, (key, label) in enumerate(captions):
    grid = photos[key]
    x, y = 30 + (i % 3) * 402, 110 + (i // 3) * 276
    panel = Image.new("RGB", (len(grid[0]), len(grid)))
    panel.putdata([(c >> 16, (c >> 8) & 255, c & 255) for row in grid for c in row])
    page.paste(panel.resize(px(384, 192), Image.Resampling.NEAREST), px(x, y))
    text(draw, x, y + 214, label, 17, INK, True)
text(draw, 30, 646, "通常 64 × 32 画素　／　注視 128 × 64 画素　　実の候補数は画像のまとまり。採取できた量は１個。", 16, GRAY)
page.resize((page.width // S, page.height // S), Image.Resampling.LANCZOS).save(report.with_suffix(".png"))
