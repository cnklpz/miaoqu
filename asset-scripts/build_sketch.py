"""Build and verify the local sketch pack with Python -I."""
import argparse
from functools import lru_cache
import json
import math
from pathlib import Path
import sys
import zlib

import numpy as np
from PIL import Image, ImageColor, ImageDraw

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import animals
import props
import scenes
from art import Art, outline
from build import image_jobs, read_plan, font, seam_stats


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets" / "images"
OUTPUT = ROOT / "assets_sketch"
FOLDER = OUTPUT / "images"
RESAMPLE = Image.Resampling.LANCZOS
RGBA = tuple[int, int, int, int]


def color(value):
    if isinstance(value, str):
        return ImageColor.getcolor(value, "RGBA")
    return value if len(value) == 4 else (*value, 255)


def seed(key):
    return zlib.crc32(key.encode("utf-8"))


def noise(rng, size, grid, periodic=False):
    sample = rng.integers(0, 256, grid[::-1], dtype=np.uint8)
    if periodic:
        sample = np.pad(sample, 2, mode="wrap")
        box = (2, 2, 2 + grid[0], 2 + grid[1])
    else:
        box = None
    return np.asarray(Image.fromarray(sample).resize(
        size, Image.Resampling.BICUBIC, box), dtype=np.float32) / 127.5 - 1


@lru_cache(maxsize=4)
def paper_fields(size, profile):
    rng = np.random.default_rng(seed(profile))
    w, h = size
    y, x = np.ogrid[:h, :w]
    tooth = rng.uniform(-1, 1, (h, w)).astype(np.float32)
    fiber = noise(rng, size, (max(2, w // 6), max(2, h // 3)))
    pool = noise(rng, size, (max(2, w // 39), max(2, h // 31)))
    cloud = noise(rng, size, (max(2, w // 99), max(2, h // 92)))
    # Broken parallel crayon strokes run through the watercolor wash.
    angle = x * .104 + y * .216 + pool * .45
    strokes = np.maximum(np.sin(math.tau * angle), 0) ** 3
    pores = np.maximum(fiber * .48 + tooth * .52 - .40, 0) * 2.7
    grain = tooth * 2.8 + fiber * 5.5 + strokes * (4 + 14 * np.maximum(pool + .22, 0))
    wash = pool * .33 + cloud * .24 + fiber * .045
    return grain.astype(np.float32), wash, pores


# Keep the plumage and shell markings but use ochre and blue pigments for play.
PIGMENTS = {
    "mouse": {
        "#e0dfe1": "#cbd9ea", "#9b9eab": "#809bd0", "#666e82": "#5874ad",
        "#414958": "#40577a", "#d7d8df": "#d6e4ec", "#a8a6b0": "#a4b7d4",
        "#5d6678": "#647ca1", "#aeb2bd": "#dde2ec", "#798393": "#5e73a0",
    },
    "bird": {
        "#bc9068": "#bb803d", "#e3c6a2": "#f4d588", "#c4a788": "#dbac62",
        "#8b6859": "#ad7846", "#bf9269": "#dfac5f", "#956847": "#b9824a",
        "#75513f": "#78513c", "#ceb094": "#adc7d7", "#a77a5b": "#688db4",
        "#61483f": "#485c7a", "#d8ab7f": "#c4d3d5", "#a47857": "#7799b9",
        "#745449": "#4e6785", "#e6bc93": "#dce8dc",
    },
    "ladybug": {
        "#ffce62": "#ffe896", "#ff7948": "#f8c352", "#d9323e": "#e78c35",
        "#6d233b": "#a3543d",
    },
    "beetle": {"#66e5ac": "#66d6df", "#248dad": "#2877a0"},
    "icon_ground": {
        "#18314d": "#c4d9dd", "#194868": "#9fc4d0", "#142842": "#80a6ba",
        "#2b7084": "#a8c9ca", "#295b77": "#80aab8", "#203c59": "#668da5",
        "#518d9d": "#638da1", "#3c6c84": "#82a9b6",
    },
}


class SketchArt(Art):
    profile = ""
    variant = 0

    def __init__(self, size, scale=2):
        super().__init__(size, scale)
        signature = seed(self.profile)
        self.random = np.random.default_rng(signature + self.variant)
        self.is_fx = self.profile == "fx"

    def pigment(self, value):
        if isinstance(value, str):
            value = PIGMENTS.get(self.profile, {}).get(value, value)
        return color(value)

    def wander(self, points, strength, closed=False):
        points = np.asarray(points, dtype=float)
        if closed:
            points = np.vstack((points, points[0]))
        lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
        if lengths[-1] < .01:
            return [(points[0, 0], points[0, 1])]
        # Resample by distance so the wobble follows both straight and curved paths.
        sample = np.unique(np.r_[np.linspace(0, lengths[-1], math.ceil(lengths[-1] / 3) + 1),
                                 lengths])
        p = np.column_stack([np.interp(sample, lengths, points[:, i]) for i in (0, 1)])
        for i in (0, 1):
            phase = self.random.uniform(0, math.tau, 3)
            p[:, i] += strength * (.53*np.sin(sample*.181 + phase[0])
                                    + .31*np.sin(sample*.427 + phase[1])
                                    + .24*np.sin(sample*.071 + phase[2]))
        if closed:
            p[-1] = p[0]
        return [tuple(point) for point in p]

    def pencil(self, points, ink: RGBA, width):
        if len(points) < 2:
            return
        scale = self.s
        draw = ImageDraw.Draw(self.im)
        px = [(round(x * scale), round(y * scale)) for x, y in points]
        phase = self.random.uniform(0, math.tau)
        length = sum(math.dist(p, q) for p, q in zip(points, points[1:]))
        if length < 7:
            draw.line(px, ink, max(1, round(width * scale)), joint="curve")
            return
        for i in range(0, len(px) - 1, 2):
            skip = (i % 47 == 24 and length > 70 and width >= 1.8)
            if skip:
                continue
            variation = .84 + .21*math.sin(i*.28 + phase) + self.random.uniform(-.18, .15)
            thickness = max(1, round(width * scale * variation))
            draw.line(px[i:i+3], ink, thickness, joint="curve")
            x, y = px[min(i+2, len(px)-1)]
            r = (thickness-1) / 2
            if r > .5:
                draw.ellipse((x-r, y-r, x+r, y+r), ink)
        if width > 2 and length > 112 and not self.is_fx:
            # A few second passes slip out of the main pencil line.
            for i in range(15, len(px)-9, 28):
                shift = self.random.uniform(-1, 1, 2) * min(width*.95, 4) * scale
                trace = [tuple(np.rint(p+shift)) for p in px[i:i+8]]
                tone = tuple(round(c*.79 + 27) for c in ink[:3])
                if ink[3] < 255:
                    tone = (*tone, ink[3])
                draw.line(trace, tone, max(1, round(width*.28*scale)), joint="curve")

    def shape(self, points, colors, edge=None, width=2, ellipse=False):
        if isinstance(points, str):
            points = outline(points)
        if ellipse:
            (l, t), (r, b) = points
            rx, ry = (r-l)/2, (b-t)/2
            steps = max(12, math.ceil(math.tau*max(rx, ry)/6))
            points = [((l+r)/2 + rx*math.cos(a), (t+b)/2 + ry*math.sin(a))
                      for a in np.arange(steps)*math.tau/steps]
        if len(points) < 3:
            return
        xs, ys = zip(*points)
        span = min(max(xs)-min(xs), max(ys)-min(ys))
        strength = min(2.4, max(.19, span*.018))
        ring = self.wander(points, strength, closed=True)
        if colors is not None:
            if isinstance(colors, (str, tuple)):
                fill = self.pigment(colors)
                palette = [fill]
            else:
                palette = [self.pigment(value) for value in colors]
            if span < 9 or self.is_fx:
                ImageDraw.Draw(self.im).polygon(
                    [(round(x*self.s), round(y*self.s)) for x, y in ring], palette[0])
            else:
                self.wash_fill(ring, palette, span)
        if edge is None and self.profile == "feather" and span > 36:
            edge = "#415475"
        if edge:
            ink = self.pigment(edge)
            if not self.is_fx and span > 16:
                # Thin sketch contours still read when the sprite is scaled down.
                if sum(ink[:3]) < 420:
                    ink = (*[round(c*.78 + d*.22) for c, d in zip(ink, (39, 34, 47))],
                           ink[3])
                    width = max(width, min(3.7, span*.030))
                else:
                    width *= 1.15
            self.pencil(ring, ink, width)

    def wash_fill(self, points, palette, span):
        s = self.s
        xs, ys = zip(*points)
        l, t = max(0, math.floor(min(xs))), max(0, math.floor(min(ys)))
        r = min(self.size[0], math.ceil(max(xs))+1)
        b = min(self.size[1], math.ceil(max(ys))+1)
        if l >= r or t >= b:
            return
        w, h = r-l, b-t
        grain, wash, pores = [field[t:b, l:r] for field in paper_fields(self.size, self.profile)]
        if self.profile == "icon_ground":
            grain, wash, pores = grain*.5, wash*.47, pores*.38
        y, x = np.ogrid[:h, :w]
        weight = .78*(y/max(h-1, 1)) + .22*(x/max(w-1, 1)) + wash
        if len(palette) == 1:
            pigment = np.broadcast_to(palette[0][:3], (h, w, 3)).astype(np.float32).copy()
        else:
            # Visible pools of pigment rather than uniform interpolation from top to bottom.
            steps = np.arange(len(palette)) / (len(palette)-1)
            scaled = np.clip((weight*.86+.035)*(len(palette)-1), 0, len(palette)-1)
            part = scaled % 1
            weight = (np.floor(scaled) + np.clip((part-.28)*2.2, 0, 1))/(len(palette)-1)
            pigment = np.stack([np.interp(weight, steps, channel)
                                for channel in np.asarray(palette).T[:3]], axis=-1)
        # Wash settles in the paper tooth, leaving patches of exposed warm paper.
        dark = np.mean(pigment, axis=2) < 76
        clean = (pores * np.where(dark, .12, .45)
                 + np.maximum(wash+.14, 0) * np.where(dark, .16, .48))
        pigment += (np.array([255, 247, 225])-pigment) * clean[..., None]
        pigment += grain[..., None] * np.where(dark, .56, 1)[..., None]
        rgb = Image.fromarray(np.rint(np.clip(pigment, 0, 255)).astype(np.uint8))
        tile = rgb.resize((w*s, h*s), Image.Resampling.BILINEAR).convert("RGBA")
        mask = Image.new("L", tile.size)
        ImageDraw.Draw(mask).polygon([(round((x-l)*s), round((y-t)*s))
                                     for x, y in points], palette[0][3])
        tile.putalpha(mask)
        self.im.alpha_composite(tile, (l*s, t*s))

    def line(self, points, ink, width=2):
        if isinstance(points, str):
            points = outline(points)
        length = sum(math.dist(p, q) for p, q in zip(points, points[1:]))
        strength = min(2.05, .18 + length*.014, .45 + width*.28)
        self.pencil(self.wander(points, strength), self.pigment(ink), width)

    def glaze(self, spec, ink, width=2):
        previous = self.im
        self.im = Image.new("RGBA", previous.size)
        self.line(spec, ink, width)
        self.im = Image.alpha_composite(previous, self.im)

    def finish(self):
        img = super().finish()
        if self.is_fx:
            # Keep RGB white and express the paper grain in alpha for runtime tinting.
            grain, wash, pores = paper_fields(self.size, self.profile)
            a = np.asarray(img.getchannel("A"), dtype=np.float32)
            a *= np.clip(.97 + wash*.32 - pores*.34 + grain*.003, .57, 1)
            fx = Image.new("RGBA", self.size, "white")
            fx.putalpha(Image.fromarray(np.rint(a).astype(np.uint8)))
            return fx
        if self.profile.startswith("cover_"):
            # The rounded card stock was laid down directly by cover().
            grain, wash, _ = paper_fields(self.size, self.profile)
            pixels = np.array(img)
            pixels[..., :3] = np.clip(pixels[..., :3].astype(float)
                                       + (grain*.30 + wash*4)[..., None], 0, 255)
            return Image.fromarray(pixels)
        return img


def paint_tile(kind, reference):
    n = 1024
    size = (n, n)
    rng = np.random.default_rng(seed(kind))
    paper = noise(rng, size, (171, 223), True)
    fibers = noise(rng, size, (87, 306), True)
    puddles = noise(rng, size, (12, 10), True)
    broad = noise(rng, size, (5, 6), True)
    tooth = rng.normal(0, 1.1, (n, n))
    wash = np.maximum(puddles + .22, 0)**1.6 - .26
    texture = paper*3 + fibers*3 + tooth + broad*7 + wash*11
    base = np.asarray(reference, dtype=float)[..., :3].mean(axis=(0, 1))
    layer = Image.new("RGBA", size)
    d = ImageDraw.Draw(layer)

    if kind == "wood":
        y, x = np.ogrid[:n, :n]
        planks = (y+51)//128 % 8
        grain = y + 1.2*np.sin(x*math.tau*3/n+planks*.91)
        texture += np.array([4, -5, 7, -2, -6, 4, 0, -3])[planks]
        texture += np.sin(grain*math.tau*257/n)*2.1
        texture += np.sin(grain*math.tau*83/n+2*broad)*3.0
        for i in range(8):
            y = (i*128 - 51) % n
            path = [(x, y + round(1.4*math.sin(math.tau*(x*5/n+i*.3))
                                  +.8*math.sin(math.tau*(x*19/n+i*.13))))
                    for x in range(0, n+1, 8)]
            d.line(path, (115, 80, 60, 76), 2)
            d.line([(x, yy+3) for x, yy in path], (252, 231, 183, 112), 2)
            for x in (int(rng.integers(100, 510)), int(rng.integers(623, 970))):
                d.line([(x, y+1), (x+1, y+55), (x-1, y+124)], (139, 93, 65, 61), 2)
        for _ in range(400):
            x, y = rng.integers(0, n, 2)
            length = int(rng.integers(10, 84))
            ink = (132, 94, 70, 35) if rng.random() < .54 else (250, 232, 188, 79)
            for xx, yy in scenes.offsets(x, y, length+2):
                d.line([(xx, yy), (xx+length//3, yy-1), (xx+length, yy+1)], ink, 1)
    elif kind == "grass":
        texture = texture*.61 + broad*2.5 + fibers*2.5
        texture += noise(rng, size, (34, 43), True)*5
        for _ in range(3000):
            x, y = rng.integers(0, n, 2)
            h = int(rng.integers(4, 20))
            ink = [(48, 87, 58, 92), (155, 174, 91, 105), (180, 184, 112, 92)][
                int(rng.integers(0, 3))]
            for xx, yy in scenes.offsets(x, y, 21):
                dx = int(math.sin(x*.19+y*.27)*3)
                d.line([(xx, yy), (xx+dx-1, yy-h//2), (xx+dx-4, yy-h)], ink, 1)
                if h > 10:
                    d.line([(xx, yy-1), (xx+2, yy-h//2), (xx+5, yy-h+2)], ink, 2)
    elif kind == "pond":
        texture += broad*4 - np.maximum(-puddles-.1, 0)*10
        for _ in range(105):
            x, y = rng.integers(0, n, 2)
            r, h = rng.integers(6, 22, 2)
            phases = rng.uniform(.8, 1.18, 12)
            ink = [(100, 129, 126, 100), (96, 144, 146, 99), (153, 167, 139, 147)][
                int(rng.integers(0, 3))]
            for xx, yy in scenes.offsets(x, y, 30):
                p = [(xx+r*math.cos(a)*v, yy+h*math.sin(a)*v)
                     for v, a in zip(phases, np.arange(12)*math.tau/12)]
                d.polygon(p, ink)
                d.line(p[:6], (79, 129, 140, 114), 1)
                d.line(p[7:11], (199, 214, 179, 120), 2)
        for _ in range(160):
            x, y = rng.integers(0, n, 2)
            length = int(rng.integers(12, 55))
            for xx, yy in scenes.offsets(x, y, 56):
                d.line([(xx, yy+2), (xx+length//3, yy), (xx+length*2//3, yy-1),
                        (xx+length, yy+1)], (224, 244, 216, 63), 2)
    else:
        texture = texture*.71 + fibers*1.7
        for _ in range(9700):
            x, y = rng.integers(0, n, 2)
            dx, dy = rng.integers(-5, 6, 2)
            ink = (115, 132, 169, 51) if dx >= 0 else (15, 23, 43, 108)
            for xx, yy in scenes.offsets(x, y, 8):
                d.line([(xx, yy), (xx+dx, yy+dy), (xx+dx+2, yy+dy+1)], ink, 1)
    matte = np.clip(base + texture[..., None]*np.array([1, .92, .84]), 0, 255)
    painted = Image.alpha_composite(Image.fromarray(matte.astype(np.uint8)).convert("RGBA"),
                                    layer)
    pixels = np.asarray(painted, dtype=np.float32)[..., :3]
    # Match reference mean luminance without copying any of the old texture.
    fix = np.dot(base-pixels.mean(axis=(0, 1), dtype=np.float64), (0.2126, 0.7152, 0.0722))
    return Image.fromarray(np.rint(np.clip(pixels+fix, 0, 255)).astype(np.uint8)).convert("RGBA")


def load(path):
    with Image.open(path) as im:
        if im.format != "PNG":
            raise ValueError(f"Expected PNG: {path}")
        return im.copy()


def alpha_box(im, threshold):
    return im.getchannel("A").point([0]*threshold+[255]*(256-threshold)).getbbox()


def match_bounds(sketch, reference, fx=False):
    mask = np.array(sketch.getchannel("A"))
    target = np.asarray(reference.getchannel("A"))
    for threshold in (1, 8, 128):
        l, t, r, b = alpha_box(reference, threshold)
        for area in (np.s_[:t, :], np.s_[b:, :], np.s_[t:b, :l], np.s_[t:b, r:]):
            mask[area] = np.minimum(mask[area], threshold-1)
        # Hold edge extrema fixed while leaving the rest of the outline free to wobble.
        for area in ((t, slice(l, r)), (b-1, slice(l, r)),
                     (slice(t, b), l), (slice(t, b), r-1)):
            if mask[area].max() < threshold:
                mask[area] = np.maximum(mask[area], np.minimum(target[area], threshold))
    mask = np.minimum(mask, target.max())
    if mask.max() < target.max():
        pos = np.unravel_index(mask.argmax(), mask.shape)
        mask[pos] = target.max()
    pixels = np.array(sketch)
    gaps = (pixels[..., 3] == 0) & (mask > 0)
    if not fx:
        # If an extremum fell between jittered strokes, use pigment from adjacent paint.
        color_source = np.asarray(reference)[..., :3]
        pixels[gaps, :3] = color_source[gaps]
    pixels[..., 3] = mask
    return Image.fromarray(pixels)


COVERS = {
    "mouse": "mouse/mouse_run_1.png", "fish": "fish/fish_gold_0.png", "laser": None,
    "bug": "bug/ladybug_0.png", "butterfly": "butterfly/butterfly_0.png",
    "bird": "bird/bird_stand.png", "feather": "feather/feather.png",
    "yarn": "toys/yarn_ball.png",
}
SECOND_FISH = "fish/fish_blue_2.png"


def cover_inputs(kind, folder):
    source = COVERS[kind]
    return (load(folder/source) if source else None,
            load(folder/SECOND_FISH) if kind == "fish" else None)


def art_class(profile, variant):
    class FrameArt(SketchArt):
        pass

    FrameArt.profile = profile
    FrameArt.variant = variant or 0
    return FrameArt


def draw_cover(kind, artist, inputs, layer="full"):
    class CoverArt(artist):
        def finish(self):
            if layer == "subject":
                if kind == "laser":
                    return Art.finish(self)
                return Image.new("RGBA", self.size)
            if layer == "plate" and kind == "laser":
                self.im = self.plate
            return super().finish()

        def glaze(self, *args):
            if layer != "full" and kind == "laser" and not hasattr(self, "plate"):
                self.plate = self.im
                if layer == "subject":
                    self.im = Image.new("RGBA", self.im.size)
                else:
                    self.im = self.im.copy()
            super().glaze(*args)

    if layer == "plate":
        inputs = tuple(Image.new("RGBA", im.size) if im else None for im in inputs)
    try:
        scenes.Art = CoverArt
        return scenes.cover(kind, *inputs)
    finally:
        scenes.Art = Art


def render(relative, entry, reference, jobs):
    group = relative.parts[0]
    stem = relative.stem
    if group == "bg":
        return paint_tile(stem.removeprefix("bg_"), reference)
    if group == "menu":
        kind = stem[6:]
        artist = art_class(stem, 0)
        inputs = cover_inputs(kind, FOLDER)
        plate = draw_cover(kind, artist, inputs, layer="plate")
        ink = draw_cover(kind, artist, inputs, layer="subject")
        model = draw_cover(kind, Art, cover_inputs(kind, SOURCE), layer="subject")
        img = Image.alpha_composite(plate, match_bounds(ink, model))
        img.putalpha(reference.getchannel("A"))
        return img
    profile = "ladybug" if stem.startswith("ladybug") else (
        "beetle" if stem.startswith("beetle") else group)
    if stem == "mouse_hole":
        profile = "hole"
    elif stem == "app_icon":
        profile = "icon_ground"
    artist = art_class(profile, entry["frame"])
    module = {"icon": scenes, "feather": props, "toys": props, "fx": props}.get(group, animals)
    if stem == "app_icon":
        class IconGround(artist):
            def shape(self, *args, **kwargs):
                if not hasattr(self, "layers"):
                    self.layers = 0
                if self.layers < 3:
                    if self.layers == 0:
                        points = [(-4, -4), (1028, -4), (1028, 1028), (-4, 1028)]
                        args = (points, *args[1:])
                    super().shape(*args, **kwargs)
                self.layers += 1

            def line(self, *args):
                pass

        artist = IconGround
    try:
        module.Art = artist
        img = jobs["images/"+relative.as_posix()][0]()
    finally:
        module.Art = Art
    if stem == "app_icon":
        return Image.alpha_composite(img, load(FOLDER/"icon/app_icon_fg.png"))
    if group == "fx":
        return match_bounds(img, reference, fx=True)
    if stem == "feather":
        # Fix the actual suspension ring in place as well as the canvas-space anchor.
        a = img.getchannel("A")
        a.paste(reference.getchannel("A").crop((0, 0, img.width, 7)), (0, 0))
        img.putalpha(a)
    if stem == "mouse_hole":
        pixels = np.array(img)
        sill = np.s_[228:233, 38:347]
        baseline = np.asarray(reference)[sill]
        pixels[sill][..., 3] = np.maximum(pixels[sill][..., 3], baseline[..., 3])
        img = Image.fromarray(pixels)
    return match_bounds(img, reference)


def subject_box(relative, image, folder):
    if relative.parts[0] == "menu":
        kind = relative.stem[6:]
        artist = Art if folder == SOURCE else art_class(relative.stem, 0)
        image = draw_cover(kind, artist, cover_inputs(kind, folder), layer="subject")
        if folder == FOLDER:
            model = draw_cover(kind, Art, cover_inputs(kind, SOURCE), layer="subject")
            plate = draw_cover(kind, artist, cover_inputs(kind, FOLDER), layer="plate")
            image = match_bounds(image, model)
            composite = Image.alpha_composite(plate, image)
            composite.putalpha(load(SOURCE/relative).getchannel("A"))
            if not np.array_equal(np.asarray(load(folder/relative)), np.asarray(composite)):
                raise ValueError(f"{relative}: saved artwork differs from the aligned layers")
    elif relative.name == "app_icon.png":
        image = load(folder/"icon/app_icon_fg.png")
    return alpha_box(image, 8)


def tile_preview(image):
    tile = Image.new("RGB", (image.width*2, image.height*2))
    for y in range(2):
        for x in range(2):
            tile.paste(image, (x*image.width, y*image.height))
    return tile


def contact_sheet(entries, tiles):
    cols, cw, ch = 6, 210, 154
    rows = math.ceil(len(entries)/cols)
    start = 63
    tile_y = start + rows*ch + 15
    sheet = Image.new("RGB", (cols*cw+36, tile_y+400), "#24262e")
    draw = ImageDraw.Draw(sheet)
    draw.text((24, 21), "CAT TEASER  /  SKETCH", fill="#faf0da", font=font(25))
    for i, relative in enumerate(entries):
        x, y = 24+(i%cols)*cw, start+(i//cols)*ch
        area = Image.new("RGB", (cw-16, 125), "#596575")
        checker = ImageDraw.Draw(area)
        for j in range(0, 125, 12):
            for k in range(0, cw-16, 12):
                if (j//12+k//12)%2:
                    checker.rectangle((k, j, k+11, j+11), fill="#4b5666")
        sprite = load(FOLDER/relative)
        sprite.thumbnail(area.size, RESAMPLE)
        area.paste(sprite, ((area.width-sprite.width)//2, (area.height-sprite.height)//2), sprite)
        sheet.paste(area, (x, y))
        draw.text((x, y+129), relative.name, fill="#f1e6d8", font=font(14))
    draw.text((24, tile_y), "BACKGROUNDS  /  2 x 2 TILE CHECK", fill="#faf0da", font=font(23))
    for i, (name, tile) in enumerate(tiles.items()):
        x = 24 + i*318
        sheet.paste(tile.resize((290, 290), RESAMPLE), (x, tile_y+42))
        draw.text((x, tile_y+339), name, fill="#f1e6d8", font=font(15))
    return sheet


def verify(entries, groups):
    actual = {path.relative_to(FOLDER) for path in FOLDER.rglob("*") if path.is_file()}
    if actual != entries.keys():
        raise ValueError(f"Unexpected or missing outputs: {actual ^ entries.keys()}")
    rows, seam_rows, tiles, errors = [], [], {}, []
    max_offset = 0
    for relative, entry in entries.items():
        source = load(SOURCE/relative)
        sketch = load(FOLDER/relative)
        dims = (entry["width"], entry["height"])
        if source.size != dims or sketch.size != dims or source.mode != sketch.mode:
            errors.append(f"{relative}: dimensions or pixel mode changed")
        extent = sketch.getchannel("A").getextrema()
        if (extent[0] == 0) != (source.getchannel("A").getextrema()[0] == 0):
            errors.append(f"{relative}: transparency changed")
        bg = relative.parts[0] == "bg"
        a = subject_box(relative, source, SOURCE)
        b = subject_box(relative, sketch, FOLDER)
        dx = (b[0]+b[2]-a[0]-a[2])/2
        dy = (b[1]+b[3]-a[1]-a[3])/2
        max_offset = max(max_offset, math.hypot(dx, dy))
        if relative.parts[0] != "menu" and any(
            alpha_box(source, t) != alpha_box(sketch, t) for t in (1, 8, 128)
        ):
            errors.append(f"{relative}: alpha bounds changed")
        if a != b:
            errors.append(f"{relative}: subject moved {(dx, dy)}")
        facing = {"up": "上", "right": "右", None: "—"}[entry["facing"]]
        anchor = f'({entry["anchor"]["x"]:g}, {entry["anchor"]["y"]:g})'
        frame = f'{entry["frame"]}/{entry["frames"]-1}' if entry["group"] else "—"
        alpha = "RGBA，含透明" if extent[0] < 255 else "RGBA，全不透明"
        rows.append(f"| `{relative.as_posix()}` | ✓ | {dims[0]}×{dims[1]} | {alpha} | "
                    f"{facing} | {anchor} | {frame} | {a} → {b} | ({dx:+g}, {dy:+g}) |")
        if relative.parts[0] == "fx":
            pixels = np.asarray(sketch)
            if not (pixels[pixels[..., 3] > 0, :3] == 255).all():
                errors.append(f"{relative}: visible FX pixels are not white")
        if relative.name == "feather.png" and sketch.getchannel("A").getpixel((128, 4)) <= 200:
            errors.append("The feather attachment is missing")
        if relative.name == "app_icon_fg.png" and not all(175 <= edge <= 849 for edge in b):
            errors.append("Adaptive icon exceeds the central 66% square")
        if relative.name == "mouse_hole.png":
            # The opaque sill is straight and stays on the source baseline.
            alpha = sketch.getchannel("A")
            if min(alpha.getpixel((x, 230)) for x in range(45, 339)) < 128:
                errors.append("The mouse-hole sill does not span its original baseline")
        if bg:
            tiles[relative.name] = tile_preview(sketch)
            h, v = seam_stats(sketch)
            delta = np.asarray(sketch.convert("RGB"), dtype=np.float32).mean((0, 1))
            delta -= np.asarray(source.convert("RGB"), dtype=np.float32).mean((0, 1))
            light = np.dot(delta, (0.2126, 0.7152, 0.0722))
            if h[0] > h[1]*1.15 or v[0] > v[1]*1.15 or abs(light) > 1:
                errors.append(f"{relative}: tile or brightness mismatch {h}, {v}, {light}")
            seam_rows.append(f"| `{relative.name}` | {h[0]:.2f} / {h[1]:.2f} | "
                             f"{v[0]:.2f} / {v[1]:.2f} | {light:+.2f} |")

    for group, info in groups.items():
        frames = [path.removeprefix("assets/images/") for path in info["frames"]]
        for i, path in enumerate(frames):
            entry = entries[Path(path)]
            if (entry["group"], entry["frame"], entry["frames"], entry["fps"],
                entry["facing"], entry["anchor"]) != (
                group, i, len(frames), info["fps"], info["facing"], info["anchor"]
            ):
                errors.append(f"{group}: frame order or anchor changed")
    wings = [alpha_box(load(FOLDER/f"butterfly/butterfly_{i}.png"), 128) for i in range(4)]
    widths = [box[2]-box[0] for box in wings]
    if not widths[0] > max(widths[1], widths[3]) > min(widths[1], widths[3]) > widths[2]:
        errors.append(f"Unexpected butterfly poses: {widths}")
    if errors:
        raise ValueError("\n".join(errors))
    return rows, seam_rows, tiles, widths, max_offset


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check-only", action="store_true")
    options = parser.parse_args()
    manifest = json.loads((ROOT/"assets/manifest.json").read_text(encoding="utf-8-sig"))
    entries = {Path(e["path"].removeprefix("assets/images/")): e for e in manifest["files"]
               if e["path"].startswith("assets/images/")}
    plan, _ = read_plan()
    jobs = image_jobs()
    dimensions = {"images/"+p.as_posix(): (e["width"], e["height"]) for p, e in entries.items()}
    reference_paths = {path.relative_to(SOURCE) for path in SOURCE.rglob("*") if path.is_file()}
    if len(entries) != 54 or plan != dimensions or jobs.keys() != plan.keys() or reference_paths != entries.keys():
        raise ValueError("PLAN.md, manifest, reference directory and drawing jobs disagree")
    if not options.check_only:
        # Covers and the complete icon layer the final transparent art.
        order = sorted(entries, key=lambda p: (p.parts[0] == "menu" or p.name == "app_icon.png"))
        for p in order:
            target = FOLDER/p
            target.parent.mkdir(parents=True, exist_ok=True)
            render(p, entries[p], load(SOURCE/p), jobs).save(target, compress_level=6)
    rows, seam_rows, tiles, widths, max_offset = verify(entries, manifest["animationGroups"])
    if not options.check_only:
        contact_sheet(entries, tiles).save(OUTPUT/"contact_sheet.png", compress_level=6)
        report = [
            "# 喵趣手绘素材自检", "",
            f"54 张 PNG 全部通过。路径与写实目录、清单和 PLAN.md 第 6 节逐项一致。"
            f"主体包围盒中心的最大位移为 {max_offset:.2f} px。", "",
            "生成用 `python -I asset-scripts/build_sketch.py`。只校验图片可加 `--check-only`。", "",
            "表中包围盒按 Alpha ≥ 8 统计，坐标原点在左上，右边和底边为开区间。卡片按独立绘制的"
            "插画主体统计，完整图标用同一前景图层统计，背景以画布边界统计。透明素材另核对"
            " Alpha ≥ 1、8、128 三档外缘。锚点为清单中的归一化坐标。", "",
            f"校验了 {len(manifest['animationGroups'])} 组帧索引、朝向和锚点。蝴蝶按全开、半开、闭合、"
            f"半开排列，四张前景宽度分别为 {', '.join(map(str, widths))} px（Alpha ≥ 128）。"
            "羽毛经过顶部中央挂点检测，鼠洞横向边沿经过原底线检测，四张特效所有可见像素均为纯白。", "",
            "| 文件 | 存在 | 尺寸一致 | Alpha 一致 | 朝向 | 锚点 | 帧索引/末帧 | 写实 → 手绘主体包围盒 | 中心偏移 (px) |",
            "|---|---|---|---|---|---|---|---|---|", *rows, "",
            "## 背景 2×2 拼接", "",
            "拼图底部为四张背景的完整 2×2 平铺。跨边 RGB 平均跳差与同图内部相邻截线的 P97 对照。"
            "明度差为相对写实版的平均亮度差（0–255）。", "",
            "| 文件 | 左右跨边 / 内部 P97 | 上下跨边 / 内部 P97 | 明度差 |",
            "|---|---:|---:|---:|", *seam_rows, "",
        ]
        (OUTPUT/"CHECK.md").write_text("\n".join(report), encoding="utf-8")
    print(f"Verified 54 PNGs, {len(manifest['animationGroups'])} animation groups, 4 tiles. "
          f"Maximum subject center offset: {max_offset:.2f} px.")


if __name__ == "__main__":
    main()
