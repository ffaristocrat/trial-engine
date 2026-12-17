#!/usr/bin/env python3
"""Draws the sample case's pictures as SVG files: people, clues, gifts, comic panels, title and icon.

    tools/make_sample_art.py

Everything is drawn from the shapes below, so it is original. The results are CC0; see sample_game/LICENSE.md. Run it again after changing something.
"""
import pathlib

GAME = pathlib.Path(__file__).resolve().parent.parent / "sample_game"
LINE = "#1b1a2b"


def shape(d, fill, line=LINE, width=5, more=""):
    return f'<path d="{d}" fill="{fill}" stroke="{line}" stroke-width="{width}" stroke-linejoin="round" stroke-linecap="round" {more}/>'


def stroke(d, color, width):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


def dot(x, y, r, fill, line=None, width=5):
    edge = f' stroke="{line}" stroke-width="{width}"' if line else ""
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"{edge}/>'


def oval(x, y, rx, ry, fill, line=None, width=5):
    edge = f' stroke="{line}" stroke-width="{width}"' if line else ""
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{fill}"{edge}/>'


def box(x, y, w, h, fill, r=0, line=LINE, width=5):
    edge = f' stroke="{line}" stroke-width="{width}"' if line else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"{edge}/>'


def save(name, width, height, parts):
    path = GAME / name
    path.parent.mkdir(parents=True, exist_ok=True)
    body = "\n".join(parts)
    path.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">\n{body}\n</svg>\n')


# ---------------------------------------------------------------- people

def arm(points, sleeve, skin):
    """An arm from shoulder to hand through an elbow, outlined."""
    (ax, ay), (bx, by), (cx, cy) = points
    d = f"M{ax} {ay} Q{bx} {by} {cx} {cy}"
    return [stroke(d, LINE, 54), dot(cx, cy, 23, skin, LINE), stroke(d, sleeve, 44)] + \
        [dot(cx + (cx - bx) * 0.06, cy + (cy - by) * 0.06, 21, skin, LINE)]


ARMS = {  # pose -> left arm, right arm, as shoulder, elbow, hand
    "down": [[(150, 350), (112, 450), (126, 560)], [(310, 350), (348, 450), (334, 560)]],
    "chin": [[(150, 350), (120, 470), (236, 478)], [(310, 350), (366, 470), (268, 306)]],
    "hips": [[(150, 350), (54, 440), (146, 524)], [(310, 350), (406, 440), (314, 524)]],
    "crossed": [[(150, 350), (96, 480), (262, 452)], [(310, 350), (364, 480), (204, 426)]],
    "up": [[(150, 350), (70, 450), (84, 318)], [(310, 350), (390, 450), (376, 318)]],
    "clasped": [[(150, 350), (112, 480), (216, 540)], [(310, 350), (348, 480), (246, 540)]],
    "wave": [[(150, 350), (112, 450), (126, 560)], [(310, 350), (408, 420), (388, 268)]],
}
MOODS = {  # pose -> arms, brows (inner lift, outer lift), eyes, mouth
    "default": ("down", (0, 0), "open", "M206 246 Q230 254 254 246"),
    "smile": ("wave", (4, 0), "happy", "M200 238 Q230 272 260 238 Z"),
    "think": ("chin", (3, 7), "aside", "M214 250 Q232 244 248 250"),
    "sad": ("clasped", (12, -5), "low", "M206 256 Q230 240 254 256"),
    "surprised": ("up", (12, 12), "wide", None),
    "smug": ("hips", (-4, 8), "half", "M204 246 Q238 262 262 236"),
    "angry": ("crossed", (-15, 6), "open", "M206 256 Q230 246 254 256"),
}


def face(mood, skin, glasses=False, moustache=None, brow="#33263a"):
    _, (inner, outer), eyes, mouth = MOODS[mood]
    out = []
    for side in (-1, 1):
        x = 230 + side * 37
        if eyes == "happy":
            out.append(stroke(f"M{x-14} 204 Q{x} 186 {x+14} 204", LINE, 6))
        else:
            height = {"wide": 19, "half": 10, "low": 12}.get(eyes, 15)
            y = 200 + (4 if eyes in ("low", "half") else 0)
            out.append(oval(x, y, 13, height, "#ffffff", LINE, 4))
            shift = {"aside": 5, "low": 0}.get(eyes, 0)
            out.append(dot(x + shift, y + (3 if eyes == "low" else -3 if eyes == "aside" else 0), 6.5, LINE))
            out.append(dot(x + shift + 2, y - 3, 2, "#ffffff"))
        # The inner end of each brow is nearer to the nose.
        out.append(stroke(f"M{x - side*16} {172 - inner} L{x + side*17} {172 - outer}", brow, 7))
    out.append(stroke("M230 212 Q236 224 228 227", LINE, 4))
    if mouth is None:
        out.append(oval(230, 254, 11, 14, "#7d2f3d", LINE, 4))
    elif mouth.endswith("Z"):
        out.append(shape(mouth, "#7d2f3d", width=4))
    else:
        out.append(stroke(mouth, LINE, 5))
    if moustache:
        out.append(shape("M230 232 Q206 226 190 246 Q212 250 230 242 Q248 250 270 246 Q254 226 230 232 Z", moustache, width=4))
    if glasses:
        for x in (193, 267):
            out.append(f'<circle cx="{x}" cy="200" r="25" fill="#ffffff" fill-opacity="0.18" stroke="{LINE}" stroke-width="5"/>')
        out.append(stroke("M218 198 Q230 192 242 198", LINE, 5))
    if mood in ("smile", "smug"):
        for x in (172, 288):
            out.append(f'<ellipse cx="{x}" cy="234" rx="13" ry="7" fill="#d9534f" fill-opacity="0.25"/>')
    return out


def head(skin):
    return [box(206, 262, 48, 60, skin, 14),
            oval(148, 206, 14, 20, skin, LINE), oval(312, 206, 14, 20, skin, LINE),
            shape("M150 178 Q150 100 230 100 Q310 100 310 178 L306 222 Q294 290 230 294 Q166 290 154 222 Z", skin)]


def legs(color, shoes, skirt=None):
    out = []
    for x in (170, 240):
        out += [shape(f"M{x} 560 L{x+50} 560 L{x+46} 890 L{x+4} 890 Z", color),
                shape(f"M{x-4} 884 L{x+50} 884 Q{x+58} 924 {x+44} 926 L{x-12} 926 Q{x-14} 900 {x-4} 884 Z", shoes)]
    if skirt:
        out.append(shape("M152 540 L308 540 L336 730 Q230 752 124 730 Z", skirt))
    return out


def torso(color, shirt, tie=None, long=False):
    bottom = 690 if long else 590
    out = [shape(f"M206 306 L254 306 L256 470 L204 470 Z", shirt),
           shape(f"M206 306 Q150 312 134 354 L148 {bottom} Q190 {bottom+12} 226 {bottom} L228 470 Z", color),
           shape(f"M254 306 Q310 312 326 354 L312 {bottom} Q270 {bottom+12} 234 {bottom} L232 470 Z", color)]
    if tie:
        out.append(shape("M222 312 L238 312 L246 420 L230 446 L214 420 Z", tie, width=4))
    return out


def wren(mood):
    skin, hair = "#eec39a", "#6b4630"
    return dict(skin=skin, sleeve="#c9a14a", back=[shape("M142 200 Q126 96 230 84 Q334 96 318 200 Q322 262 296 268 L164 268 Q138 262 142 200 Z", hair)],
                body=legs("#3a4160", "#2a2330") + torso("#c9a14a", "#f2ead8") +
                     [shape("M172 300 Q230 344 288 300 Q304 318 290 336 Q230 372 170 336 Q156 318 172 300 Z", "#7b3f4c"),
                      shape("M256 344 L292 336 L300 452 L266 456 Z", "#7b3f4c")],
                front=[shape("M146 186 Q140 92 230 86 Q322 92 314 186 Q300 168 292 144 Q280 166 262 140 Q244 166 222 138 Q206 168 188 146 Q172 170 146 186 Z", hair),
                       stroke("M226 88 Q236 62 256 66", LINE, 9), stroke("M226 88 Q236 62 256 66", hair, 4)], brow=hair)


def jonas(mood):
    return dict(skin="#c98f68", sleeve="#3d5a8c", back=[shape("M150 200 Q146 130 230 120 Q314 130 310 200 L300 240 L160 240 Z", "#2b2230")],
                body=legs("#2c3550", "#1f1a24") + torso("#3d5a8c", "#d9dde8", "#2b2230", long=True) +
                     [dot(188, 420, 7, "#e6bd4f", LINE, 3), dot(184, 490, 7, "#e6bd4f", LINE, 3), dot(272, 420, 7, "#e6bd4f", LINE, 3), dot(276, 490, 7, "#e6bd4f", LINE, 3),
                      f'<circle cx="300" cy="602" r="17" fill="none" stroke="{LINE}" stroke-width="10"/><circle cx="300" cy="602" r="17" fill="none" stroke="#e6bd4f" stroke-width="5"/>',
                      stroke("M296 618 L290 656 M290 644 L300 646 M306 618 L314 650 M313 640 L303 644", LINE, 11), stroke("M296 618 L290 656 M290 644 L300 646 M306 618 L314 650 M313 640 L303 644", "#e6bd4f", 5)],
                front=[shape("M158 226 Q170 290 230 294 Q290 290 302 226 Q296 268 262 268 Q230 262 198 268 Q164 268 158 226 Z", "#2b2230", width=3, more='fill-opacity="0.55"'),
                       shape("M138 150 Q136 66 230 62 Q324 66 322 150 Z", "#2c3f68"),
                       shape("M132 148 Q230 122 328 148 L334 164 Q230 142 126 164 Z", "#1d2742"), dot(230, 108, 13, "#e6bd4f", LINE, 4)], brow="#2b2230")


def cass(mood):
    hair = "#a8432f"
    return dict(skin="#f2cfb4", sleeve="#4c8a59", back=[shape("M296 120 Q398 120 392 268 Q390 372 348 416 Q352 316 318 250 Z", hair),
                                                       shape("M146 200 Q138 96 230 88 Q322 96 314 200 L304 250 L156 250 Z", hair)],
                body=legs("#f2cfb4", "#2a2330", "#2d4436") + torso("#4c8a59", "#ffffff", "#e6bd4f") + [dot(176, 396, 11, "#e6bd4f", LINE, 4)],
                front=[shape("M146 190 Q138 94 230 88 Q322 94 314 190 Q306 150 280 130 Q226 150 178 134 Q152 152 146 190 Z", hair),
                       # One hairpin, where there used to be two.
                       stroke("M290 112 L318 138", LINE, 11), stroke("M290 112 L318 138", "#cfd6e6", 5), dot(290, 112, 8, "#58b0c9", LINE, 3)], brow="#7d2f21")


def mira(mood):
    hair = "#352a48"
    return dict(skin="#dba986", sleeve="#b8607a", back=[shape("M134 210 Q118 90 230 82 Q342 90 326 210 Q334 286 312 304 L148 304 Q126 286 134 210 Z", hair)],
                body=legs("#57496b", "#2a2330", "#57496b") + torso("#b8607a", "#f5e6d3") +
                     [dot(212, 500, 6, "#f5e6d3", LINE, 3), dot(210, 540, 6, "#f5e6d3", LINE, 3)],
                front=[shape("M140 206 Q130 92 230 84 Q330 92 320 206 Q312 158 300 148 Q230 176 160 148 Q148 158 140 206 Z", hair)], glasses=True, brow=hair)


def odell(mood):
    hair = "#c9c9d4"
    return dict(skin="#e3b899", sleeve="#f0ece0", back=[shape("M144 214 Q126 150 168 130 L292 130 Q334 150 316 214 L304 246 L156 246 Z", hair)],
                body=legs("#4d4a5c", "#2a2330") + torso("#6f6a80", "#f0ece0", "#8a3b3b") +
                     [stroke("M176 470 Q206 512 232 470", LINE, 9), stroke("M176 470 Q206 512 232 470", "#e6bd4f", 4), dot(176, 470, 15, "#e6bd4f", LINE, 4), dot(176, 470, 8, "#fffbe8")],
                front=[shape("M150 176 Q132 150 166 122 Q172 142 160 176 Z", hair), shape("M310 176 Q328 150 294 122 Q288 142 300 176 Z", hair)],
                glasses=True, moustache=hair, brow="#9a9aa8")


def person(who, mood):
    look = who(mood)
    pose = ARMS[MOODS[mood][0]]
    arms = [arm(points, look["sleeve"], look["skin"]) for points in pose]
    # Arms that cross the body go over it, and a hand at the chin goes over the face.
    return look["back"] + look["body"] + head(look["skin"]) + \
        face(mood, look["skin"], look.get("glasses", False), look.get("moustache"), look["brow"]) + look["front"] + arms[0] + arms[1]


PEOPLE = {wren: ["default", "smile", "think", "sad", "surprised"], jonas: ["default", "smile", "think", "sad"],
          cass: ["default", "smug", "think", "angry", "sad"], mira: ["default", "smile", "think", "sad", "surprised"], odell: ["default"]}

# ---------------------------------------------------------------- things

GOLD, WOOD, PAPER = "#e6bd4f", "#8a5a3a", "#f5ead0"


def clock(x, y, r, hour=270, minute=0, stopped=True):
    import math
    out = [dot(x, y, r, WOOD, LINE, 6), dot(x, y, r * 0.84, "#fffbe8", LINE, 5)]
    for i in range(12):
        a = math.radians(i * 30)
        out.append(stroke(f"M{x+math.sin(a)*r*0.7:.1f} {y-math.cos(a)*r*0.7:.1f} L{x+math.sin(a)*r*0.78:.1f} {y-math.cos(a)*r*0.78:.1f}", LINE, r * 0.04))
    for angle, length, width in ((hour, 0.42, 0.08), (minute, 0.62, 0.05)):
        a = math.radians(angle)
        out.append(stroke(f"M{x} {y} L{x+math.sin(a)*r*length:.1f} {y-math.cos(a)*r*length:.1f}", LINE, r * width))
    return out + [dot(x, y, r * 0.07, "#b3403a" if stopped else GOLD, LINE, 3)]


def key(x, y, s):
    g = f'<g transform="translate({x} {y}) scale({s}) rotate(35)">'
    d = "M0 0 L150 0 M118 0 L118 34 M144 0 L144 28"
    ring = f'<circle cx="-40" cy="0" r="36" fill="none" stroke="{LINE}" stroke-width="30"/><circle cx="-40" cy="0" r="36" fill="none" stroke="{GOLD}" stroke-width="18"/>'
    return [g, stroke(d, LINE, 28), stroke(d, GOLD, 16), ring, "</g>"]


def umbrella(x, y, s):
    return [f'<g transform="translate({x} {y}) scale({s})">', stroke("M0 -20 L0 130 Q0 160 -26 160 Q-46 158 -44 138", LINE, 18), stroke("M0 -20 L0 130 Q0 160 -26 160 Q-46 158 -44 138", WOOD, 9),
            shape("M-130 20 Q-120 -100 0 -112 Q120 -100 130 20 Q98 -8 66 20 Q34 -8 0 20 Q-34 -8 -66 20 Q-98 -8 -130 20 Z", "#4c8a59", width=7),
            stroke("M0 -108 Q-50 -60 -66 18 M0 -108 Q50 -60 66 18", LINE, 5),
            *[shape(f"M{px} {py} q-9 16 0 22 q9 -6 0 -22 Z", "#7ec8f0", width=3) for px, py in ((-96, 46), (-60, 74), (70, 50), (100, 84), (40, 100))], "</g>"]


def book(x, y, s, color, mark):
    return [f'<g transform="translate({x} {y}) scale({s})">', box(-92, -116, 190, 240, PAPER, 8, width=7), shape("M-100 -122 L84 -122 L84 112 L-100 112 Q-112 112 -112 98 L-112 -108 Q-112 -122 -100 -122 Z", color, width=7),
            stroke("M-84 -120 L-84 110", LINE, 5), box(-52, -84, 106, 76, PAPER, 6), *mark, "</g>"]


def hairpin(x, y, s):
    d = "M-110 60 L70 -50 Q104 -70 84 -32 L-96 78"
    return [f'<g transform="translate({x} {y}) scale({s})">', stroke(d, LINE, 20), stroke(d, "#cfd6e6", 10), dot(88, -54, 17, "#58b0c9", LINE, 6), "</g>"]


def coins(x, y, s):
    return [f'<g transform="translate({x} {y}) scale({s})">', shape("M-70 -60 Q-120 20 -96 92 Q0 130 96 92 Q120 20 70 -60 Z", "#8a3b3b", width=7), shape("M-84 -96 Q0 -70 84 -96 L66 -50 Q0 -34 -66 -50 Z", "#a64e4e", width=7),
            stroke("M-72 -56 Q0 -36 72 -56", GOLD, 9), *[c for px, py in ((96, 96), (134, 70), (124, 110)) for c in (dot(px, py, 25, GOLD, LINE, 6), stroke(f"M{px} {py-10} L{px} {py+10}", LINE, 5))], "</g>"]


def statement(x, y, s):
    return [f'<g transform="translate({x} {y}) scale({s}) rotate(-5)">', box(-92, -120, 184, 240, PAPER, 4, width=7), *[stroke(f"M-66 {ly} L{rx} {ly}", "#6b6478", 7) for ly, rx in ((-84, 60), (-56, 66), (-28, 40), (0, 64), (28, 20))],
            stroke("M-60 76 q14 -28 24 0 q10 22 22 -6 q12 -20 22 4 q10 12 34 -4", "#b8607a", 7), "</g>"]


CARD = ["#2c3150", "#3c4268"]


def card(name, parts):
    save(name, 400, 400, [box(6, 6, 388, 388, CARD[0], 26, "#4b5280", 8), dot(200, 200, 150, CARD[1])] + parts)


def things():
    card("pictures/clues/stopped_clock.svg", clock(200, 200, 128))
    card("pictures/clues/chime_log.svg", book(206, 204, 1.0, "#5a4a7a", clock(0, -46, 30)))
    card("pictures/clues/library_key.svg", key(164, 154, 1.0))
    card("pictures/clues/wet_umbrella.svg", umbrella(204, 180, 1.0))
    card("pictures/clues/mira_statement.svg", statement(200, 200, 1.05))
    card("pictures/gifts/ships_log.svg", book(206, 204, 1.0, "#2f5f78", [stroke("M-34 -38 q12 -16 24 0 t24 0 t24 0", "#2f5f78", 7), stroke("M-34 -54 q12 -16 24 0 t24 0 t24 0", "#2f5f78", 7)]))
    card("pictures/gifts/green_tea.svg", [shape("M110 170 L290 170 Q286 300 236 310 L164 310 Q114 300 110 170 Z", "#f0ece0", width=7), stroke("M290 196 Q344 196 330 238 Q318 272 276 264", LINE, 22), stroke("M290 196 Q344 196 330 238 Q318 272 276 264", "#f0ece0", 10),
                                           oval(200, 172, 88, 20, "#8fbf6a", LINE, 6), stroke("M166 130 q-16 -24 0 -44 q14 -18 0 -40 M222 130 q-16 -24 0 -44 q14 -18 0 -40", "#dfe6f2", 9)])
    card("pictures/gifts/tin_whistle.svg", ['<g transform="rotate(-38 200 200)">', box(60, 178, 280, 44, "#cfd6e6", 12, width=7), box(60, 178, 60, 44, "#3d5a8c", 10, width=7), *[dot(x, 200, 8, LINE) for x in (168, 200, 232, 264, 296)], "</g>"])
    card("pictures/gifts/pressed_flower.svg", [box(96, 70, 208, 260, PAPER, 6, width=7), stroke("M200 300 Q196 240 204 190", "#4c8a59", 9), shape("M200 262 Q160 250 150 220 Q190 220 200 262 Z", "#6fa86f"),
                                               *[f'<g transform="rotate({a} 204 160)">' + oval(204, 126, 17, 28, "#d98aa4", LINE, 5) + "</g>" for a in range(0, 360, 60)], dot(204, 160, 15, GOLD, LINE, 5)])
    for name, parts in {"hairpin": hairpin(200, 204, 1.2), "coins": coins(184, 204, 1.0)}.items():
        card(f"pictures/comic/{name}.svg", parts)


# ---------------------------------------------------------------- comic, title and icon

def figure(x, y, s, who, mood):
    return [f'<g transform="translate({x} {y}) scale({s})">', *person(who, mood), "</g>"]


def night(w, h, lit="#3a4273"):
    return [box(0, 0, w, h, "#1d2140", line=None), *[box(x, 30, 70, 150, lit, 35, width=6) for x in range(60, w - 60, 190)]]


def shelves(w, h):
    out = [box(0, 0, w, h, "#4a3430", line=None)]
    colors = ["#8a3b3b", "#3d5a8c", "#4c8a59", GOLD, "#6f6a80", "#b8607a"]
    for row in range(0, h, 110):
        x, i = 10, row // 7
        while x < w - 20:
            width = 20 + (i * 7) % 18
            height = 66 + (i * 13) % 26
            out.append(box(x, row + 98 - height, width, height, colors[(i * 5 + row) % 6], 3, width=3))
            x += width + 3
            i += 1
        out.append(box(0, row + 98, w, 12, WOOD, width=4))
    out.append(f'<rect width="{w}" height="{h}" fill="#15142a" fill-opacity="0.45"/>')
    return out


def rain(w, h):
    return [stroke(f"M{x} {y} l-9 30", "#8fb7e0", 3) for x, y in ((37 + i * 83 % w, 11 + i * 59 % h) for i in range(40)) if x < w]


def comic():
    size = (640, 400)
    w, h = size
    panels = {
        "paid": night(w, h, "#e08a5a") + figure(40, 40, 0.75, cass, "smug") + figure(290, 40, 0.75, mira, "sad") + coins(320, 330, 0.42),
        "key": [box(0, 0, w, h, "#3f4a66", line=None), box(330, 60, 230, 260, WOOD, 8, width=7), dot(445, 118, 8, GOLD, LINE, 4)] + key(424, 176, 0.62) + clock(590, 60, 40, 255, 180, False) + figure(30, 50, 0.75, cass, "think"),
        "winding": shelves(w, h) + clock(420, 190, 140, 250, 150, False) + figure(20, 60, 0.75, odell, "default"),
        "jammed": [box(0, 0, w, h, "#2a2036", line=None)] + [p for x, y, r in ((190, 240, 130), (390, 130, 96), (500, 320, 110)) for p in gear(x, y, r)] + hairpin(320, 220, 1.1),
        "rain": [box(0, 0, w, h, "#1c2c3c", line=None), *[shape(f"M{x} 400 Q{x-40} 260 {x+10} 190 Q{x+50} 270 {x+40} 400 Z", "#2f5f4a", width=5) for x in range(0, 640, 92)]] + umbrella(380, 170, 1.1) + figure(230, 90, 0.75, cass, "angry") + rain(w, h),
        "silence": shelves(w, h) + clock(320, 130, 100) + figure(30, 130, 0.62, jonas, "think") + figure(350, 130, 0.62, mira, "surprised"),
    }
    for name, parts in panels.items():
        save(f"pictures/comic/{name}.svg", w, h, [f'<clipPath id="edge"><rect width="{w}" height="{h}"/></clipPath><g clip-path="url(#edge)">', *parts, "</g>"])


def gear(x, y, r):
    import math
    teeth, points = 12, []
    for i in range(teeth * 4):
        a = math.tau * i / (teeth * 4)
        d = r if i % 4 in (0, 1) else r * 0.82
        points.append(f"{x+math.sin(a)*d:.1f} {y-math.cos(a)*d:.1f}")
    return [shape("M" + " L".join(points) + " Z", "#b08a3c", width=6), dot(x, y, r * 0.34, "#2a2036", LINE, 6)]


def backgrounds():
    w, h = 1280, 720
    sea = [box(0, 0, w, h, "#232a52", line=None), box(0, 430, w, 290, "#18204a", line=None), dot(990, 130, 54, "#f7eccb")]
    sea += [stroke(f"M{x} {y} q22 -12 44 0 t44 0", "#3d4a86", 5) for x, y in ((90, 520), (330, 600), (560, 500), (820, 640), (1040, 540), (980, 470))]
    island = [shape("M640 440 Q700 330 840 320 L1180 310 Q1290 340 1300 450 Z", "#2b2d48", width=6),
              box(780, 180, 330, 160, "#4a4468", 4, width=6), shape("M760 184 L945 96 L1130 184 Z", "#363252", width=6), box(905, 60, 80, 120, "#4a4468", 4, width=6), shape("M895 64 L945 10 L995 64 Z", "#363252", width=6),
              *clock(945, 116, 28), *[box(x, 220, 34, 54, "#f5c866", 4, width=4) for x in (806, 860, 996, 1050)], box(928, 262, 36, 78, WOOD, 4, width=5)]
    ferry = [shape("M120 470 L420 470 L386 536 L160 536 Z", "#8a3b3b", width=6), box(190, 410, 170, 60, "#f0ece0", 6, width=6), *[dot(x, 440, 12, "#f5c866", LINE, 4) for x in (222, 274, 326)], box(250, 356, 34, 54, "#3d5a8c", 3, width=6)]
    save("pictures/island.svg", w, h, sea + island + ferry)
    morning = [box(0, 0, w, h, "#f0c9a0", line=None), dot(330, 300, 70, "#fff3d0"), box(0, 430, w, 290, "#7fa3b8", line=None)]
    morning += [stroke(f"M{x} {y} q22 -12 44 0 t44 0", "#a9c6d4", 5) for x, y in ((90, 560), (330, 620), (560, 500), (820, 640), (1040, 540), (980, 470))]
    save("pictures/island_morning.svg", w, h, morning + island + [p.replace("#3d5a8c", "#3d5a8c") for p in ferry])
    title = shelves(w, h) + [f'<rect width="{w}" height="{h}" fill="#0f1024" fill-opacity="0.55"/>'] + clock(960, 330, 250)
    save("pictures/title.svg", w, h, title)
    save("icon.svg", 256, 256, [box(6, 6, 244, 244, "#2c3150", 48, "#e6bd4f", 8)] + clock(128, 128, 92))
    save("../starter/icon.svg", 256, 256, [box(6, 6, 244, 244, "#2c3150", 48, "#e6bd4f", 8), shape("M86 62 L178 128 L86 194 Z", GOLD, width=10)])


if __name__ == "__main__":
    for who, moods in PEOPLE.items():
        for mood in moods:
            save(f"characters/{who.__name__}/art/default/{mood}.svg", 460, 940, person(who, mood))
    things()
    comic()
    backgrounds()
