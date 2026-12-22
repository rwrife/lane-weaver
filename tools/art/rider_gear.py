"""Helmet, boots, gloves and collar as distance fields, plus the painted surfaces."""
import math

import numpy as np

from rider_form import (ANKLE, ELBOW, HEAD, HIP, KNEE, NECK, SHOULDER, SPINE, V, WRIST,
                        arm_sdf, bump, cone, fold, smin, torso_sdf)


def ellipsoid(p, c, r):
    q = p - c
    k = np.linalg.norm(q / r, axis=-1)
    return k * (k - 1) / np.maximum(np.linalg.norm(q / (r * r), axis=-1), 1e-6)


def helmet_space(p):
    q = p - HEAD - V(0, .012, -.004)
    c, s = math.cos(math.radians(9)), math.sin(math.radians(9))
    return np.stack([q[..., 0], q[..., 1] * c - q[..., 2] * s, q[..., 1] * s + q[..., 2] * c], -1)


def helmet_sdf(p):
    q = fold(helmet_space(p))
    d = ellipsoid(q, V(0, .012, .012), V(.124, .137, .152))
    d = smin(d, ellipsoid(q, V(0, -.062, -.066), V(.088, .068, .092)), .05)
    d = smin(d, ellipsoid(q, V(0, -.055, .050), V(.108, .080, .098)), .05)
    # A swept aero lip parts from the crown and ends above the nape.
    lip = np.maximum(ellipsoid(q, V(0, .030, .060), V(.098, .108, .128)),
                     q[..., 2] - .172 + .55 * q[..., 0])
    d = smin(d, np.maximum(lip, .018 - q[..., 1]), .010)
    floor = q[..., 1] + .118 + .10 * np.clip(q[..., 2], -.1, .1)
    return -smin(-d, floor, .014)


def boot_ground(q):
    return q[..., 1] - (.386 + .11 * (q[..., 2] - .1))


def boot_sdf(p):
    q = fold(p)
    top = ANKLE * .84 + KNEE * .16
    d = cone(q, top, ANKLE, .062, .050)
    d = smin(d, cone(q, ANKLE, V(.182, .436, .285), .049, .043), .03)
    d = smin(d, cone(q, V(.183, .442, .245), V(.188, .412, .085), .044, .035), .035)
    d = smin(d, cone(q, V(.176, .408, .13), V(.198, .406, .09), .036, .034), .02)
    ground = boot_ground(q)
    upper = -smin(-d, ground - .006, .008)
    tread = np.maximum(np.maximum(d - .004, ground - .012), -(ground + .009))
    heel = np.maximum(np.maximum(d - .003, ground + .002), -np.minimum(ground + .022, q[..., 2] - .225))
    shaft = (q - top) @ ((KNEE - ANKLE) / np.linalg.norm(KNEE - ANKLE))
    upper = np.minimum(np.maximum(upper, shaft - .008), np.maximum(d - .004, np.abs(shaft + .004) - .010))
    return np.minimum(np.minimum(upper, tread), heel)


GRIP_A, GRIP_B = V(.205, .884, -.462), V(.338, .914, -.402)
ALONG = (GRIP_B - GRIP_A) / np.linalg.norm(GRIP_B - GRIP_A)
UP = V(0, 1, 0) - ALONG * ALONG[1]
UP /= np.linalg.norm(UP)
AHEAD = np.cross(UP, ALONG)
AHEAD *= -np.sign(AHEAD[2])


def glove_sdf(p):
    q = fold(p)
    mid = GRIP_A * .47 + GRIP_B * .53

    def knuckle(k):
        return mid + ALONG * k + UP * .034 + AHEAD * .022
    back = np.minimum(cone(q, WRIST + V(-.010, .002, 0), knuckle(-.022), .025, .018),
                      cone(q, WRIST + V(.012, .002, 0), knuckle(.026), .024, .017))
    d = smin(back, cone(q, knuckle(-.028), knuckle(.032), .0175, .016), .018)
    for k, reach in ((-.033, .98), (-.011, 1.05), (.011, 1.02), (.032, .9)):
        a = knuckle(k)
        b = mid + ALONG * k + AHEAD * .047 * reach + UP * .004
        c = mid + ALONG * k + AHEAD * .026 - UP * .030 * reach
        finger = np.minimum(cone(q, a, b, .0125, .0118), cone(q, b, c, .0118, .0102))
        d = smin(d, finger, .0035)
    d = smin(d, cone(q, WRIST + V(-.018, -.012, -.012), mid - ALONG * .038 - UP * .024, .016, .011), .012)
    for k in (-.020, .004, .027):
        d = smin(d, ellipsoid(q, knuckle(k) + UP * .010 - AHEAD * .002, V(.013, .010, .016)), .005)
    arm = (ELBOW - WRIST) / np.linalg.norm(ELBOW - WRIST)
    cuff = np.maximum(cone(q, WRIST - arm * .01, WRIST + arm * .10, .037, .057), (q - WRIST) @ arm - .070)
    return smin(d, cuff, .014)


def collar_sdf(p):
    axis = V(0, .74, -.67)
    base = NECK + V(0, -.010, .012)
    t = (p - base) @ axis
    r = np.linalg.norm((p - base - t[..., None] * axis) * V(1, 1.06, 1.06), axis=-1)
    wall = np.abs(r - (.083 - .10 * t)) - .0055
    return -smin(-wall, .034 - np.abs(t - .035), .008)


# Paint: every surface is a function of the undraped position, so stitching,
# panels and lettering stay attached to the cloth as it folds.

def noise(p, scale, seed=0):
    p = p / scale + 100.
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    total = np.zeros(p.shape[:-1])
    for c in np.ndindex(2, 2, 2):
        h = ((i[..., 0] + c[0]) * 374761393 + (i[..., 1] + c[1]) * 668265263
             + (i[..., 2] + c[2]) * 1440662683 + seed * 1274126177) & 0xffffffff
        h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
        value = ((h ^ (h >> 16)) & 0xffff) / 65535.
        for k in range(3):
            value = value * (f[..., k] if c[k] else 1 - f[..., k])
        total += value
    return total


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def linear(rgb):
    return V(*[((int(rgb[i:i + 2], 16) / 255 + .055) / 1.055) ** 2.4 for i in (0, 2, 4)])


def flat(rgb, p):
    return np.broadcast_to(linear(rgb), p.shape).copy()


GLYPHS = {
    "W": (1.25, [[(0, 1), (.28, 0), (.625, .72), (.97, 0), (1.25, 1)]]),
    "E": (.74, [[(.74, 1), (0, 1), (0, 0), (.74, 0)], [(0, .5), (.62, .5)]]),
    "A": (.95, [[(0, 0), (.475, 1), (.95, 0)], [(.17, .32), (.78, .32)]]),
    "V": (.95, [[(0, 1), (.475, 0), (.95, 1)]]),
    "R": (.80, [[(0, 0), (0, 1), (.62, 1), (.80, .86), (.80, .62), (.62, .47), (0, .47)],
                [(.42, .47), (.82, 0)]]),
}


def lettering(x, y, text, height, gap):
    x, y = x / height, y / height
    x = x - .16 * y
    cursor = -(sum(GLYPHS[c][0] for c in text) + gap * (len(text) - 1)) / 2
    d = np.full(x.shape, 9.)
    for c in text:
        width, strokes = GLYPHS[c]
        for stroke in strokes:
            for (ax, ay), (bx, by) in zip(stroke[:-1], stroke[1:]):
                ax, bx = ax + cursor, bx + cursor
                t = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
                d = np.minimum(d, np.hypot(x - ax - t * (bx - ax), y - ay - t * (by - ay)))
        cursor += width + gap
    return d * height


def seam(d, along):
    """A pressed groove with rolled edges, and a row of thread either side."""
    height = -.0011 * np.exp(-(d / .0014) ** 2) + .0006 * np.exp(-((np.abs(d) - .004) / .003) ** 2)
    dash = step(.25, .4, np.abs(np.mod(along / .0056, 1) - .5) * 2)
    return height, np.exp(-((np.abs(d) - .0048) / .0011) ** 2) * dash


class Sewing:
    def __init__(self, shape):
        self.height, self.thread = np.zeros(shape), np.zeros(shape)

    def join(self, d, along, mask=1.):
        height, thread = seam(d, along)
        self.height += height * mask
        self.thread = np.maximum(self.thread, thread * mask)


UNIT_SPINE = SPINE / np.linalg.norm(SPINE)
WAIST = V(0, .985, .30)
SPINE_LINE = np.array([(0, .94, .33), (0, .968, .295), (0, 1.055, .195), (0, 1.165, .065),
                       (0, 1.235, -.03), (0, 1.335, -.14), (0, 1.40, -.20)])


def torso_space(p):
    """Distance up the spine from the waist, and outwards through the back."""
    v = (p - WAIST) @ UNIT_SPINE
    at = (SPINE_LINE - WAIST) @ UNIT_SPINE
    centre = np.stack([np.interp(v, at, SPINE_LINE[:, i]) for i in range(3)], -1)
    return v, (p - centre) @ np.cross(V(1, 0, 0), UNIT_SPINE)


def worn(color, wear, light, dark=0.):
    return color * (1 + light * np.clip(wear, 0, 1) - dark * np.clip(-wear, 0, 1))[..., None]


def paint_jacket(p, wear):
    q = fold(p)
    x = q[..., 0]
    v, out = torso_space(p)
    arm = step(-.012, .012, torso_sdf(p) - arm_sdf(p))
    torso, back = 1 - arm, step(-.02, .02, out)
    axis = (ELBOW - SHOULDER) / np.linalg.norm(ELBOW - SHOULDER)
    t = (q - SHOULDER) @ axis
    ft = (q - ELBOW) @ ((WRIST - ELBOW) / np.linalg.norm(WRIST - ELBOW))
    outer = (q - SHOULDER - t[..., None] * axis) @ V(.62, .72, .30)
    h = .00016 * noise(p, .0032) + .0005 * noise(p, .012, 3)
    rough = .37 + .12 * noise(p, .035, 1) - .06 * wear
    color = mix(linear("1e1f22"), linear("292a2e"), noise(p, .05, 2))
    sew = Sewing(x.shape)
    yoke = v - (.335 + .55 * x ** 1.6)
    side = x - (.108 + .55 * np.clip(v - .16, 0, 1) ** 2)
    sew.join(yoke, x, torso * back)
    sew.join(side, v, torso * back * step(.004, -.004, yoke) * step(.036, .044, v))
    sew.join(v - .040, x, torso)
    # Ribbed stretch leather opens with the lower back.
    rib = torso * back * step(.004, .010, side) * step(.05, .065, v) * step(-.012, -.03, yoke)
    h += rib * .0016 * np.abs(np.sin(v * math.pi / .0115))
    color = mix(color, linear("101113"), rib * .7)
    sew.join(t - .030, outer, arm)
    elbow = arm * step(-.075, -.065, ft) * step(.045, .035, ft)
    h += elbow * step(.03, -.01, outer) * .0014 * np.abs(np.sin(ft * math.pi / .012))
    sew.join(ft + .075, outer, arm)
    sew.join(ft - .050, outer, arm)
    pad = arm * step(.002, .010, outer - .012) * step(-.035, -.02, t) * step(.115, .10, t)
    color = mix(color, linear("34363b"), pad * .75)
    h += pad * .0012

    def band(a, b):
        return arm * step(a - .0012, a + .0012, t) * step(b + .0012, b - .0012, t)
    white, amber = band(.128, .152), band(.158, .166)
    word = lettering(p[..., 0], v - .078, "WEAVER", .043, .24)
    white = np.maximum(white, step(.0056, .0043, word) * back * torso)
    piping = step(.0042, .0030, np.abs(yoke + .016))
    amber = np.maximum(amber, piping * back * torso * step(.012, .018, x))
    print_wear = .82 + .22 * noise(p, .009, 5) - .22 * step(.62, .8, noise(p, .004, 6)) * noise(p, .03, 7)
    color = mix(color, linear("cfcdc4") * print_wear[..., None], white * .96)
    color = mix(color, linear("d9822b") * print_wear[..., None], amber * .96)
    h += .0004 * np.maximum(white, amber)
    rough += .06 * white + .2 * torso * step(.040, .036, v)
    color = mix(color, linear("5b5c60"), sew.thread * .55)
    return worn(color, wear, .9, .35), rough, h + sew.height


def paint_jeans(p, wear):
    q = fold(p)
    x = q[..., 0]
    v, out = torso_space(p)
    axis = (KNEE - HIP) / np.linalg.norm(KNEE - HIP)
    shin = (ANKLE - KNEE) / np.linalg.norm(ANKLE - KNEE)
    t, st = (q - HIP) @ axis, (q - KNEE) @ shin
    below = (q - KNEE) @ (axis + shin) > 0
    centre = np.where(below[..., None], KNEE + st[..., None] * shin, HIP + t[..., None] * axis)
    outward, over = (q - centre) @ V(.97, .24, 0), (q - centre) @ V(-.24, .97, 0)
    twill = np.sin((p @ V(.8, 1.1, .7)) * math.tau / .0034)
    h = .00010 * twill + .0003 * noise(p, .006, 11)
    color = mix(linear("20262f"), linear("303944"), noise(p, .045, 12))
    faded = (.75 * bump(q, HIP * .45 + KNEE * .55 + V(.01, .06, 0), .13)
             + .7 * bump(q, KNEE + V(.01, .03, -.03), .08) + .55 * bump(q, V(.080, .985, .400), .085))
    faded = np.clip(faded * (.65 + .6 * noise(p, .02, 13)), 0, 1)
    color = mix(color, linear("7f8b98"), faded * .55)
    seat = step(.02, .05, out) * step(.03, 0., t)
    leg = 1 - step(.05, -.02, t) * step(.05, .02, x)
    sew = Sewing(x.shape)
    sew.join(over, np.where(below, st, t), leg * step(.03, .045, outward))
    sew.join(p[..., 0], v, seat)
    sew.join(v + .038 + .12 * x, x, seat)
    px, pv = np.abs(x - .092), v + .118
    edge = np.maximum(px - .048, np.maximum(pv - .055, -(pv + .055) + .5 * px))
    h += seat * step(.003, -.001, edge) * .0016
    sew.join(edge + .003, v + x, seat)
    color = worn(color, wear, 1.1, .4)
    return mix(color, linear("b98146"), sew.thread * .75), .86 - .05 * faded, h + sew.height


def paint_helmet(p, wear):
    s = helmet_space(p)
    x, y, z = np.abs(s[..., 0]), s[..., 1], s[..., 2]
    color = flat("182334", p)
    line = x - (.030 + .10 * np.clip(z + .06, 0, 1))
    top = step(-.062, -.058, y)
    white = top * step(.0125, .0115, np.abs(line))
    amber = top * step(.0030, .0022, np.abs(line - .0195))
    color = mix(mix(color, linear("d6d4cc"), white), linear("dc7f25"), amber)
    rear = step(.04, .07, z)
    lip = np.abs(y - .018) * rear + (1 - rear)
    h = -.0022 * np.exp(-(lip / .0022) ** 2)
    vent = np.maximum(x - .013, np.abs(y + .004) - .0035) + step(.08, .06, z)
    hole = step(.0012, -.0012, vent)
    trim = step(-.088, -.092, y + .06 * z)
    visor = step(.004, -.004, np.maximum(np.abs(y + .004 + .10 * (z + .1)) - .046, z + .018 + .5 * np.abs(y + .004)))
    pivot = np.hypot(y + .004, z + .012) - .019
    temple = step(.09, .10, x)
    disc = step(.0012, -.0012, pivot) * temple
    h += (-.0016 * np.exp(-((y + .090 + .06 * z) / .0018) ** 2) + .003 * hole - .0014 * visor
          - .001 * np.exp(-(pivot / .0016) ** 2) * temple)
    matte = np.maximum(hole, trim)
    color = mix(mix(color, linear("0c0d0f"), np.maximum(matte, disc)), linear("0d131b"), visor)
    rough = np.where(visor > .5, .06, .17 + .45 * matte + .15 * disc)
    return color, rough + .05 * noise(p, .02, 21), h


def paint_boot(p, wear):
    q = fold(p)
    sole = step(.014, .011, boot_ground(q))
    sew = Sewing(p.shape[:-1])
    sew.join(q[..., 2] - .128, q[..., 0], 1 - sole)
    sew.join(q[..., 2] - .262 - .3 * (q[..., 1] - .45), q[..., 1], 1 - sole)
    strap = (1 - sole) * step(.004, -.004, np.abs(q[..., 1] - .475 - .3 * (q[..., 2] - .26)) - .012)
    color = mix(mix(flat("1b1a1a", p), linear("0f0f10"), sole), linear("3c3d40"), strap)
    color = mix(color, linear("66615a"), sew.thread * .5)
    h = .0002 * noise(p, .003, 31) + sole * .0012 * np.sin(q[..., 2] * math.tau / .011)
    return worn(color, wear, .9), .5 + .32 * sole + .1 * noise(p, .02, 32), h + sew.height


def paint_glove(p, wear):
    q = fold(p)
    t = (q - WRIST) @ ((ELBOW - WRIST) / np.linalg.norm(ELBOW - WRIST))
    band, strap = (step(.002, -.002, np.abs(t - a) - b) for a, b in ((.058, .007), (.018, .009)))
    sew = Sewing(p.shape[:-1])
    sew.join(t - .040, q[..., 0])
    color = mix(mix(flat("191a1c", p), linear("cfcdc4"), band), linear("303236"), strap)
    color = mix(color, linear("66676b"), sew.thread * .5)
    return worn(color, wear, .9), .5 + .1 * noise(p, .02, 42), .0002 * noise(p, .003, 41) + .0012 * strap + sew.height


def paint_collar(p, wear):
    sew = Sewing(p.shape[:-1])
    sew.join((p - NECK) @ V(0, .74, -.67) - .044, p[..., 0])
    color = mix(flat("141518", p), linear("55565a"), sew.thread * .5)
    return color, np.full(p.shape[:-1], .5), sew.height + .0002 * noise(p, .003, 51)
