"""Build the opaque trees of the forest: plain meshes from a fixed seed, no texture, no third-party source.
Usage: blender --background --factory-startup --python build_forest.py -- [out dir]
(Blender only for its numpy; the out dir defaults to art/forest.)

trees.glb holds four meshes, one surface each: fir_near, fir_far, birch_near, birch_far.
A tree is 1 high (the game scales it by the height it wants), Y up, the foot of the trunk in the
origin; the trunk goes 0.05 below it, for slopes. The far trees are the cones and the balls of 0.39.0
in one mesh; the near ones keep their tops and widths. foliage.gdshader reads the vertices:
COLOR rgb the tone (0.5 is the tint of the tree itself), a 0 for bark, which takes no tint,
      else the tone of the far tree at this place;
UV    where the vertex goes when a near tree is drawn in to the outline of the far one:
      x times its distance from the axis of the trunk, y up;
UV2   x the wind, 0 at the root .. 1 at the tips, or -1 in a far tree; y how well the place holds snow:
      in the whole numbers on the far tree in hundredths, in the fraction here, times 0.99.
The trees of cards that a PC draws near the camera are built by build_forest_pc.py out of the same shapes."""
from pathlib import Path
import json
import struct
import sys

import numpy as np

SEED = 452281
TAU = 2.0 * np.pi
UP = np.array([0.0, 1.0, 0.0])
FOOT = -0.05
BELOW = 0.85  # how far out a face that looks down goes when the tree is drawn in: inside the outline

# The old fir: three cones [middle, width], each 0.42 high. The old birch: two balls [centre, size].
CONES = [(0.46, 0.49), (0.65, 0.37), (0.84, 0.25)]
CONE_HEIGHT = 0.42
BALLS = [((-0.09, 0.73, 0.035), (0.41, 0.47, 0.41)), ((0.06, 0.89, 0.035), (0.27, 0.47, 0.27))]
FIR_BARK = np.array([0.33, 0.26, 0.19])
BIRCH_BARK = np.array([0.82, 0.77, 0.64])
BIRCH_MARK = np.array([0.16, 0.14, 0.13])


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def around(angle, radius=1.0, y=0.0):
    return np.array([np.cos(angle) * radius, y, np.sin(angle) * radius])


class Mesh:
    """Triangles as they are drawn: counter-clockwise from outside."""

    def __init__(self, far=False):
        self.far = far
        self.rows = []  # position, normal, tone, alpha, morph, marks: 14 numbers
        self.index = []

    def vertex(self, at, normal, tone, far_tone=None, wind=0.0, snow=0.0, morph=(1.0, 0.0), far_snow=None):
        tone = np.ones(3) * tone
        far_tone = tone.mean() if far_tone is None else far_tone
        snow = np.clip(snow, 0.0, 1.0)
        far_snow = snow if far_snow is None else np.clip(far_snow, 0.0, 1.0)
        marks = (-1.0 if self.far else np.clip(wind, 0.0, 1.0), np.floor(far_snow * 100.0 + 0.5) + 0.99 * snow)
        self.rows.append(np.concatenate([at, unit(np.asarray(normal, float)), np.clip(tone, 0.0, 1.0), [far_tone], morph, marks]))
        return len(self.rows) - 1

    def face(self, a, b, c):
        self.index += [a, b, c]

    def at(self, i):
        return self.rows[i][:3]

    def tube(self, rings, sides, tone, shade=0.12, tip=False, wind=(0.0, 0.0), lit=0.0):
        """A trunk or a limb through `rings` of (centre, radius); `tip` ends it in a point, `lit` turns
        its normals up to the light."""
        axis = unit(rings[-1][0] - rings[0][0])
        side = unit(np.cross(axis, [0.31, 0.17, 0.93]))
        other = np.cross(side, axis)
        rows = []
        for k, (centre, radius) in enumerate(rings):
            along = k / (len(rings) - 1)
            row = []
            for i in range(1 if tip and k == len(rings) - 1 else sides):
                out = side * np.cos(i * TAU / sides) + other * np.sin(i * TAU / sides)
                light = 1.0 + shade * (1.0 if i % 2 else -1.0)
                row.append(self.vertex(centre + out * radius, out + UP * lit, tone * light, 0.0, wind[0] + (wind[1] - wind[0]) * along))
            rows.append(row)
        for low, high in zip(rows, rows[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                if len(high) == 1:
                    self.outward(low[i], low[j], high[0], rings[0][0], axis)
                else:
                    self.outward(low[i], low[j], high[j], rings[0][0], axis)
                    self.outward(low[i], high[j], high[i], rings[0][0], axis)

    def outward(self, a, b, c, origin, axis):
        """The face turned away from the axis through `origin`."""
        middle = (self.at(a) + self.at(b) + self.at(c)) / 3.0 - origin
        out = middle - axis * middle.dot(axis)
        self.turned(a, b, c, out)

    def turned(self, a, b, c, way):
        normal = np.cross(self.at(b) - self.at(a), self.at(c) - self.at(a))
        self.face(a, b, c) if normal.dot(way) >= 0.0 else self.face(a, c, b)


def far_reach(angle, y, balls=BALLS):
    """How far from the axis the old birch reaches at a height, in a direction."""
    best = 0.0
    for centre, size in balls:
        a = np.array(size) * 0.5 * np.array([0.93, 1.0, 0.93])  # the old balls have six sides
        d = around(angle) / a
        o = (np.array([0.0, y, 0.0]) - np.array(centre)) / a
        half = o.dot(d)
        inside = half * half - d.dot(d) * (o.dot(o) - 1.0)
        if inside > 0.0:
            best = max(best, (-half + np.sqrt(inside)) / d.dot(d))
    return best


def cone_reach(y):
    """The same for the old fir, whose cones have seven sides."""
    best = 0.0
    for middle, width in CONES:
        low = middle - CONE_HEIGHT * 0.5
        if low - 1e-6 <= y <= low + CONE_HEIGHT:
            best = max(best, width * 0.5 * 0.95 * (1.0 - 0.93 * (y - low) / CONE_HEIGHT))
    return best


# ---------------------------------------------------------------- fir

def fir_far():
    mesh = Mesh(far=True)
    mesh.tube([(UP * FOOT, 0.0335), (UP * 0.365, 0.0255)], 5, FIR_BARK, 0.0)
    for k, (middle, width) in enumerate(CONES):
        low = middle - CONE_HEIGHT * 0.5
        # The slope of the old cone as its instance scale left it; the tones as its three lighter tints.
        flat, rise = width, 0.465 * CONE_HEIGHT
        ring, rim = [], []
        for i in range(7):
            angle = k * 0.35 + i * TAU / 7
            out = around(angle)
            ring.append(mesh.vertex(around(angle, width * 0.5, low), out * flat + UP * rise, FIR_TONES[k][0], snow=FIR_SNOW[0]))
            rim.append(mesh.vertex(around(angle, width * 0.5, low), -UP, 0.2))
        for i in range(7):
            angle = k * 0.35 + (i + 0.5) * TAU / 7
            top = mesh.vertex(UP * (low + CONE_HEIGHT), around(angle) * flat + UP * rise, FIR_TONES[k][1], snow=FIR_SNOW[1])
            mesh.turned(ring[i], ring[(i + 1) % 7], top, around(angle))
        for i in range(1, 6):
            mesh.turned(rim[0], rim[i], rim[i + 1], -UP)
    return mesh


# Rim and top of each cone: the light ends of the boughs, and what lies in the shade of the next cone.
FIR_TONES = [(0.58, 0.36), (0.63, 0.41), (0.66, 0.62)]
FIR_SNOW = (0.62, 0.78)

# One row per whorl: height of the roots, length, how far the tips hang below, boughs.
WHORLS = [(0.405, 0.250, 0.190, 8), (0.500, 0.226, 0.172, 8), (0.592, 0.198, 0.155, 7), (0.680, 0.168, 0.140, 7),
          (0.763, 0.138, 0.124, 6), (0.840, 0.108, 0.106, 6), (0.910, 0.076, 0.086, 4), (0.970, 0.046, 0.064, 3)]


def drawn_in(at, below=False):
    """UV of a vertex of the fir: onto the surface of the old cones at its own height, and a face
    that looks down under it, out of sight."""
    radius = np.hypot(at[0], at[2])
    if radius < 0.02:
        return (1.0, 0.0)
    y = np.clip(at[1], 0.2501, 1.04)
    return (cone_reach(y) / radius * (BELOW if below else 1.0), y - at[1])


def far_fir(y):
    """The tone of the far fir at a height, and how well it holds snow there."""
    for (middle, _), (rim, top) in list(zip(CONES, FIR_TONES))[::-1]:
        low = middle - CONE_HEIGHT * 0.5
        if y >= low - 0.01:
            break
    up = np.clip((y - low) / CONE_HEIGHT, 0.0, 1.0)
    return rim + (top - rim) * up, FIR_SNOW[0] + (FIR_SNOW[1] - FIR_SNOW[0]) * up


def fir_boughs():
    """(angle, height of the root, reach, how far the tip hangs below, half the room to the next, 0..1 up the tree)
    of every bough: the opaque tree and the trees of cards have the same."""
    rng = np.random.default_rng(SEED)
    for k, (root, length, hang, boughs) in enumerate(WHORLS):
        turn = k * 2.4 + rng.random() * 0.3
        for i in range(boughs):
            angle = turn + (i + rng.uniform(-0.16, 0.16)) * TAU / boughs
            reach = length * rng.uniform(0.86, 1.10)
            drop = hang * rng.uniform(0.88, 1.12)
            yield angle, root + rng.uniform(-0.010, 0.010), reach, drop, length * np.pi / boughs, k / (len(WHORLS) - 1.0)


def fir_near():
    mesh = Mesh()
    mesh.tube([(UP * FOOT, 0.036), (UP * 0.34, 0.024)], 5, FIR_BARK, 0.14)
    for angle, root, reach, drop, room, lift in fir_boughs():
        bough(mesh, angle, root, reach, drop, room * 0.74, lift)
    # The heart of the tree: dark, so that nothing shines through between the boughs. Drawn in, it
    # swells and takes the tone of the far tree: it is what shows between the boughs then.
    ring = [mesh.vertex(around(i * TAU / 5, 0.085, 0.29), around(i * TAU / 5) + UP * 0.4, 0.13, 0.52, snow=0.35, morph=(2.35, 0.0), far_snow=0.66) for i in range(5)]
    top = mesh.vertex(UP * 0.93, UP, 0.2, 0.52, snow=0.45, morph=(1.0, 0.04), far_snow=0.74)
    for i in range(5):
        mesh.turned(ring[i], ring[(i + 1) % 5], top, around((i + 0.5) * TAU / 5))
    for i in range(1, 4):
        mesh.turned(ring[0], ring[i], ring[i + 1], -UP)
    # The leader.
    ring = [mesh.vertex(around(i * TAU / 3, 0.017, 0.94), around(i * TAU / 3) + UP * 0.3, 0.6, wind=0.45, snow=0.6, far_snow=0.74) for i in range(3)]
    top = mesh.vertex(UP * 1.05, UP, 0.8, wind=0.55, snow=0.9, far_snow=0.78)
    for i in range(3):
        mesh.turned(ring[i], ring[(i + 1) % 3], top, around((i + 0.5) * TAU / 3))
    return mesh


def bough(mesh, angle, root, reach, drop, width, lift):
    """A hanging paw: a ridge from the trunk to the tip with two shoulders, dark below."""
    out, side = around(angle), around(angle + TAU / 4)
    high = 1.0 + lift * 0.22

    def add(along, across, y, normal, tone, snow):
        at = out * reach * along + side * width * across + UP * y
        wind = 0.25 + 0.75 * along if along > 0.1 else 0.1
        far_tone, far_snow = far_fir(at[1])
        return mesh.vertex(at, normal, tone * high, far_tone, wind, snow, drawn_in(at, normal[1] < 0.0), far_snow)

    a = add(0.03, 0.0, root, out * 0.5 + UP, 0.22, 0.42)
    ridge = add(0.60, 0.0, root - drop * 0.42, out * 0.62 + UP * 0.8, 0.60, 0.85)
    left = add(0.63, -1.0, root - drop * 0.66, out * 0.75 + UP * 0.45 - side * 0.55, 0.44, 0.65)
    right = add(0.63, 1.0, root - drop * 0.66, out * 0.75 + UP * 0.45 + side * 0.55, 0.44, 0.65)
    tip = add(1.0, 0.0, root - drop, out + UP * 0.55, 0.84, 1.0)
    for tri in [(a, ridge, left), (a, right, ridge), (left, ridge, tip), (ridge, right, tip)]:
        mesh.turned(*tri, UP + out * 0.4)
    below = out * 0.35 - UP
    low = add(0.05, 0.0, root - drop * 0.55, below, 0.10, 0.0)
    under = [add(0.63, -1.0, root - drop * 0.66, below, 0.17, 0.0), add(0.63, 1.0, root - drop * 0.66, below, 0.17, 0.0), add(1.0, 0.0, root - drop, below, 0.28, 0.0)]
    mesh.turned(low, under[0], under[1], -UP)
    mesh.turned(under[0], under[2], under[1], -UP)


# ---------------------------------------------------------------- birch

BALL_TONES = [(0.44, 0.54), (0.48, 0.58)]  # bottom and top of each ball


def birch_tone(y):
    """The tone of the far birch at a height, darker below: the tufts have no faces as low as its balls."""
    return 0.315 + 0.22 * np.clip((y - 0.50) / 0.55, 0.0, 1.0)


def birch_snow(angle, y):
    """How well the far birch holds snow where it reaches furthest in a direction."""
    best, hold = 0.0, 0.0
    for ball in BALLS:
        reach = far_reach(angle, y, [ball])
        if reach > best:
            best, hold = reach, ball_snow((y - ball[0][1]) / ball[1][1])
    return hold


def ball_snow(y):
    return max(0.0, (y + 0.18) * 1.6)


def birch_far():
    mesh = Mesh(far=True)
    mesh.tube([(UP * FOOT, 0.030), (UP * 0.845, 0.0228)], 5, BIRCH_BARK, 0.0, lit=0.9)
    for k, (centre, size) in enumerate(BALLS):
        rows = []
        for j in range(5):
            across, y = np.sin(np.pi * j / 4) * 0.5, np.cos(np.pi * j / 4) * 0.5
            row = []
            for i in range(1 if j in (0, 4) else 6):
                spot = around(k + i * TAU / 6, across, y)
                tone = BALL_TONES[k][0] + (BALL_TONES[k][1] - BALL_TONES[k][0]) * (y + 0.5)
                row.append(mesh.vertex(np.array(centre) + spot * size, spot * size, tone, snow=ball_snow(y)))
            rows.append(row)
        for high, low in zip(rows, rows[1:]):
            for i in range(6):
                j = (i + 1) % 6
                out = around(k + (i + 0.5) * TAU / 6)
                if len(high) == 1:
                    mesh.turned(high[0], low[i], low[j], out + UP)
                elif len(low) == 1:
                    mesh.turned(high[i], high[j], low[0], out - UP)
                else:
                    mesh.turned(high[i], high[j], low[j], out)
                    mesh.turned(high[i], low[j], low[i], out)
    return mesh


# Tufts of leaves: centre, reach, half the height, all about inside the outline of the two old balls.
TUFTS = [((-0.165, 0.610, 0.088), 0.100, 0.085), ((0.015, 0.585, 0.098), 0.094, 0.080), ((-0.080, 0.625, -0.062), 0.103, 0.088),
         ((0.070, 0.690, -0.022), 0.096, 0.088), ((-0.185, 0.750, 0.000), 0.095, 0.090), ((-0.065, 0.755, 0.105), 0.103, 0.092),
         ((-0.100, 0.885, 0.050), 0.095, 0.088), ((0.090, 0.860, 0.070), 0.095, 0.092), ((0.088, 0.965, 0.005), 0.086, 0.085),
         ((0.032, 1.055, 0.040), 0.080, 0.077)]
CROWN = np.array([-0.01, 0.76, 0.035])


def birch_near():
    rng = np.random.default_rng(SEED + 1)
    mesh = Mesh()
    bends = [(0.0, 0.0, FOOT, 0.034), (0.012, -0.008, 0.30, 0.027), (-0.008, 0.012, 0.62, 0.019), (0.030, 0.020, 0.98, 0.006)]
    trunk = [(np.array([x, y, z]), r) for x, z, y, r in bends]
    mesh.tube(trunk, 5, BIRCH_BARK, 0.05, wind=(0.0, 0.3), lit=0.9)
    marks(mesh, rng, trunk)
    for start, end in [(0.40, 0), (0.45, 2), (0.49, 1), (0.56, 4), (0.60, 3), (0.66, 5)]:
        at = np.array([0.002, start, 0.004])
        mesh.tube([(at, 0.011), (np.array(TUFTS[end][0]) * [0.85, 1.0, 0.85], 0.0)], 3, BIRCH_BARK * 0.8, 0.1, tip=True, wind=(0.05, 0.4))
    for centre, reach, tall in TUFTS:
        tuft(mesh, rng, np.array(centre), reach, tall)
    birch_heart(mesh)
    return mesh


def birch_heart(mesh):
    """Hidden in the trunk, where it runs through the axis. Drawn in, it swells into the crown and closes
    the gaps between the tufts, or the sky would shine through a ball of leaves."""
    def add(angle, at, y, tone, snow):
        low, reach = 0.47 + (y - 0.52) * 0.1, 0.007 * (at > 0.0)
        morph = (far_reach(angle, y) * at / 0.007 if reach else 1.0, y - low)
        return mesh.vertex(around(angle, reach, low), around(angle) * at + UP * (0.6 if y > 0.6 else -0.6), tone, birch_tone(y), 0.1, snow, morph, birch_snow(angle, y))

    rings = [[add(turn + i * TAU / 5, 0.92, y, tone, snow) for i in range(5)] for y, turn, tone, snow in ((0.64, 0.3, 0.25, 0.15), (0.92, 0.9, 0.31, 0.5))]
    foot, top = add(0.0, 0.0, 0.52, 0.22, 0.0), add(0.0, 0.0, 1.10, 0.36, 0.7)
    for i in range(5):
        j = (i + 1) % 5
        out = around(0.6 + (i + 0.5) * TAU / 5)
        mesh.turned(rings[0][i], rings[0][j], foot, out - UP)
        mesh.turned(rings[0][i], rings[0][j], rings[1][i], out)
        mesh.turned(rings[0][j], rings[1][j], rings[1][i], out)
        mesh.turned(rings[1][i], rings[1][j], top, out + UP)


def marks(mesh, rng, trunk):
    """The dark marks of the bark: thin wedges flat on the five faces of the trunk."""
    heights = [0.03, 0.08, 0.14, 0.20, 0.26, 0.33, 0.40, 0.48]
    axis = unit(trunk[-1][0] - trunk[0][0])
    side = unit(np.cross(axis, [0.31, 0.17, 0.93]))
    other = np.cross(side, axis)
    for k, y in enumerate(heights):
        part = int(np.searchsorted([0.30, 0.62], y))
        (low, r0), (high, r1) = trunk[part], trunk[part + 1]
        t = (y - low[1]) / (high[1] - low[1])
        centre, radius = low + (high - low) * t, r0 + (r1 - r0) * t
        angle = (k * 2 + 0.5) * TAU / 5
        out = side * np.cos(angle) + other * np.sin(angle)
        along = np.cross(axis, out) * (1.0 if k % 2 else -1.0)
        flat = centre + out * (radius * np.cos(TAU / 10) + 0.0012)
        half, tall = radius * np.sin(TAU / 10), rng.uniform(0.008, 0.015)
        corners = [flat - along * half + axis * tall * 0.6, flat - along * half - axis * tall * 0.6, flat + along * half * rng.uniform(0.2, 0.8)]
        mesh.turned(*[mesh.vertex(c, out + UP * 0.5, BIRCH_MARK, 0.0) for c in corners], out)


def leaf_vertex(mesh, p, middle, normal, tone, snow, below=False):
    """A vertex of the tuft round `middle`. Drawn in, the tufts grow in height to close their gaps."""
    angle, radius = np.arctan2(p[2], p[0]), max(np.hypot(p[0], p[2]), 0.01)
    y = np.clip(middle[1] + (p[1] - middle[1]) * 1.5, 0.505, 1.115)
    morph = (far_reach(angle, y) / radius * (BELOW if below else 1.0), y - p[1])
    wind = 0.4 + 0.6 * min(1.0, np.linalg.norm(p - CROWN) / 0.3)
    return mesh.vertex(p, normal, tone, birch_tone(p[1]), wind, snow, morph, birch_snow(angle, y))


def tuft(mesh, rng, centre, reach, tall):
    """A hanging bunch of leaves: a cap with a fringe of six pointed blades, dark below. It hangs away from
    the trunk like a twig with leaves: the top nearer to the trunk, the outer blades longer and lower."""
    turn, blades = rng.random() * TAU, 6
    away = (centre - CROWN) * [1.0, 0.0, 1.0]
    hang = min(1.0, np.linalg.norm(away) / 0.10)
    away = unit(away)

    def spot(angle, radius, y, droop):
        out = around(angle)
        side = out.dot(away) * hang  # 1 on the side away from the trunk, -1 towards it
        return centre + out * reach * radius * (1.0 + 0.18 * side) + UP * tall * (y - droop * side)

    ring = [spot(turn + (i + rng.uniform(-0.15, 0.15)) * TAU / blades, rng.uniform(0.70, 0.94), rng.uniform(0.00, 0.38), 0.32) for i in range(blades)]
    top = centre - away * reach * 0.38 * hang + UP * tall * rng.uniform(0.80, 1.0)
    low = centre + UP * tall * -0.35
    for i in range(blades):
        a, b = ring[i], ring[(i + 1) % blades]
        angle = turn + (i + 0.5 + rng.uniform(-0.18, 0.18)) * TAU / blades
        tip = spot(angle, rng.uniform(0.86, 1.10), -rng.uniform(0.70, 1.55), 0.35)
        out = around(angle)
        warm = rng.uniform(-1.0, 1.0)  # some blades more orange, some still green
        leafy = np.array([1.0 + 0.04 * warm, 1.0 - 0.04 * warm, 1.0 - 0.10 * warm]) * rng.uniform(0.88, 1.12)

        def lit(p, tone, snow):
            normal = unit(p - centre + UP * tall * 0.5) * 0.6 + unit((p - CROWN) * [1.0, 0.8, 1.0]) * 0.4 + UP * 0.35
            return leaf_vertex(mesh, p, centre, normal, leafy * tone, snow)

        ids = [lit(top, 0.52, 0.85), lit(a, 0.46, 0.42), lit(b, 0.46, 0.42), lit(tip, 0.55, 0.20)]
        mesh.turned(ids[0], ids[1], ids[2], out + UP)
        mesh.turned(ids[1], ids[3], ids[2], out)
        ids = [leaf_vertex(mesh, p, centre, out * 0.3 - UP, leafy * tone, 0.0, True) for p, tone in ((low, 0.28), (a, 0.36), (b, 0.36), (tip, 0.47))]
        mesh.turned(ids[0], ids[1], ids[2], -UP)
        mesh.turned(ids[1], ids[3], ids[2], -out)


# ---------------------------------------------------------------- file

def glb(path, meshes):
    """A binary glTF with nothing in it that changes from run to run."""
    blob = bytearray()
    views, accessors, nodes, shapes = [], [], [], []

    def accessor(data, component, kind, target, normalized=False, bounds=False):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if normalized:
            entry["normalized"] = True
        if bounds:
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        blob.extend(data.tobytes())
        accessors.append(entry)
        return len(accessors) - 1

    for name, mesh in meshes.items():
        rows = np.array(mesh.rows)
        colour = np.floor(rows[:, 6:10] * 255.0 + 0.5).astype(np.uint8)
        attributes = {
            "POSITION": accessor(rows[:, 0:3].astype("<f4"), 5126, "VEC3", 34962, bounds=True),
            "NORMAL": accessor(rows[:, 3:6].astype("<f4"), 5126, "VEC3", 34962),
            "COLOR_0": accessor(colour, 5121, "VEC4", 34962, normalized=True),
            "TEXCOORD_0": accessor(rows[:, 10:12].astype("<f4"), 5126, "VEC2", 34962),
            "TEXCOORD_1": accessor(rows[:, 12:14].astype("<f4"), 5126, "VEC2", 34962)}
        if rows.shape[1] > 14:  # the engine makes CUSTOM0 of these two
            attributes["TEXCOORD_2"] = accessor(rows[:, 14:16].astype("<f4"), 5126, "VEC2", 34962)
            attributes["TEXCOORD_3"] = accessor(rows[:, 16:18].astype("<f4"), 5126, "VEC2", 34962)
        index = accessor(np.array(mesh.index, "<u2"), 5123, "SCALAR", 34963)
        shapes.append({"name": name, "primitives": [{"attributes": attributes, "indices": index}]})
        nodes.append({"name": name, "mesh": len(shapes) - 1})
        print("%s: %d triangles, %d vertices, %s .. %s" % (name, len(mesh.index) // 3, len(rows), rows[:, :3].min(0).round(3), rows[:, :3].max(0).round(3)))
    while len(blob) % 4:
        blob.append(0)
    head = {"asset": {"version": "2.0", "generator": "build_forest.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
            "nodes": nodes, "meshes": shapes, "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print("wrote", path.name, path.stat().st_size, "bytes")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "forest"
    out.mkdir(parents=True, exist_ok=True)
    glb(out / "trees.glb", {"fir_near": fir_near(), "fir_far": fir_far(), "birch_near": birch_near(), "birch_far": birch_far()})


if __name__ == "__main__":
    main()
