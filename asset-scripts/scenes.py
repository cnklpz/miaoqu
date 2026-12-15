import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from art import Art, star


N = 1024
Y, X = np.ogrid[:N, :N]
U, V = X/N, Y/N
TAU = math.tau


def wrap_noise(rng, size):
    values = rng.integers(0, 256, (size, size), dtype=np.uint8)
    values = np.pad(values, 2, mode="wrap")
    scaled = Image.fromarray(values).resize((N, N), Image.Resampling.BICUBIC,
                                            (2, 2, 2+size, 2+size))
    return np.asarray(scaled, dtype=np.float32)/127.5-1


def rgb(base, tone, multiplier=(1, 1, 1)):
    data = np.array(base)[None, None, :] + tone[..., None]*np.array(multiplier)[None, None, :]
    return Image.fromarray(np.uint8(np.clip(data, 0, 255))).convert("RGBA")


def offsets(x, y, size):
    x_offsets = [0] + ([N] if x < size else []) + ([-N] if x >= N-size else [])
    y_offsets = [0] + ([N] if y < size else []) + ([-N] if y >= N-size else [])
    return [(x+dx, y+dy) for dx in x_offsets for dy in y_offsets]


def wood(rng):
    plank = Y//128
    phase = np.array([.15, .52, .02, .34, .73, .46, .22, .66])[plank]
    row = Y%128
    warp = .045*np.sin(TAU*(2*U+plank*.183)) + .018*np.sin(TAU*(5*U-plank*.37))
    grain = (4*np.sin(TAU*(52*(V+warp/8)+.28*np.sin(TAU*(U+phase))))
             + 2*np.sin(TAU*(191*V+2.8*warp)) + 2*np.sin(TAU*(317*V-warp)))
    seam = (X-np.int32(N*phase))%512
    bevel = np.where(row == 0, -41, np.where(row == 1, -23, np.where(row == 2, 14, 0)))
    bevel = bevel+np.where(seam == 0, -31, np.where(seam == 1, -17, np.where(seam == 2, 10, 0)))
    tone = (grain + bevel + np.array([3, -7, 9, 0, -4, 8, -8, 4])[plank]
            + wrap_noise(rng, 14)*5 + rng.normal(0, 1.05, (N, N)))
    for center, cy in [(100, 66), (665, 339), (226, 580), (943, 805), (469, 965)]:
        d = np.sqrt(((X-center+N/2)%N-N/2)**2/45**2 + ((Y-cy)/9)**2)
        tone += 10*np.cos(d*10)*np.exp(-d*d)-10*np.exp(-d*d*1.7)
    # Put the tile boundary inside planks rather than on their bevels.
    tone = np.roll(tone, (57, 103), axis=(0, 1))
    return rgb((214, 184, 145), tone, (.96, 1.03, 1.14))


def grass(rng):
    n = wrap_noise(rng, 9)
    tone = n*13+wrap_noise(rng, 27)*8+wrap_noise(rng, 91)*5+rng.normal(0, 2, (N, N))
    im = rgb((101, 133, 80), tone, (1.26, 1, .77))
    layer = Image.new("RGBA", im.size)
    d = ImageDraw.Draw(layer)
    palette = [(198, 200, 123, 105), (156, 181, 104, 150), (66, 102, 60, 140),
               (111, 151, 90, 195), (59, 92, 62, 180), (173, 191, 123, 123)]
    for _ in range(8400):
        x, y = map(int, rng.integers(0, N, 2))
        lean = int(rng.integers(-9, 10))
        height = int(rng.integers(3, 24))
        color = palette[int(rng.integers(len(palette)))]
        for xx, yy in offsets(x, y, 25):
            d.polygon([(xx-1, yy), (xx+lean//2-1, yy-height//2),
                       (xx+lean, yy-height), (xx+lean//2+2, yy-height//2), (xx+2, yy)], color)
    return Image.alpha_composite(im, layer)


def pond(rng):
    depth = wrap_noise(rng, 7)*12+wrap_noise(rng, 35)*4
    im = rgb((104, 174, 188), depth, (1.4, .92, .77))
    layer = Image.new("RGBA", im.size)
    d = ImageDraw.Draw(layer)
    palette = [(109, 142, 136, 190), (125, 156, 142, 184), (100, 146, 157, 206),
               (154, 174, 157, 196), (144, 155, 145, 170)]
    for _ in range(160):
        x, y = map(int, rng.integers(0, N, 2))
        rx, ry = map(int, rng.integers(6, 26, 2))
        color = palette[int(rng.integers(len(palette)))]
        for xx, yy in offsets(x, y, max(rx, ry)+5):
            d.ellipse((xx-rx+3, yy-ry+5, xx+rx+4, yy+ry+5), (51, 108, 132, 110))
            d.ellipse((xx-rx, yy-ry, xx+rx, yy+ry), color)
            d.arc((xx-rx+2, yy-ry+2, xx+rx-2, yy+ry-3), 194, 304, (211, 227, 186, 131), 2)
    im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(.9)))
    cross = (np.sin(TAU*(7*U+2*V) + 1.1*np.sin(TAU*(2*V+U)))
             + np.sin(TAU*(3*U-9*V) + 1.2*np.cos(TAU*(U-3*V)))
             + .56*np.sin(TAU*(5*U+6*V)))
    light = (np.exp(-((cross-.30)*4)**2)*26 + np.maximum(0, cross)*5
             + np.maximum(0, wrap_noise(rng, 12))*15)
    glow = Image.new("RGBA", im.size, (215, 249, 225))
    glow.putalpha(Image.fromarray(np.uint8(light)))
    return Image.alpha_composite(im, glow)


def carpet(rng):
    tone = (wrap_noise(rng, 13)*7 + wrap_noise(rng, 70)*4 + rng.normal(0, 1.45, (N, N))
            + 3*np.sin(TAU*X/8) + 2*np.cos(TAU*(Y/16+X/16)))
    im = rgb((36, 42, 63), tone, (.81, .89, 1.13))
    layer = Image.new("RGBA", im.size)
    d = ImageDraw.Draw(layer)
    for _ in range(23000):
        x, y = map(int, rng.integers(0, N, 2))
        dx, dy = map(int, rng.integers(-4, 5, 2))
        ink = (127, 137, 165, 42) if dx > 0 else (11, 20, 40, 54)
        for xx, yy in offsets(x, y, 7):
            d.line((xx, yy, xx+dx, yy+dy, xx+dx+2, yy+dy-1), ink, 1)
    return Image.alpha_composite(im, layer)


def background(kind):
    render, seed = {"wood": (wood, 631), "grass": (grass, 251),
                    "pond": (pond, 803), "carpet": (carpet, 983)}[kind]
    return render(np.random.default_rng(seed))


COLORS = {
    "mouse": ("#fbf6eb", "#eadac3", "#926d5a"),
    "fish": ("#edf9f8", "#bce1e4", "#4b9daa"),
    "laser": ("#f4f2ff", "#dcd7f4", "#7964b3"),
    "bug": ("#f2f6e3", "#dae4b7", "#80935a"),
    "butterfly": ("#faf8e9", "#f3e5b4", "#a28a4d"),
    "bird": ("#f7f3e8", "#e8d9bd", "#9b7b5a"),
    "feather": ("#eff8f6", "#cbe5e4", "#4e8e9e"),
    "yarn": ("#eef2fc", "#d4dff8", "#637fbc"),
}


def cover(kind, subject, secondary=None):
    a = Art((800, 600))
    paper, disc, ink = COLORS[kind]
    # Light card art with a small transparent radius at each corner.
    ImageDraw.Draw(a.im).rounded_rectangle((0, 0, 1599, 1199), radius=55, fill=paper)
    a.oval((204, 92, 596, 484), ["#ffffff", disc])
    a.oval((224, 112, 576, 464), None, disc, 1.4)
    a.oval((184, 72, 616, 504), None, disc, 1.6)
    for x, y, r in [(158, 197, 3), (640, 384, 4), (175, 397, 3),
                     (650, 190, 3), (593, 119, 2), (206, 464, 2)]:
        a.oval((x-r, y-r, x+r, y+r), ink)
    star(a, 237, 152, 12, 15, ink)
    star(a, 569, 415, 9, 12, ink)
    if kind == "laser":
        a.glaze("M 221 362 C 269 332 329 388 389 346 C 436 312 444 265 510 237",
                (106, 94, 198, 39), 39)
        a.glaze("M 221 362 C 269 332 329 388 389 346 C 436 312 444 265 510 237",
                (111, 94, 221, 117), 12)
        a.shadow((468, 195, 556, 283), (101, 73, 247, 164), 29)
        a.oval((483, 210, 537, 264), ["#b9ddff", "#8269f4", "#5335c1"])
        a.oval((495, 222, 525, 252), ["#ffffff", "#e5ebff"])
        star(a, 510, 237, 41, 49, "#fefaff")
        return a.finish()
    image = a.finish()
    if kind == "feather":
        sprite = subject.resize((144, 432), Image.Resampling.LANCZOS).rotate(-24, Image.Resampling.BICUBIC, expand=True)
        image.alpha_composite(sprite, ((800-sprite.width)//2, (600-sprite.height)//2))
    elif kind == "fish":
        image.alpha_composite(secondary.resize((350, 175), Image.Resampling.LANCZOS)
                              .transpose(Image.Transpose.FLIP_LEFT_RIGHT), (203, 126))
        image.alpha_composite(subject.resize((435, 218), Image.Resampling.LANCZOS), (198, 241))
    else:
        target = (524, 262) if kind == "mouse" else (422, 422)
        sprite = subject.resize(target, Image.Resampling.LANCZOS)
        if kind == "bug":
            sprite = sprite.rotate(-20, Image.Resampling.BICUBIC)
        image.alpha_composite(sprite, ((800-sprite.width)//2, (600-sprite.height)//2-8))
    return image


def icon(foreground=False):
    a = Art((1024, 1024))
    if not foreground:
        a.shape([(0, 0), (1024, 0), (1024, 1024), (0, 1024)],
                ["#18314d", "#194868", "#142842"])
        a.oval((128, 128, 896, 896), ["#2b7084", "#295b77", "#203c59"], "#518d9d", 4)
        a.oval((150, 150, 874, 874), None, "#3c6c84", 2)
    # Keep the mark and its whiskers inside the adaptive icon's central square.
    a.shape("M 290 494 C 266 433 275 336 297 261 Q 314 220 358 251 "
            "L 449 328 Q 511 309 575 327 L 671 251 Q 711 222 728 264 "
            "C 751 348 763 425 733 495 C 760 547 751 603 723 646 "
            "C 679 718 594 756 512 756 C 422 756 347 721 301 650 "
            "C 272 604 262 547 290 494 Z", ["#fff4bf", "#f3db85", "#e7b85a"], "#142c44", 12)
    a.shape("M 308 421 Q 298 346 317 282 Q 355 298 403 349 Z",
            ["#e9aa91", "#d3827a"])
    a.shape("M 716 419 Q 726 346 707 282 Q 667 299 621 349 Z",
            ["#e9aa91", "#d3827a"])
    a.shape("M 307 587 Q 355 520 425 543 Q 477 561 512 598 Q 548 562 599 543 "
            "Q 668 521 717 587 C 707 678 616 730 512 735 C 401 728 322 679 307 587 Z",
            ["#fff1bb", "#f7df98"])
    for x in (411, 613):
        a.oval((x-40, 450, x+40, 545), ["#234a61", "#102d43"])
        a.oval((x-20, 469, x+9, 499), "#fffae1")
        a.oval((x+12, 504, x+22, 514), "#8ecfd6")
    a.shape("M 484 579 Q 512 564 540 579 Q 544 593 512 612 Q 480 593 484 579 Z",
            ["#c87372", "#924f5e"])
    a.line("M 512 607 L 512 628 Q 494 658 463 636", "#344251", 8)
    a.line("M 512 628 Q 533 658 561 636", "#344251", 8)
    for direction in (-1, 1):
        for y, tilt in [(569, -23), (600, 8), (628, 32)]:
            a.line([(512+direction*155, y), (512+direction*285, y+tilt)], "#273e52", 7)
    star(a, 741, 250, 37, 50, "#a7edf0")
    star(a, 291, 754, 29, 39, "#a7edf0")
    return a.finish()
