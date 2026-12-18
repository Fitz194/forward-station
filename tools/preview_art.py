"""Preview data/art.json the same way the game draws it (ops interpreter + scene mock)."""
import json, sys, random
from PIL import Image

ART = json.load(open(sys.argv[1]))
MODS = {m["id"]: m for m in json.load(open(sys.argv[2]))["modules"]}
ROLES = json.load(open(sys.argv[3]))["roles"]
OUT = sys.argv[4]
PAL = ART["palette"]


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def colour(name, tokens):
    if name.startswith("$"):
        return tokens[name]
    if name.startswith("#"):
        return hexc(name)
    return hexc(PAL[name])


def run(img, ops, tokens):
    W, H = img.size
    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H:
            img.putpixel((x, y), c)
    for op in ops:
        k = op[0]
        if k == "rect":
            _, x, y, w, h, c = op; c = colour(c, tokens)
            for yy in range(y, y + h):
                for xx in range(x, x + w): put(xx, yy, c)
        elif k == "px":
            _, x, y, c = op; put(x, y, colour(c, tokens))
        elif k == "hline":
            _, x, y, w, c = op; c = colour(c, tokens)
            for xx in range(x, x + w): put(xx, y, c)
        elif k == "vline":
            _, x, y, h, c = op; c = colour(c, tokens)
            for yy in range(y, y + h): put(x, yy, c)
        elif k == "frame":
            _, x, y, w, h, c = op; c = colour(c, tokens)
            for xx in range(x, x + w): put(xx, y, c); put(xx, y + h - 1, c)
            for yy in range(y, y + h): put(x, yy, c); put(x + w - 1, yy, c)
        elif k == "circle":
            _, cx, cy, r, c = op; c = colour(c, tokens)
            for yy in range(cy - r, cy + r + 1):
                for xx in range(cx - r, cx + r + 1):
                    if (xx - cx) ** 2 + (yy - cy) ** 2 <= r * r + r * 0.8: put(xx, yy, c)
        elif k == "dither":
            _, x, y, w, h, c = op; c = colour(c, tokens)
            for yy in range(y, y + h):
                for xx in range(x, x + w):
                    if (xx + yy) % 2 == 0: put(xx, yy, c)


def tokens_for(mid):
    acc = hexc(MODS[mid]["color"])
    hull0 = hexc(PAL["hull0"])
    wall = lerp(hull0, acc, 0.13)
    return {"$acc": acc, "$accD": lerp(acc, (0, 0, 0, 255), 0.45), "$wall": wall, "$wallD": lerp(wall, (0, 0, 0, 255), 0.25)}


def room(mid):
    img = Image.new("RGBA", (ART["room_w"], ART["room_h"]), (0, 0, 0, 0))
    t = tokens_for(mid)
    run(img, ART["room_base"], t)
    run(img, ART["rooms"][mid], t)
    return img


def crew_sprite(role, skin, hair, frame):
    c = ART["crew"]
    img = Image.new("RGBA", (c["w"], c["h"]), (0, 0, 0, 0))
    u = hexc(ROLES[role]["color"])
    cmap = {"h": hexc(hair), "s": hexc(skin), "U": u, "u": lerp(u, (0, 0, 0, 255), 0.3), "b": hexc(PAL["white"]),
            "L": hexc(PAL["hull2"]), "B": hexc(PAL["black"])}
    for y, row in enumerate(c["frames"][frame]):
        for x, ch in enumerate(row):
            if ch in cmap: img.putpixel((x, y), cmap[ch])
    return img


# Scene: two deck rows above and below a spine, like the game.
order = [["command_deck", "triage_bay", "surgical_theatre", "recovery_ward"],
         ["reactor", "life_support", "hangar", "stores"]]
extra_top = ["brig", "envoy_suite", "comms_intel", "isolation_ward"]
extra_bot = ["mess", "crew_quarters", "fabricator", "point_defence"]
RW, RH, G = ART["room_w"], ART["room_h"], 4
cols = 4
W = 8 + cols * (RW + G) + 40
H = 4 * (RH + G) + 14 + 24
scene = Image.new("RGBA", (W, H), hexc(PAL["void"]))
random.seed(3)
for _ in range(260):
    scene.putpixel((random.randrange(W), random.randrange(H)), hexc(PAL["star" if random.random() < 0.4 else "star2"]))
spine_y = 4 + 2 * (RH + G)
rows = {-2: 4, -1: 4 + RH + G, 1: spine_y + 14 + G, 2: spine_y + 14 + G + RH + G}
layout = {-2: extra_top, -1: order[0], 1: order[1], 2: extra_bot}
# spine
run(scene, [["rect", 6, spine_y, cols * (RW + G) + 2, 14, "hull1"], ["hline", 6, spine_y + 12, cols * (RW + G) + 2, "hull3"],
            ["rect", 6, spine_y + 13, cols * (RW + G) + 2, 1, "hull2"], ["hline", 6, spine_y, cols * (RW + G) + 2, "hull3"]], {})
for x in range(10, cols * (RW + G), 8):
    scene.putpixel((x, spine_y + 2), hexc(PAL["teal"]))
for r, mids in layout.items():
    for i, mid in enumerate(mids):
        x = 8 + i * (RW + G); y = rows[r]
        # hull frame
        run(scene, [["frame", x - 1, y - 1, RW + 2, RH + 2, "hull3"], ["frame", x - 2, y - 2, RW + 4, RH + 4, "hull0"]], {})
        scene.alpha_composite(room(mid), (x, y))
        for k, role in enumerate([MODS[mid].get("role") or "engineer"] * 2):
            sp = crew_sprite(role if role in ROLES else "engineer", ART["crew"]["skins"][(i + k + r) % 5], ART["crew"]["hair"][(i * 2 + k) % 6], k % 2)
            scene.alpha_composite(sp, (x + 14 + k * 22, y + 30 - 12))
# tug
tug = Image.new("RGBA", (ART["tug"]["w"], ART["tug"]["h"]), (0, 0, 0, 0)); run(tug, ART["tug"]["ops"], {})
scene.alpha_composite(tug, (W - 36, spine_y - 30))
ori = Image.new("RGBA", (ART["oriel"]["w"], ART["oriel"]["h"]), (0, 0, 0, 0)); run(ori, ART["oriel"]["ops"], {})
scene.alpha_composite(ori, (W - 20, 6))
scene = scene.resize((W * 4, H * 4), Image.NEAREST)
scene.save(OUT)
print(scene.size)
