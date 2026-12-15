"""Small supersampled drawing primitives shared by the original illustrations."""
import math
import re

import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFilter


def outline(spec):
    tokens = iter(re.findall(r"[MLCQZ]|-?\d+(?:\.\d+)?", spec))
    points = []

    def pair():
        return float(next(tokens)), float(next(tokens))

    for op in tokens:
        if op in "ML":
            points.append(pair())
        elif op == "Z":
            points.append(points[0])
        else:
            a = points[-1]
            b, c = pair(), pair()
            d = pair() if op == "C" else None
            for step in range(1, 21):
                t = step / 20
                s = 1 - t
                if d:
                    points.append(tuple(s**3*x + 3*s*s*t*y + 3*s*t*t*z + t**3*w
                                        for x, y, z, w in zip(a, b, c, d)))
                else:
                    points.append(tuple(s*s*x + 2*s*t*y + t*t*z
                                        for x, y, z in zip(a, b, c)))
    return points


class Art:
    def __init__(self, size, scale=2):
        self.size, self.s = size, scale
        self.im = Image.new("RGBA", tuple(n * scale for n in size))

    def shape(self, points, colors, edge=None, width=2, ellipse=False):
        if isinstance(points, str):
            points = outline(points)
        pixels = [(round(x*self.s), round(y*self.s)) for x, y in points]
        painter = ImageDraw.Draw(self.im)
        if colors is None or isinstance(colors, (str, tuple)):
            if ellipse:
                painter.ellipse(pixels, colors, edge, round(width*self.s))
            else:
                painter.polygon(pixels, colors)
                if edge:
                    painter.line(pixels + [pixels[0]], edge, round(width*self.s), joint="curve")
            return
        xs, ys = zip(*pixels)
        left, top, right, bottom = min(xs), min(ys), max(xs)+1, max(ys)+1
        w, h = right-left, bottom-top
        local = [(x-left, y-top) for x, y in pixels]
        mask = Image.new("L", (w, h))
        draw_mask = ImageDraw.Draw(mask)
        (draw_mask.ellipse if ellipse else draw_mask.polygon)(local, 255)
        y, x = np.ogrid[0:h, 0:w]
        light = np.clip((y/max(h-1, 1))*0.83 + (x/max(w-1, 1))*0.17, 0, 1)
        palette = np.array([ImageColor.getrgb(color) for color in colors])
        film = np.stack([np.interp(light, np.linspace(0, 1, len(palette)), c)
                         for c in palette.T], axis=-1)
        tile = Image.fromarray(np.uint8(film)).convert("RGBA")
        tile.putalpha(mask)
        self.im.alpha_composite(tile, (left, top))
        if edge:
            if ellipse:
                painter.ellipse(pixels, outline=edge, width=round(width*self.s))
            else:
                painter.line(pixels + [pixels[0]], edge, round(width*self.s), joint="curve")

    def oval(self, box, colors, edge=None, width=2):
        self.shape([box[:2], box[2:]], colors, edge, width, ellipse=True)

    def line(self, points, color, width=2):
        if isinstance(points, str):
            points = outline(points)
        pixels = [(round(x*self.s), round(y*self.s)) for x, y in points]
        draw = ImageDraw.Draw(self.im)
        draw.line(pixels, color, max(1, round(width*self.s)), joint="curve")
        r = width*self.s/2
        for x, y in (pixels[0], pixels[-1]):
            draw.ellipse((x-r, y-r, x+r, y+r), color)

    def glaze(self, spec, color, width=2):
        ink = Art(self.size, self.s)
        ink.line(spec, color, width)
        self.im.alpha_composite(ink.im)

    def shadow(self, box, color=(12, 24, 42, 76), blur=9):
        layer = Image.new("RGBA", self.im.size)
        ImageDraw.Draw(layer).ellipse(tuple(round(n*self.s) for n in box), color)
        self.im.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur*self.s)))

    def finish(self):
        return self.im.resize(self.size, Image.Resampling.LANCZOS)


def eye(a, x, y, r, glint="#fff8db"):
    a.oval((x-r*1.25, y-r*1.25, x+r*1.25, y+r*1.25), "#bcb1a0")
    a.oval((x-r, y-r, x+r, y+r), ["#2f3b45", "#090f1c"])
    a.oval((x-r*.60, y-r*.67, x+r*.08, y+r*.01), glint)


def star(a, x, y, rx, ry, color):
    a.shape([(x + math.cos(i*math.pi/4)*rx*(1 if i%2 == 0 else .19),
              y + math.sin(i*math.pi/4)*ry*(1 if i%2 == 0 else .19))
             for i in range(8)], color)
