import math
import random

from PIL import Image, ImageDraw, ImageChops

from art import Art, outline, star


def feather():
    a = Art((256, 768))
    a.shadow((48, 167, 220, 704), (40, 53, 73, 47), 9)
    a.line("M 128 4 Q 104 12 111 35 Q 116 46 128 48 Q 148 46 147 28 Q 147 9 128 4",
           "#86664e", 7)
    a.line("M 129 7 Q 108 14 116 32 Q 120 42 129 43 Q 143 41 143 26 Q 143 13 129 7",
           "#edca8a", 3)
    feathers = [
        (174, 650, 209, ["#fbf4a2", "#f2d466", "#ce9739", "#a7754e"], "#fff2b8", 18),
        (81, 621, 45, ["#bff4ec", "#65d7e4", "#2d81c5", "#424f91"], "#d6f9eb", 8),
        (126, 736, 137, ["#f2f6ae", "#eee17b", "#e2b44d", "#a86f36"], "#fff4bd", 19),
        (158, 691, 184, ["#a1eaf1", "#3caacf", "#3561b1", "#273c73"], "#ccf1f3", 6),
    ]
    for base, end, tip, palette, rib, lean in feathers:
        # Sample a curved rachis and build serrated vanes on each side.
        length = end-53
        center = lambda t: 128*(1-t)+tip*t+lean*math.sin(math.pi*t)
        half = lambda t: (31+abs(base-126)*.22)*math.sin(math.pi*t)**.72
        sides = []
        for direction in (-1, 1):
            side = [(128, 53)]
            for i in range(1, 51):
                t = i/51
                spread = half(t)*(1 if i%2 else .82)
                side.append((center(t)+direction*spread, 53+length*t-(4 if i%2 else 0)))
            sides.append(side+[(tip, end)])
        a.shape(sides[0]+sides[1][::-1], palette)
        for i in range(4, 44):
            t = i/48
            y = 53+length*t
            for direction in (-1, 1):
                x = center(t)+direction*half(t)*.90
                a.line([(center(t-.028), y-20), ((center(t)+x)/2, y-8), (x, y)],
                       rib if i%4 == 0 else palette[1], .75)
        a.line([(center(i/36), 53+length*i/36) for i in range(37)], rib, 2.6)
    a.shape("M 111 42 Q 129 34 146 44 L 143 87 Q 128 97 112 86 Z",
            ["#b88d70", "#6f4c45", "#473443"], "#543b3d")
    for y in range(47, 89, 7):
        a.line(f"M 113 {y} Q 130 {y+7} 144 {y-1}", "#dfbd7f", 3)
    return a.finish()


def yarn():
    a = Art((512, 512))
    a.shadow((89, 198, 429, 455), (46, 64, 102, 89), 13)
    tail = ("M 155 360 C 90 378 85 427 128 435 C 176 449 126 482 81 459 "
            "C 58 448 64 423 38 433")
    a.line(tail, "#23456c", 14)
    a.line(tail, "#4386ba", 10)
    a.glaze(tail, (183, 235, 243, 168), 2)
    a.oval((90, 77, 422, 409), ["#68c9e0", "#447ec9", "#233a76", "#222b55"], "#253766", 3)
    rng = random.Random(126)
    clip = Image.new("L", a.im.size)
    ImageDraw.Draw(clip).ellipse((92*a.s, 79*a.s, 420*a.s, 407*a.s), fill=255)
    palette = ["#70c9df", "#54a9d7", "#437fc6", "#526db4", "#4465a4", "#376bb1"]
    for idx, (angle, first, last) in enumerate([(-.96, -160, -51), (.75, -67, 25),
                                               (-.70, 20, 99), (.58, 94, 170)]):
        strands = Art(a.size, a.s)
        for dist in range(first, last, 7):
            bends = [(-177, dist+34), (-76, dist-12), (65, dist-12), (177, dist+28)]
            coords = [(256+x*math.cos(angle)-y*math.sin(angle),
                       243+x*math.sin(angle)+y*math.cos(angle)) for x, y in bends]
            s = "M %.3f %.3f C %.3f %.3f %.3f %.3f %.3f %.3f" % tuple(n for p in coords for n in p)
            strands.line(s, "#294775", 8)
            strands.line(s, palette[(rng.randrange(3)+idx)%len(palette)], 5.7)
            strands.glaze(s, (201, 245, 244, 87), 1)
        strands.im.putalpha(ImageChops.multiply(strands.im.getchannel("A"), clip))
        a.im.alpha_composite(strands.im)
    a.glaze("M 137 156 Q 183 96 250 94", (211, 255, 243, 191), 3)
    return a.finish()


def treat():
    a = Art((256, 256))
    a.shadow((24, 120, 225, 192), blur=8)
    spec = ("M 77 109 C 125 73 175 77 220 112 Q 246 131 218 153 C 167 189 120 181 77 151 "
            "Q 50 183 23 175 Q 17 159 41 131 Q 19 103 23 86 Q 51 81 77 109 Z")
    a.shape(spec, ["#ffcf80", "#ce8f57", "#81503e"], "#774b3c", 3)
    a.glaze("M 80 116 C 131 84 174 88 207 111", (255, 232, 175, 192), 3)
    a.line("M 176 106 Q 161 128 176 151", "#a3654a", 3)
    a.oval((192, 118, 203, 129), ["#976047", "#664139"])
    rng = random.Random(77)
    for _ in range(78):
        x, y = rng.randrange(81, 199), rng.randrange(93, 168)
        if ((x-147)/63)**2+((y-130)/34)**2 < .92:
            r = rng.uniform(.7, 2.1)
            a.oval((x-r, y-r, x+r, y+r), rng.choice(["#ae7250", "#e8ae74", "#be8054"]))
    return a.finish()


def paw(a, color):
    a.shape("M 128 102 C 105 102 91 125 78 142 C 55 168 59 199 84 207 "
            "C 105 214 113 197 128 197 C 143 197 151 214 172 207 C 197 199 201 169 178 142 "
            "C 165 125 151 102 128 102 Z", color)
    for spec in (
        "M 69 80 C 55 57 31 64 31 88 C 29 111 44 129 59 126 C 77 123 81 99 69 80 Z",
        "M 109 41 C 91 34 77 53 79 75 C 81 93 92 105 105 100 C 125 93 131 53 109 41 Z",
        "M 147 41 C 165 34 179 53 177 75 C 175 93 164 105 151 100 C 131 93 125 53 147 41 Z",
        "M 187 80 C 201 57 225 64 225 88 C 227 111 212 129 197 126 C 179 123 175 99 187 80 Z",
    ):
        a.shape(spec, color)


def effect(kind):
    size = 256 if kind in ("paw_print", "sparkle") else 512
    a = Art((size, size))
    if kind == "paw_print":
        paw(a, "white")
    elif kind == "sparkle":
        star(a, 127, 133, 83, 95, "white")
        star(a, 199, 68, 24, 30, (255, 255, 255, 214))
        star(a, 50, 194, 17, 23, (255, 255, 255, 186))
    elif kind == "ripple":
        a.oval((29, 29, 483, 483), None, (255, 255, 255, 247), 5)
    else:
        a.shape("M 123 349 C 86 317 98 260 59 211 C 116 218 135 280 171 285 "
                "C 203 291 178 180 196 117 C 246 147 223 276 257 283 "
                "C 283 283 301 227 307 190 C 354 225 319 294 352 284 "
                "C 384 269 403 208 463 201 C 414 244 425 315 387 350 "
                "C 337 396 170 394 123 349 Z", (255, 255, 255, 223))
        a.glaze("M 145 349 Q 253 398 368 350", (255, 255, 255, 244), 5)
        for x, y, rx, ry in [(70, 152, 10, 19), (131, 198, 8, 15), (186, 81, 13, 22),
                             (265, 120, 10, 19), (331, 145, 11, 17), (394, 191, 9, 14),
                             (455, 151, 13, 18), (56, 307, 7, 12), (454, 291, 9, 13)]:
            a.oval((x-rx, y-ry, x+rx, y+ry), (255, 255, 255, 224))
    return a.finish()
