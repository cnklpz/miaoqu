"""Run with: python -I asset-scripts/build.py [--check-only]."""
import argparse
import json
import math
from pathlib import Path
import re
import sys
import wave

# Isolated Python omits the script directory from sys.path.
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from animals import bird, bug, butterfly, fish, hole, mouse
from props import effect, feather, treat, yarn
from scenes import background, cover, icon
from sound import FADE, LOOPS, RATE, TARGET, write_sound


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
BACKGROUND = ("wood", "grass", "pond", "carpet")
OPAQUE = {f"images/bg/bg_{kind}.png" for kind in BACKGROUND} | {"images/icon/app_icon.png"}


def expand(pattern):
    variants = re.search(r"\{([^}]+)\}", pattern)
    if variants:
        return [pattern[:variants.start()]+key+pattern[variants.end():]
                for key in variants[1].split(",")]
    series = re.search(r"(\d+)\.\.(\d+)", pattern)
    if series:
        return [pattern[:series.start()]+str(i)+pattern[series.end():]
                for i in range(int(series[1]), int(series[2])+1)]
    return [pattern]


def read_plan():
    plan = (ROOT/"PLAN.md").read_text(encoding="utf-8-sig")
    spec = re.split(r"^## 6\.[^\n]*\n", plan, maxsplit=1, flags=re.M)[1]
    spec = re.split(r"^## 7\.", spec, maxsplit=1, flags=re.M)[0]
    image_spec = {}
    for paths, width, height in re.findall(r"^\|([^|]*`[^|]*)\|\s*(\d+)×(\d+)\s*\|", spec, re.M):
        for pattern in re.findall(r"`([^`]+\.png)`", paths):
            for path in expand(pattern):
                image_spec[f"images/{path}"] = (int(width), int(height))
    audio_spec = [f"audio/{name}" for pattern in re.findall(r"`([^`]+\.wav)`", spec)
                  for name in expand(pattern)]
    if not image_spec or not audio_spec:
        raise ValueError("无法解析 PLAN.md 第 6 节素材清单")
    return image_spec, audio_spec


def image_jobs():
    jobs = {}

    def single(path, render, facing=None, anchor=(.5, .5)):
        jobs[path] = (render, 1, None, facing, anchor, None, None)

    def strip(group, count, fps, facing, render, anchor=(.5, .5)):
        for i in range(count):
            jobs[f"{group}_{i}.png"] = (lambda i=i: render(i), count, fps, facing, anchor, group, i)

    strip("mouse/mouse_run", 4, 14, "right", mouse, (.55, .54))
    single("mouse/mouse_idle.png", lambda: mouse(None), "right", (.55, .54))
    single("mouse/mouse_hole.png", hole, anchor=(.50, .86))
    for kind in ("gold", "koi", "blue"):
        strip(f"fish/fish_{kind}", 4, 10, "right", lambda i, kind=kind: fish(kind, i), (.61, .50))
    for kind in ("ladybug", "beetle"):
        strip(f"bug/{kind}", 2, 12, "up", lambda i, kind=kind: bug(kind, i))
    single("bug/ladybug_fly.png", lambda: bug("ladybug", flying=True), "up")
    strip("butterfly/butterfly", 4, 12, "up", butterfly, (.50, .48))
    strip("bird/bird_fly", 4, 12, "right", bird, (.52, .55))
    single("bird/bird_stand.png", lambda: bird("stand"), "right", (.52, .55))
    single("bird/bird_peck.png", lambda: bird("peck"), "right", (.52, .55))
    single("feather/feather.png", feather, "up", (.50, .00))
    single("toys/yarn_ball.png", yarn, anchor=(.50, .475))
    single("toys/treat.png", treat, "right")
    for name in ("paw_print", "sparkle", "ripple", "splash"):
        single(f"fx/{name}.png", lambda name=name: effect(name), "up" if name == "paw_print" else None)
    for kind in BACKGROUND:
        single(f"bg/bg_{kind}.png", lambda kind=kind: background(kind))
    covers = {
        "mouse": "mouse/mouse_run_1.png", "fish": "fish/fish_gold_0.png", "laser": None,
        "bug": "bug/ladybug_0.png", "butterfly": "butterfly/butterfly_0.png",
        "bird": "bird/bird_stand.png", "feather": "feather/feather.png", "yarn": "toys/yarn_ball.png",
    }
    for kind, source in covers.items():
        def card(kind=kind, source=source):
            def read(key):
                with Image.open(ASSETS/"images"/key) as image:
                    return image.copy()
            return cover(kind, read(source) if source else None,
                         read("fish/fish_blue_2.png") if kind == "fish" else None)
        single(f"menu/cover_{kind}.png", card)
    single("icon/app_icon.png", icon, "up")
    single("icon/app_icon_fg.png", lambda: icon(True), "up")
    return {"images/"+path: job for path, job in jobs.items()}


def metadata(relative, dims, job):
    _, count, fps, facing, anchor, group, index = job
    return dict(path="assets/"+relative, width=dims[0], height=dims[1],
                frames=count, fps=fps, facing=facing,
                anchor={"x": anchor[0], "y": anchor[1]}, group=group, frame=index)


def save(path, im):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, compress_level=7)


def image_check(im, path, dims):
    assert im.format == "PNG" and im.size == dims and im.mode == "RGBA", (path, im.size, im.mode)
    alpha = im.getchannel("A")
    assert alpha.getextrema() == ((255, 255) if path in OPAQUE else (0, 255)), path
    if path.endswith("app_icon_fg.png"):
        bounds = alpha.point(lambda a: 255 if a >= 8 else 0).getbbox()
        margin = math.ceil(im.width*.17)
        assert all(margin <= edge <= im.width-margin for edge in bounds), bounds
    if path.endswith("feather.png"):
        assert alpha.getpixel((128, 4)) > 200, "feather attachment"
    if path.startswith("images/fx/"):
        pixels = np.asarray(im)
        assert (pixels[pixels[..., 3] > 0, :3] == 255).all(), path


def seam_stats(im):
    pixel = np.asarray(im.convert("RGB"), dtype=np.float32)
    # Compare wrap steps against the step distribution within the same texture.
    scores = []
    for axis in (1, 0):
        error = np.mean(np.abs(np.take(pixel, 0, axis)-np.take(pixel, -1, axis)))
        steps = np.mean(np.abs(np.diff(pixel, axis=axis)), axis=tuple(i for i in range(3) if i != axis))
        scores.append((float(error), float(np.percentile(steps, 97))))
    return scores


def font(size):
    return ImageFont.truetype("C:/Windows/Fonts/consola.ttf", size)


def contact_sheet(image_spec, tile_previews):
    cell_w, cell_h, cols = 204, 158, 6
    rows = math.ceil(len(image_spec)/cols)
    width = cols*cell_w+36
    height = rows*cell_h+330
    sheet = Image.new("RGB", (width, height), "#151e2a")
    d = ImageDraw.Draw(sheet)
    font_small, font_big = font(14), font(24)
    d.text((24, 18), f"CAT TEASER / {len(image_spec)} IMAGES", font=font_big, fill="#eef3fa")
    for i, path in enumerate(image_spec):
        x, y = 24+(i%cols)*cell_w, 54+(i//cols)*cell_h
        with Image.open(ASSETS/path) as sprite:
            sprite.thumbnail((cell_w-15, 124), Image.Resampling.LANCZOS)
            area = Image.new("RGB", (cell_w-15, 124), "#414d5e")
            checker = ImageDraw.Draw(area)
            for yy in range(0, area.height, 12):
                for xx in range(0, area.width, 12):
                    if (xx//12+yy//12)%2:
                        checker.rectangle((xx, yy, xx+11, yy+11), fill="#586577")
            area.paste(sprite, ((area.width-sprite.width)//2, (area.height-sprite.height)//2), sprite)
        sheet.paste(area, (x, y))
        d.text((x, y+128), Path(path).name, font=font_small, fill="#dce8f0")
    top = 62+rows*cell_h
    d.text((24, top), "BACKGROUND / 2 x 2 TILE CHECK", font=font_big, fill="#eef3fa")
    for i, (path, tile) in enumerate(tile_previews.items()):
        x = 24+i*cell_w
        tile.thumbnail((187, 187), Image.Resampling.LANCZOS)
        sheet.paste(tile, (x, top+38))
        d.text((x, top+230), Path(path).name, font=font_small, fill="#dce8f0")
    return sheet


def audio_check(path):
    with wave.open(str(path), "rb") as wav:
        assert (wav.getnchannels(), wav.getsampwidth(), wav.getframerate(),
                wav.getcomptype()) == (1, 2, RATE, "NONE"), path.name
        samples = wav.getnframes()
        pcm = np.frombuffer(wav.readframes(samples), dtype="<i2").astype(np.float64)
    peak = int(np.max(np.abs(pcm)))
    peak_db = 20*math.log10(peak/32767)
    assert peak == TARGET, (path.name, peak_db)
    if path.stem in LOOPS:
        assert samples == RATE*LOOPS[path.stem] and pcm[0] == pcm[-1], path.name
        step = max(abs(pcm[1]-pcm[0]), abs(pcm[-1]-pcm[-2]))
        assert step <= np.percentile(np.abs(np.diff(pcm)), 95), (path.name, step)
        ending = f"循环接点差 0 LSB，邻接步长 {step:.0f} LSB"
    else:
        assert pcm[0] == pcm[-1] == 0 and samples >= 2*FADE, path.name
        ending = "首尾归零，5 ms 淡变"
    if path.stem.startswith("squeak"):
        f = np.fft.rfftfreq(samples, 1/RATE)
        spectrum = np.abs(np.fft.rfft(pcm))**2
        portion = spectrum[(f >= 3000) & (f <= 8000)].sum()/spectrum.sum()
        assert portion > .95, (path.name, portion)
        ending += f"，3–8 kHz 能量占比 {portion:.1%}"
    return samples/RATE, peak_db, ending


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check-only", action="store_true")
    options = parser.parse_args()
    image_spec, audio_spec = read_plan()
    jobs = image_jobs()
    if jobs.keys() != image_spec.keys():
        raise ValueError(f"未匹配的素材路径 {jobs.keys() ^ image_spec.keys()}")
    groups = {}
    files = []
    for relative, dims in image_spec.items():
        item = metadata(relative, dims, jobs[relative])
        files.append(item)
        if item["group"]:
            group = groups.setdefault(item["group"], {
                "fps": item["fps"], "facing": item["facing"], "anchor": item["anchor"], "frames": [],
            })
            group["frames"].append(item["path"])
    for name, group in groups.items():
        group["frames"].sort(key=lambda p: jobs[p.removeprefix("assets/")][-1])
        for i, path in enumerate(group["frames"]):
            _, frame_count, fps, facing, anchor, _, frame = jobs[path.removeprefix("assets/")]
            assert (frame_count, frame) == (len(group["frames"]), i), name
            assert (fps, facing, anchor) == (group["fps"], group["facing"],
                                            tuple(group["anchor"].values())), name
    if not options.check_only:
        for relative, job in jobs.items():
            save(ASSETS/relative, job[0]())
        (ASSETS/"audio").mkdir(parents=True, exist_ok=True)
        for relative in audio_spec:
            write_sound(ASSETS/relative)
    tiles, image_rows, audio_rows = {}, [], []
    for relative, dims in image_spec.items():
        with Image.open(ASSETS/relative) as im:
            image_check(im, relative, dims)
            why = "不透明" if relative in OPAQUE else "有透明和不透明像素"
            if relative.startswith("images/bg/"):
                for error, boundary in seam_stats(im):
                    assert error <= max(8.0, boundary*1.35), (relative, error, boundary)
                tile = Image.new("RGB", (2048, 2048))
                for x, y in ((0, 0), (1, 0), (0, 1), (1, 1)):
                    tile.paste(im, (1024*x, 1024*y))
                tiles[relative] = tile
            image_rows.append(f"| `{relative}` | {dims[0]}×{dims[1]} | {why} |")
    for relative in audio_spec:
        duration, db, ending = audio_check(ASSETS/relative)
        files.append(dict(path="assets/"+relative, width=None, height=None, frames=None,
                          fps=None, facing=None, anchor=None, durationSeconds=round(duration, 6),
                          sampleRate=RATE, channels=1, bitsPerSample=16,
                          loop=Path(relative).stem in LOOPS))
        audio_rows.append(f"| `{relative}` | {duration:.3f} s | {db:.2f} dBFS | {ending} |")
    manifest = {"files": files, "animationGroups": groups}
    manifest_path = ASSETS/"manifest.json"
    if options.check_only:
        assert json.loads(manifest_path.read_text(encoding="utf-8")) == manifest, "manifest mismatch"
    else:
        manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
        save(ASSETS/"contact_sheet.png", contact_sheet(image_spec, tiles))
    with Image.open(ASSETS/"contact_sheet.png") as sheet:
        sheet.verify()
    seams = []
    for relative in tiles:
        with Image.open(ASSETS/relative) as im:
            horizontal, vertical = seam_stats(im)
        seams.append(f"| `{relative}` | {horizontal[0]:.2f} / {horizontal[1]:.2f} "
                     f"| {vertical[0]:.2f} / {vertical[1]:.2f} |")
    report = [
        "# 素材自检", "",
        f"通过。按 PLAN.md 第 6 节逐项读取并验证 {len(image_spec)} 张 PNG 和 {len(audio_spec)} 个 WAV，"
        f"共 {len(files)} 个素材、{len(groups)} 个图片动画组。", "",
        "复现命令 `python -I asset-scripts/build.py`。仅重新验证可加 `--check-only`。",
        "清单中的朝向仅用于有明确方向的图片。锚点从左上角起算，X 向右、Y 向下。"
        "静态图片的 fps 为空，音频的图像属性为空。卡片使用浅色底和透明圆角。", "",
        "## PNG", "", "| 路径 | 实测尺寸 | Alpha |", "|---|---:|---|", *image_rows, "",
        "角色按清单方向绘制，共用动画组锚点。前景图标的可见像素在居中 66% 区域内，"
        "羽毛顶部中央有挂环，四张特效图的可见像素为白色。", "",
        "## 2×2 平铺", "",
        "四张图均用完整原图做 2×2 拼接，缩略预览见 contact_sheet.png 底部。"
        "表内为跨边平均 RGB 跳差与单图内部截线平均跳差的第 97 百分位。", "",
        "| 背景 | 左右跨边 / 内部 P97 | 上下跨边 / 内部 P97 |", "|---|---:|---:|", *seams, "",
        "## WAV", "",
        "全部为 44.1 kHz、16-bit、单声道 PCM。两个循环使用 5 ms 首尾交叉混合，按采样点校验接缝。", "",
        "| 路径 | 时长 | 峰值 | 首尾及频段 |", "|---|---:|---:|---|", *audio_rows, "",
    ]
    (ASSETS/"CHECK.md").write_text("\n".join(report), encoding="utf-8")
    print(f"Verified {len(image_spec)} PNG, {len(audio_spec)} WAV, {len(groups)} animation groups.")


if __name__ == "__main__":
    main()
