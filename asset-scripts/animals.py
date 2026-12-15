"""Layered animal illustrations with shared anatomy across animation frames."""
import math
import random

from art import Art, eye, outline


def mouse(frame):
    a = Art((512, 256))
    idle = frame is None
    phase = 0 if idle else [0, 1, 0, -1][frame]
    stride = 0 if idle else [-1, 0, 1, 0][frame]
    a.shadow((161, 156, 448, 222))
    tail = (f"M 248 155 C 175 143 148 {209+phase*11} 100 {207+phase*10} "
            f"C 62 {205+phase*10} 62 {149+phase*8} 24 {158+phase*17}")
    a.line(tail, "#685461", 12)
    a.line(tail, "#ab8085", 7)
    a.glaze(tail, (255, 199, 183, 112), 2)
    for x, y, step in [(215, 161, -stride), (346, 153, stride),
                       (263, 166, stride), (364, 166, -stride)]:
        dx = step*33
        if idle and x >= 346:
            y -= 15 if x == 364 else 2
            dx = 26 if x == 364 else -10
        a.shape(f"M {x-21} {y} Q {x-9} {y+29} {x+dx-12} {y+41} "
                f"Q {x+dx+17} {y+48} {x+dx+25} {y+38} "
                f"Q {x+dx+19} {y+28} {x+dx+2} {y+29} L {x+19} {y-7} Z",
                ["#979ba5", "#5a6071", "#aa7e85"], "#4d4d5d")
        for toe in range(3):
            a.line([(x+dx+10+toe*5, y+35), (x+dx+13+toe*4, y+40)], "#765764", 1.3)
    a.shape("M 164 146 C 159 98 209 62 271 66 C 326 68 372 90 385 127 "
            "C 406 177 352 197 278 198 C 224 198 166 183 164 146 Z",
            ["#e0dfe1", "#9b9eab", "#666e82", "#414958"], "#444c5f", 3)
    a.oval((342, 53, 390, 115), ["#b6b2be", "#68687b"], "#555667")
    a.oval((350, 61, 385, 105), ["#d7abae", "#936775"])
    muzzle = -23 if idle else 0
    a.shape(f"M 323 107 C 356 80 391 85 414 {111+muzzle} "
            f"C 431 {124+muzzle} 436 {132+muzzle} 455 {138+muzzle} "
            f"C 469 {146+muzzle} 450 {163+muzzle} 424 {171+muzzle} "
            "C 375 192 345 172 326 154 C 315 143 312 121 323 107 Z",
            ["#d7d8df", "#a8a6b0", "#5d6678"], "#4f5365")
    a.oval((302, 62, 361, 127), ["#cac7cd", "#878697", "#5c6172"], "#535568", 2)
    a.oval((311, 72, 354, 117), ["#e4bdc2", "#b48291", "#755668"])
    a.glaze("M 313 98 Q 315 80 328 76", (255, 225, 217, 176), 2)
    rng = random.Random(163)
    for _ in range(112):
        x, y = rng.randrange(176, 347), rng.randrange(79, 188)
        if ((x-255)/86)**2 + ((y-134)/56)**2 < .90:
            color = "#aeb2bd" if y < 130 else "#798393"
            a.line([(x, y), (x+5+rng.random()*7, y-2+rng.random()*4)], color, .75)
    eye(a, 407, 124+muzzle, 9)
    a.oval((446, 134+muzzle, 464, 148+muzzle), ["#edb5b7", "#985c6b", "#584051"])
    for i in range(4):
        y = 144+muzzle+i*4
        x = 433-(i%2)*6
        a.oval((x-1, y-1, x+1, y+1), "#695a64")
        a.line(f"M {x} {y} Q {x+25} {y-9+i*4} {488-i*3} {y-15+i*8}",
               "#eee6dd" if i < 2 else "#b1a5a9", 1.5)
    return a.finish()


def hole():
    a = Art((384, 256))
    a.shadow((30, 216, 359, 249), blur=6)
    a.shape("M 36 229 L 36 151 C 36 69 100 19 192 19 C 284 19 348 69 348 151 "
            "L 348 229 Z", ["#f1cca0", "#c28b5d", "#936047"], "#70492f", 3)
    a.shape("M 59 222 L 59 155 C 59 83 119 41 192 41 C 265 41 325 83 325 155 "
            "L 325 222 Z", ["#744c39", "#432d2a"], "#9f6c47")
    a.shape("M 74 220 L 74 156 C 74 85 126 54 192 54 C 258 54 310 85 310 156 "
            "L 310 220 Z", ["#0c1020", "#16141c", "#291e24"])
    a.shape("M 74 220 Q 192 184 310 220 Z", ["#201920", "#53362e"])
    a.line("M 38 230 L 346 230", "#eac49c", 4)
    for offset in (0, 5, 10):
        a.line(f"M {41+offset} 210 L {41+offset} 153 C {40+offset} 74 106 {27+offset} "
               f"192 {27+offset} C 278 {27+offset} {344-offset} 74 {343-offset} 153 "
               f"L {343-offset} 207", "#ce9b73", 1)
    return a.finish()


FISH = {
    "gold": (["#ffdc83", "#ffa134", "#df5c2c", "#97351f"], "#9a4824", "#ffcc76"),
    "koi": (["#fff8ea", "#f7efdc", "#b2c5cf", "#688c9e"], "#657f8d", "#e5ebdf"),
    "blue": (["#dcffbc", "#5ee1ea", "#2088d7", "#243d90"], "#215093", "#8edcf6"),
}


def fish(kind, frame):
    a = Art((512, 256))
    palette, edge, ray = FISH[kind]
    wave = [0, 31, 0, -31][frame]
    width = [1, .86, .72, .86][frame]

    def y(value):
        return round(128 + (value-128)*width + wave)

    a.shadow((103, 129, 463, 191), (22, 63, 100, 53), 11)
    if kind == "gold":
        a.shape(f"M 196 113 C 139 110 128 {y(62)} 48 {y(45)} "
                f"C 69 {y(74)} 41 {y(85)} 60 {y(102)} Q 70 {y(122)} 103 {y(127)} "
                f"C 66 {y(133)} 48 {y(162)} 57 {y(179)} Q 69 {y(193)} 43 {y(211)} "
                f"C 112 {y(205)} 153 148 198 142 Z", palette, edge)
    else:
        a.shape(f"M 196 113 C 143 117 130 {y(76)} 58 {y(52)} "
                f"C 54 {y(88)} 86 {y(114)} 92 {y(127)} "
                f"C 83 {y(145)} 55 {y(162)} 56 {y(202)} "
                f"C 116 {y(184)} 154 146 198 142 Z", palette, edge)
    for i in range(9):
        end_y = 63+i*16
        a.glaze(f"M 171 {124+i*2} Q 124 {125+wave*.75+i*4} "
                f"{62+30*math.sin(i*math.pi/8):.1f} {y(end_y)}",
                (*tuple(int(ray[j:j+2], 16) for j in (1, 3, 5)), 146), 1.6)
    for side in (-1, 1):
        a.shape(f"M 365 {128+side*28} C 344 {128+side*59} 311 {128+side*69} "
                f"267 {128+side*(64 if kind != 'gold' else 84)} "
                f"Q 281 {128+side*35} 314 {128+side*23} Z", palette, edge)
        for i in range(5):
            a.line(f"M {353-i*8} {128+side*34} Q {321-i*7} {128+side*53} "
                   f"{303-i*6} {128+side*(57+i*2)}", ray, 1.2)
    depth = {"gold": 55, "koi": 42, "blue": 39}[kind]
    a.shape(f"M 144 {123+wave*.3} C 216 {117-depth*.65} 261 {125-depth} 323 {125-depth} "
            f"C 391 {125-depth} 438 92 462 115 C 481 134 449 156 404 168 "
            f"C 304 {135+depth} 225 {135+depth*.67} 144 {138+wave*.3} Z",
            palette, edge, 2.5)
    if kind == "koi":
        for spec in (
            "M 200 113 C 219 104 240 95 254 96 C 279 92 263 112 277 119 C 290 136 259 150 245 143 C 232 139 209 145 215 129 Q 218 118 200 113 Z",
            "M 292 88 C 318 82 347 84 363 88 C 372 105 344 117 357 130 C 365 143 339 162 321 151 C 315 145 323 132 305 128 C 286 123 302 112 291 104 Z",
            "M 380 93 C 402 94 426 103 432 115 Q 438 140 413 151 C 400 152 411 139 396 134 C 371 130 389 110 380 93 Z",
        ):
            a.shape(spec, ["#fc8b65", "#e45442", "#b22f38"])
    for row in range(-3, 4):
        for col in range(8):
            x = 204+col*21+(row%2)*9
            y0 = 130+row*(depth*.235)
            if ((x-302)/106)**2 + ((y0-130)/(depth*.82))**2 < 1:
                a.glaze(f"M {x} {y0-6:.1f} Q {x+15} {y0:.1f} {x} {y0+6:.1f}",
                        (255, 247, 220, 104 if row <= 0 else 67), 1.5)
    a.glaze("M 191 123 C 253 109 288 97 365 105", (255, 255, 240, 116), 3)
    a.glaze("M 395 101 Q 369 127 393 154", (24, 43, 54, 128), 2)
    eye(a, 431, 110, 6.6)
    eye(a, 431, 150, 5.3)
    a.glaze("M 457 125 Q 464 130 457 136", (45, 34, 45, 169), 1.6)
    if kind == "koi":
        a.line("M 451 124 Q 465 111 473 114", "#ded4b7", 2)
        a.line("M 451 139 Q 465 151 472 147", "#ded4b7", 2)
    return a.finish()


def bug(kind, frame=0, flying=False):
    a = Art((256, 256))
    lady = kind == "ladybug"
    a.shadow((66, 69, 190, 222), blur=8)
    for direction in (-1, 1):
        mirror = lambda x: 128+direction*x
        for i, (y, end_y) in enumerate([(98, 73), (127, 132), (153, 196)]):
            stride = (1 if (frame+i+(direction==1)) % 2 else -1)*10
            path = [(mirror(34), y), (mirror(63+i*2), end_y-8),
                    (mirror(80+i*2), end_y+stride), (mirror(87+i*2), end_y+stride+7)]
            a.line(path, "#24273c", 7)
            a.line(path[:-1], "#657181", 2)
        a.line(f"M {mirror(15)} 73 Q {mirror(20)} 43 {mirror(43)} 31", "#303449", 5)
        x = mirror(43)
        a.oval((x-4, 27, x+4, 35), "#4c5669")
    a.oval((93, 51, 163, 113), ["#53637b", "#191d2e", "#111623"], "#151929")
    for x in (107, 149):
        a.oval((x-6, 61, x+6, 72), "#e5e4c9" if lady else "#9aebeb")
    a.oval((77, 82, 179, 206), ["#4c566b", "#1d2132", "#141726"], "#151a29")
    if flying:
        for direction in (-1, 1):
            def wing(spec, colors, edge=None):
                a.shape([(128+direction*x, y) for x, y in outline(spec)], colors, edge)
            wing("M 9 104 C 32 91 80 109 104 150 C 131 198 91 231 67 207 "
                 "C 43 186 23 137 9 104 Z", ["#fff2b0", "#f6d58a", "#db9a67"], "#a16659")
            for y in (146, 161, 177, 193):
                a.line([(128+direction*14, 106), (128+direction*68, y),
                        (128+direction*93, y+13)], "#f5e6af", 1.4)
    palette = (["#ffce62", "#ff7948", "#d9323e", "#6d233b"] if lady else
               ["#def899", "#66e5ac", "#248dad", "#174660", "#282950"])
    for direction in (-1, 1):
        spec = ("M 3 83 C 48 65 81 81 85 107 C 84 134 53 149 24 147 "
                "L 5 137 Z" if flying else
                "M 2 84 C 39 75 60 102 60 140 C 60 178 38 208 3 211 "
                "Q 9 154 2 84 Z")
        a.shape([(128+direction*x, y) for x, y in outline(spec)], palette, "#39334a", 2)
        if lady:
            spots = [(24, 100, 8), (44, 133, 10), (26, 170, 9), (15, 192, 6)]
            if flying:
                spots = [(23, 102, 8), (58, 102, 9), (45, 129, 10)]
            for x, y, r in spots:
                x = 128+direction*x
                a.oval((x-r, y-r, x+r, y+r), ["#403548", "#1d2134"])
        else:
            for i in range(7):
                x = 128+direction*(12+i*5)
                a.glaze(f"M {x} {88+i*3} Q {x+direction*13} 139 "
                        f"{x-direction*6} {204-i*5}", (193, 250, 213, 100), 1.4)
        x = 128+direction*16
        a.glaze(f"M {x} 91 Q {x+direction*23} 89 {x+direction*31} 105",
                (255, 251, 217, 180), 3.2)
    return a.finish()


def butterfly(frame):
    a = Art((512, 512))
    compression = [1, .72, .27, .66][frame]
    a.shadow((256-183*compression, 257, 256+183*compression, 369), (32, 41, 61, 68), 14)
    for direction in (-1, 1):
        def points(spec):
            return [(256+direction*x*compression, y) for x, y in outline(spec)]

        def wing(spec, colors, edge=None):
            a.shape(points(spec), colors, edge, 2)

        wing("M 6 239 C 60 217 168 229 170 304 C 177 361 141 394 107 389 "
             "C 91 413 66 407 59 374 C 30 369 20 331 6 285 Z",
             ["#6fdaf5", "#327ebc", "#22305d"], "#263254")
        wing("M 15 258 C 63 226 144 247 147 298 C 153 339 128 355 105 349 "
             "Q 85 383 64 345 Q 50 347 15 280 Z", ["#eef99b", "#e6cf57", "#53aebb"])
        wing("M 10 255 C 64 185 137 111 200 91 C 230 88 240 126 230 162 "
             "C 233 226 200 272 155 279 C 113 295 66 291 10 270 Z",
             ["#5c93bf", "#233a71", "#222c50"], "#202b46")
        wing("M 24 252 C 86 185 156 121 197 111 C 214 113 215 132 207 155 "
             "C 214 206 182 245 144 250 C 100 268 66 276 24 264 Z",
             ["#fff2aa", "#efce58", "#ca9440", "#559fb6"])
        for spec in ("M 18 261 Q 109 209 204 137", "M 22 263 Q 125 231 202 193",
                     "M 27 268 Q 116 269 171 240", "M 19 275 Q 104 296 138 317",
                     "M 19 278 Q 59 318 102 350", "M 19 282 Q 40 329 67 360"):
            a.line(points(spec), "#5c6772", max(1.2, 2.6*compression))
        for x, y, r in ((215, 153, 4), (216, 176, 5), (206, 207, 5),
                        (194, 233, 6), (172, 253, 4), (136, 367, 6),
                        (113, 375, 5), (80, 385, 4)):
            px = 256+direction*x*compression
            a.oval((px-r*compression, y-r, px+r*compression, y+r), "#b4eaf0")
        a.line(points("M 7 175 Q 19 141 41 124"), "#343753", 3)
        x = 256+direction*41*compression
        a.oval((x-3, 121, x+3, 127), "#343753")
    a.oval((247, 194, 265, 333), ["#9191a0", "#38384e", "#232a47"], "#272f45")
    for y in range(243, 321, 11):
        a.line([(251, y), (261, y)], "#686a80", 1.4)
    a.oval((243, 188, 269, 242), ["#9b956e", "#55586a", "#272e49"])
    a.oval((245, 168, 267, 194), ["#656a7d", "#2b3049"])
    return a.finish()


def bird(state):
    a = Art((512, 512))
    flight = isinstance(state, int)
    peck = state == "peck"
    dy = 48 if peck else 0
    if not flight:
        a.shadow((156, 380, 409, 420), blur=10)
        for x, shift in ((266, -14), (312, 13)):
            a.line([(x, 323), (x+shift, 375), (x+shift+20, 388)], "#805449", 7)
            a.line([(x+shift, 375), (x+shift+35, 381)], "#b77e64", 5)
            a.line([(x+shift, 375), (x+shift-19, 386)], "#8d5b4c", 4)
    else:
        a.shadow((122, 350, 413, 403), (25, 35, 56, 43), 17)
        a.line("M 284 307 Q 291 328 325 329", "#966150", 5)
        a.line("M 303 309 Q 313 327 341 326", "#b17d69", 4)
    a.shape("M 213 251 C 159 252 108 272 52 276 Q 51 286 78 296 "
            "L 56 307 Q 89 326 116 311 C 150 313 201 309 239 297 Z",
            ["#ad815e", "#725340", "#3d3943"], "#523e37", 2)
    for i in range(4):
        a.line(f"M {70+i*10} {283+i*7} Q 122 {283+i*8} 205 {266+i*8}", "#ba9272", 1.6)
    a.shape("M 127 273 C 145 233 195 210 239 206 C 291 193 348 207 378 235 "
            "C 424 294 372 348 310 357 C 230 366 148 329 127 273 Z",
            ["#bc9068", "#e3c6a2", "#c4a788", "#8b6859"], "#725547", 2.5)
    head = ("M 315 247 C 324 208 349 179 392 183 C 425 186 447 211 446 242 "
            "C 446 272 418 288 369 282 C 342 281 316 271 315 247 Z")
    p = lambda spec: [(x, y + dy) for x, y in outline(spec)]
    a.shape(p(head), ["#bf9269", "#956847", "#75513f"], "#60473e", 2.5)
    a.shape(p("M 341 243 C 366 224 398 226 421 233 Q 448 259 408 277 "
              "Q 369 288 341 258 Z"), ["#fbecd0", "#d4bb9d", "#ac886d"])
    a.shape(p("M 411 251 Q 427 247 444 240 Q 440 265 420 274 Z"),
            ["#725244", "#40333a"])
    if peck:
        a.shape("M 431 287 Q 453 290 467 329 Q 442 323 430 301 Z",
                ["#aa805f", "#644237"], "#62483c")
    else:
        a.shape("M 437 227 Q 462 226 480 247 Q 461 252 440 245 Z",
                ["#c1976b", "#745043"], "#644637")
        a.line("M 445 239 L 475 246", "#4f3c37", 1.4)
    eye(a, 415, 220+dy, 10)
    angle = [-64, -10, 57, 4][state] if flight else -12
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))

    def wing(spec):
        return [(250+x*ca+y*sa, 255-x*sa+y*ca) for x, y in outline(spec)]

    length = [1, .97, .94, .75][state] if flight else .58
    for i in range(8):
        x = -int((151+i*8)*length)
        y = -int((75-i*15)*length)
        a.shape(wing(f"M 26 -26 C -31 -45 {x+39} {y-27} {x} {y} "
                     f"Q {x-8} {y+13} {x+16} {y+24} C {x+60} {y+26} -22 36 19 20 Z"),
                ["#ceb094", "#a77a5b", "#61483f"], "#654b42", 1.9)
    a.shape(wing("M 63 -13 C 38 -49 -17 -51 -69 -26 Q -100 -7 -76 26 "
                 "C -33 42 23 39 59 13 Q 71 2 63 -13 Z"),
            ["#d8ab7f", "#a47857", "#745449"], "#735348", 2)
    for i in range(8):
        x = -75+i*15
        a.line(wing(f"M {x} {14-i%2*12} Q {x+10} {22-i%2*12} "
                    f"{x+22} {13-i%2*12}"), "#e6bc93", 2)
    rng = random.Random(72)
    for _ in range(47):
        x, y = rng.randrange(342, 428), rng.randrange(192, 213)
        if ((x-391)/42)**2 + ((y-215)/23)**2 < .94:
            a.line([(x, y+dy), (x+4, y+dy+2)], "#b08462", .8)
    return a.finish()
