"""Builds art/steam_engine.glb: a simple model of a freight engine of the series Л with its tender, number Л-5248.
Usage: blender --background --factory-startup --python build_steam_engine.py -- --out art/steam_engine.glb
(Blender for its numpy only; the same bytes in every run.)

Places are in metres as x, y, z: x forward from the leading axle, y to the left, z up from the top of the rails. In the
file x stays forward, +Y is up and the left side looks to -Z, so the origin is on the track under the leading axle.
The wheelbase (9.75, with the tender 20.69), the wheels (1.5, 0.9 and 1.05) and the whole length are those of the
series; the rest was measured on photographs of the engine, after their cameras had been found from the wheels. What a
layman does not miss is left out: pipes, rivets, valves, the inside of the cab.

Nodes: `near`, `far` (the same outline in a seventh of the triangles; seen from afar, and the shadow of both, so its boiler,
wheels, casing and the like lie a few centimetres inside of the near ones: what sticks out shades the near mesh) and `glow`,
the headlamp, the two small lamps and the side windows of the cab a little before the glass of the other two: it is shown
at night only. The colours are in the vertices, so each node is one surface. `engine` is the sort of material of the
dull parts in the cabin of the van, `glow` of its lamps: no new shader.

The game reads from here: the top of the chimney CHIMNEY, the axles AXLES, the two couplers COUPLERS
(steam_engine.gd has copies, tests/steam_engine.gd compares them with the model).
"""
from pathlib import Path
import argparse
import json
import struct
import sys

import numpy as np

LEAD, DRIVERS, TENDER = 0.0, (-2.87, -4.49, -6.15, -7.79, -9.75), (-13.79, -15.84, -18.64, -20.69)
AXLES = (LEAD,) + DRIVERS + TENDER
COUPLERS = (1.50, -22.20)
CHIMNEY = (-1.18, 0.0, 5.13)
TYRE = (0.725, 0.855)  # inner and outer face: the rails lie between, 1.52 m apart

# Colours as they are on the screen.
INK = {
    "boiler": "#212529", "smokebox": "#1b1e20", "trim": "#292d31", "frame": "#16181a", "cab": "#1f2326", "tender": "#212528",
    "roof": "#2a2f33", "hole": "#0d0e0f", "red": "#9f221a", "wheel": "#94231c", "deep": "#771d18", "tyre": "#c6c3b8",
    "rod": "#6f716d", "steel": "#4a4f51", "coal": "#111213", "coal2": "#1b1d1f", "glass": "#56676f", "lens": "#c3c7be",
    "white": "#dddad0", "gold": "#b88c34", "line": "#a8251c",
}


def rgb(name):
    return tuple(int(INK[name][i:i + 2], 16) for i in (1, 3, 5))


class Mesh:
    def __init__(self):
        self.points, self.normals, self.inks, self.index = [], [], [], []

    def face(self, points, ink, way=None, normals=None):
        """A flat face, seen from the side `way` looks to; without it the points go round it against the clock."""
        points = np.array(points, float)
        across = np.zeros(3)
        for i in range(1, len(points) - 1):
            across += np.cross(points[i] - points[0], points[i + 1] - points[0])
        if way is not None and across.dot(way) < 0.0:
            points, across = points[::-1], -across
            normals = None if normals is None else normals[::-1]
        first = len(self.points)
        self.points += list(points)
        self.normals += [across / np.linalg.norm(across)] * len(points) if normals is None else list(normals)
        self.inks += [rgb(ink)] * len(points)
        for i in range(1, len(points) - 1):
            self.index += [first, first + i, first + i + 1]

    def box(self, low, high, ink, skip="", **inks):
        """`skip` leaves faces out: f(ront) r(ear) l(eft) s(tarboard) t(op) b(ottom); `t="roof"` gives one its own ink."""
        for letter, axis, side in (("f", 0, 1), ("r", 0, 0), ("l", 1, 1), ("s", 1, 0), ("t", 2, 1), ("b", 2, 0)):
            if letter in skip:
                continue
            a, b = [i for i in range(3) if i != axis]
            corners = []
            for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = [0.0] * 3
                p[axis], p[a], p[b] = (low, high)[side][axis], (low, high)[u][a], (low, high)[v][b]
                corners.append(p)
            self.face(corners, inks.get(letter, ink), np.eye(3)[axis] * (1 if side else -1))

    def bar(self, a, b, wide, high, ink, ends=True, skip=""):
        """A bar from a to b: `wide` across y, `high` across its length. skip: l s t b as for a box."""
        a, b = np.array(a, float), np.array(b, float)
        along = (b - a) / np.linalg.norm(b - a)
        y = np.array([0.0, 1.0, 0.0])
        if abs(along[1]) > 0.9:
            y = np.array([1.0, 0.0, 0.0])
        up = np.cross(along, y)
        up = up / np.linalg.norm(up) * (1.0 if up[2] > 0 or abs(up[2]) < 1e-9 else -1.0)
        y = np.cross(up, along)
        y = y if y[1] > 0 or abs(y[1]) < 1e-9 else -y
        ring = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        spot = lambda at, k: at + y * ring[k % 4][0] * wide / 2 + up * ring[k % 4][1] * high / 2
        for k, letter, way in ((0, "b", -up), (1, "l", y), (2, "t", up), (3, "s", -y)):
            if letter not in skip:
                self.face([spot(a, k), spot(a, k + 1), spot(b, k + 1), spot(b, k)], ink, way)
        if ends:
            self.face([spot(a, k) for k in range(4)], ink, -along)
            self.face([spot(b, k) for k in range(4)], ink, along)

    def turned(self, at, along, rings, sides, inks, turn=0.0, smooth=True, first=True, last=True, arc=None):
        """A body of rotation from `at` in the direction `along`: rings of (way, radius), an ink for each band, one more
        for each end that is closed. `arc` = (from, to) in degrees is a part of the round: 0 is to the left, 90 up."""
        along = np.array(along, float)
        u = np.array([0.0, 1.0, 0.0]) if abs(along[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        v = np.cross(along, u) if abs(along[2]) > 0.9 else np.array([0.0, 0.0, 1.0])
        angles = [turn + 360.0 * k / sides for k in range(sides + 1)] if arc is None else list(np.linspace(arc[0], arc[1], sides + 1))
        out = [u * np.cos(np.radians(w)) + v * np.sin(np.radians(w)) for w in angles]
        at = np.array(at, float)
        inks = [inks] * (len(rings) + 1) if isinstance(inks, str) else inks
        spot = lambda ring, k: at + along * ring[0] + out[k] * ring[1]
        for band, (a, b) in enumerate(zip(rings, rings[1:])):
            slope = np.array([b[1] - a[1], b[0] - a[0]])
            for k in range(sides):
                corners = [spot(a, k), spot(a, k + 1), spot(b, k + 1), spot(b, k)]
                corners = corners[1:] if a[1] == 0.0 else corners[:3] if b[1] == 0.0 else corners
                middle = (out[k] + out[k + 1]) * slope[1] - along * slope[0] * 2.0
                normals = None
                if smooth and abs(slope[1]) > abs(slope[0]):
                    normals = [(out[i] * slope[1] - along * slope[0]) / np.linalg.norm(slope) for i in (k, k + 1, k + 1, k)]
                    normals = np.array(normals if slope[1] > 0 else [-n for n in normals])
                self.face(corners, inks[band], middle if slope[1] >= 0 else -middle, normals)
        if first and rings[0][1]:
            self.face([spot(rings[0], k) for k in range(sides)], inks[-2] if len(inks) > len(rings) else inks[0], -along)
        if last and rings[-1][1]:
            self.face([spot(rings[-1], k) for k in range(sides)], inks[-1], along)

    def prism(self, section, x0, x1, ink, ends=(True, True), smooth=False, inks=None, skip=()):
        """A section of (y, z), against the clock seen from the front, drawn out from x0 to x1 (x1 is in front)."""
        count = len(section)
        middle = np.mean(section, 0)
        sides = []
        for k in range(count):
            a, b = section[k], section[(k + 1) % count]
            n = np.array([b[1] - a[1], a[0] - b[0]], float)
            sides.append(n / np.linalg.norm(n))
        for k in range(count):
            if k in skip:
                continue
            a, b = section[k], section[(k + 1) % count]
            n = sides[k]
            na = n + sides[k - 1] if smooth and n.dot(sides[k - 1]) > 0.6 else n
            nb = n + sides[(k + 1) % count] if smooth and n.dot(sides[(k + 1) % count]) > 0.6 else n
            normals = np.array([[0.0, *m / np.linalg.norm(m)] for m in (na, nb, nb, na)])
            self.face([(x0, *a), (x0, *b), (x1, *b), (x1, *a)], inks[k] if inks else ink, (0.0, *n), normals)
        for x, way, drawn in ((x0, -1.0, ends[0]), (x1, 1.0, ends[1])):
            if drawn:
                self.face([(x, *p) for p in section], ink, (way, 0.0, 0.0))

    def plate(self, place, us, vs, inks, way):
        """A flat plate cut into fields, so that a line or a window lies in it and not on it: no two faces share a place."""
        for j in range(len(vs) - 1):
            for i in range(len(us) - 1):
                ink = inks(i, j)
                if ink:
                    self.face([place(us[i], vs[j]), place(us[i + 1], vs[j]), place(us[i + 1], vs[j + 1]), place(us[i], vs[j + 1])], ink, way)

    def welded(self):
        points, normals = np.array(self.points), np.array(self.normals)
        turn = lambda v: np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
        rows = np.concatenate([np.round(turn(points), 4), np.round(turn(normals), 4), np.array(self.inks, float)], 1) + 0.0
        rows, back = np.unique(rows, axis=0, return_inverse=True)
        return rows, back.ravel()[np.array(self.index)]


def framed(mesh, place, size, margin, ink, way, line=0.035, cut=None):
    """A plate of `size` ((u0, u1), (v0, v1)) with a red line `margin` inside of its edge."""
    (u0, u1), (v0, v1) = size
    us = [u0, u0 + margin, u0 + margin + line, u1 - margin - line, u1 - margin, u1]
    vs = [v0, v0 + margin, v0 + margin + line, v1 - margin - line, v1 - margin, v1]
    ring = lambda i, j: min(i, j, 4 - i, 4 - j)
    # Fields of one ink in a row are one face: 22 triangles and not 50.
    for j in range(5):
        row = [("line" if ring(i, j) == 1 else ink) for i in range(5)]
        i = 0
        while i < 5:
            k = i
            while k < 5 and row[k] == row[i]:
                k += 1
            mesh.plate(place, [us[i], us[k]], [vs[j], vs[j + 1]], lambda *_: row[i], way)
            i = k


# ---------------------------------------------------------------- numbers, as strokes one wide and one high

def arc(x, y, r, start, stop, steps, tall=1.0):
    return [(x + r * np.cos(np.radians(w)), y + r * tall * np.sin(np.radians(w))) for w in np.linspace(start, stop, steps + 1)]


GLYPHS = {  # strokes, width
    "Л": ([[(0.0, 0.07), (0.10, 0.07), (0.20, 0.40), (0.24, 0.93), (0.60, 0.93)], [(0.58, 0.0), (0.58, 1.0)]], 0.68),
    "-": ([[(0.0, 0.42), (0.30, 0.42)]], 0.30),
    "5": ([[(0.56, 0.92), (0.12, 0.92), (0.09, 0.56)] + arc(0.27, 0.34, 0.27, 110, -155, 6)], 0.60),
    "2": ([arc(0.28, 0.70, 0.24, 170, -35, 5) + [(0.06, 0.08), (0.58, 0.08)]], 0.60),
    "4": ([[(0.43, 0.0), (0.43, 0.96), (0.04, 0.28), (0.62, 0.28)]], 0.64),
    "8": ([arc(0.29, 0.73, 0.20, 90, 450, 7), arc(0.29, 0.28, 0.23, 90, 450, 7)], 0.60),
}


def text(mesh, words, place, high, way, ink="white", thick=0.15, gap=0.13):
    """Flat numbers round the middle of `place(u, v)`, u to the right of the reader."""
    wide = sum(GLYPHS[c][1] + gap for c in words) - gap
    left = -wide / 2
    for c in words:
        for line in GLYPHS[c][0]:
            line = np.array(line, float)
            closed = np.allclose(line[0], line[-1])
            steps = np.diff(line, axis=0)
            steps /= np.linalg.norm(steps, axis=1, keepdims=True)
            edge = []
            for k in range(len(line)):
                before = steps[k - 1] if k or closed else steps[0]
                after = steps[k % len(steps)] if k < len(steps) or closed else steps[-1]
                if closed and k in (0, len(line) - 1):
                    before, after = steps[-1], steps[0]
                n = np.array([-(before + after)[1], (before + after)[0]])
                n /= np.linalg.norm(n)
                edge.append(n * thick / 2 / max(n.dot([-after[1], after[0]]), 0.45))
            for k in range(len(steps)):
                corners = [line[k] - edge[k], line[k + 1] - edge[k + 1], line[k + 1] + edge[k + 1], line[k] + edge[k]]
                mesh.face([place((left + p[0]) * high, (p[1] - 0.5) * high) for p in corners], ink, way)
        left += GLYPHS[c][1] + gap


# ---------------------------------------------------------------- wheels and rods

def wheel(mesh, x, side, radius, near, pin=None):
    """`pin`: the angle of the crank pin, 0 forward, 90 up. The holes of the disc are dark fields, not openings."""
    y = TYRE[1] * side
    sides = (16 if near else 12) if pin is not None else (14 if near else 10)
    at = lambda r, w, out=0.0: (x + r * np.cos(np.radians(w)), y + out * side, radius + r * np.sin(np.radians(w)))
    way = (0.0, side, 0.0)
    turn = 0.0 if pin is None else pin + 180.0 / sides
    angles = [turn + 360.0 * k / sides for k in range(sides + 1)]
    rim = radius * (0.84 if near else 0.80)
    face, deep = (0.0, -0.030) if near else (-0.020, -0.060)
    for a, b in zip(angles, angles[1:]):
        mesh.face([at(radius, a, face), at(radius, b, face), at(rim, b, face), at(rim, a, face)], "tyre", way)
        if near:  # the tread; one sees it from in front
            mesh.face([at(radius, a), at(radius, b), at(radius, b, TYRE[0] - TYRE[1]), at(radius, a, TYRE[0] - TYRE[1])], "steel",
                      np.array(at(1.0, (a + b) / 2)) - at(0.0, 0.0))
    if not near:
        mesh.face([at(rim, a, deep) for a in angles[:-1]], "wheel", way)
        return
    mesh.face([at(radius, a, TYRE[0] - TYRE[1]) for a in angles[:-1]], "frame", (0.0, -side, 0.0))
    if pin is None:  # leading wheel
        rings, hole = (0.12, rim * 0.52, rim * 0.86, rim), lambda k: k % 2
    else:  # the heavy side is opposite the pin
        rings, hole = (0.17, 0.27, 0.50, rim), lambda k: k % 2 and abs((k + 0.5) * 360.0 / sides - 180.0 + 180.0 / sides) > 50.0
    for band, (r0, r1) in enumerate(zip(rings, rings[1:])):
        if band == 0 and pin is not None:
            mesh.face([at(r1, a, deep) for a in angles[:-1]], "wheel", way)
            continue
        if band == 0:
            mesh.face([at(r1, a, deep) for a in angles[:-1]], "wheel", way)
            continue
        for k, (a, b) in enumerate(zip(angles, angles[1:])):
            mesh.face([at(r1, a, deep), at(r1, b, deep), at(r0, b, deep), at(r0, a, deep)], "hole" if band == 1 and hole(k) else "wheel", way)
    hub = [at(rings[0], 360.0 * k / 8, 0.03) for k in range(8)]
    mesh.face(hub, "deep", way)
    if pin is not None:  # the counterweight
        heavy = [pin + 180.0 + w for w in (-52, -26, 0, 26, 52)]
        mesh.face([at(0.60, w, 0.012) for w in heavy] + [at(0.34, heavy[3], 0.012), at(0.34, heavy[1], 0.012)], "deep", way)


def running_gear(mesh, near):
    for side, pin in ((1, 135.0), (-1, 225.0)):  # a quarter of a turn apart
        wheel(mesh, LEAD, side, 0.45, near)
        for x in DRIVERS:
            wheel(mesh, x, side, 0.75, near, pin)
        throw = 0.40 * np.cos(np.radians(pin)), 0.75 + 0.40 * np.sin(np.radians(pin))
        spot = lambda x, out: (x, side * (TYRE[1] + out), None)
        pins = [x + throw[0] for x in DRIVERS]
        y = side * (TYRE[1] + 0.085)
        inner = "l" if side < 0 else "s"
        mesh.bar((pins[4] - 0.08, y, throw[1]), (pins[0] + 0.08, y, throw[1]), 0.06, 0.13, "rod", ends=near, skip=inner)
        y2 = side * (TYRE[1] + 0.19)
        cross = (-3.43, 0.80)
        mesh.bar((pins[2] - 0.10, y2, throw[1]), (cross[0], y2, cross[1]), 0.07, 0.15, "rod", ends=near, skip=inner)
        if not near:
            continue
        for k, x in enumerate(pins):
            mesh.turned((x, y + side * 0.03, throw[1]), (0.0, side, 0.0), [(0.0, 0.12), (0.055 if k != 2 else 0.15, 0.10)], 6, "steel", first=False)
        mesh.box((cross[0] - 0.24, min(y2 - 0.09, y2 + 0.09), 0.64), (cross[0] + 0.20, max(y2 - 0.09, y2 + 0.09), 0.97), "steel", skip="b")
        for z in (1.02, 0.60):  # the guides of the crosshead
            mesh.bar((-4.05, y2, z), (-2.25, y2, z), 0.10, 0.07, "rod", ends=False, skip=inner)
        mesh.bar((cross[0], y2, 0.79), (-2.20, y2, 0.79), 0.08, 0.08, "tyre", ends=False, skip=inner)
        # The red bracket of the link and the rods of the valve gear
        y3 = side * (TYRE[1] + 0.36)
        frame = [(-3.70, 1.10), (-3.78, 1.80), (-4.42, 1.58), (-4.56, 1.36)]
        for a, b in zip(frame, frame[1:] + frame[:1]):
            mesh.bar((a[0], y3, a[1]), (b[0], y3, b[1]), 0.12, 0.17, "red", ends=True, skip=inner)
        mesh.bar((-4.45, y3, 1.42), (pins[2] + 0.25 * np.cos(np.radians(pin - 90)), y3, throw[1] - 0.18), 0.05, 0.08, "rod", ends=False, skip=inner)
        mesh.bar((-4.1, y3, 1.60), (-2.25, y3, 1.38), 0.05, 0.07, "rod", ends=False, skip=inner)
        mesh.bar((-2.95, y3, 1.50), (-3.12, y3, 0.62), 0.05, 0.07, "rod", ends=False, skip=inner)


def cylinders(mesh, near):
    """The case of a cylinder with its valve chest over it, the round covers in front, the steam pipe."""
    for side in (1, -1):
        section = [(0.62, 0.50), (1.20, 0.46), (1.40, 0.58), (1.48, 0.72), (1.48, 1.30), (1.38, 1.50), (1.15, 1.60), (0.62, 1.60)]
        if not near:
            section = [(0.62, 0.52), (1.45, 0.66), (1.45, 1.30), (1.14, 1.57), (0.62, 1.57)]
        section = section if side > 0 else [(-y, z) for y, z in section[::-1]]
        flat = next(k for k in range(len(section)) if abs(section[k][0]) == abs(section[(k + 1) % len(section)][0]) > 1.4)
        mesh.prism(section, -2.25, -0.78 if near else -0.80, "trim", smooth=near, skip=(flat,) if near else ())
        if not near:
            continue
        framed(mesh, lambda u, v: (u, side * 1.48, v), ((-2.25, -0.78), (0.72, 1.30)), 0.06, "trim", (0, side, 0), line=0.03)
        mesh.turned((-0.78, side * 1.07, 0.85), (1, 0, 0), [(0.0, 0.34), (0.10, 0.31), (0.16, 0.16)], 12, ["smokebox", "smokebox", "steel", "steel"], first=False)
        mesh.turned((-0.78, side * 1.08, 1.38), (1, 0, 0), [(0.0, 0.17), (0.14, 0.14)], 8, "smokebox", first=False)
        mesh.turned((-1.38, side * 1.12, 1.55), np.array([0.20, -side * 0.22, 1.0]) / np.linalg.norm([0.2, 0.22, 1.0]),
                    [(0.0, 0.19), (1.25, 0.17)], 8, "smokebox", first=False, last=False)


# ---------------------------------------------------------------- the boiler

AXIS, ROUND = 3.39, 1.035


def boiler(mesh, near):
    sides = 16 if near else 10
    turn = 90.0 + 180.0 / sides
    at = (0.0, 0.0, AXIS)
    mesh.turned((-10.45, 0.0, AXIS), (1, 0, 0), [(0.0, ROUND + 0.02), (1.60, ROUND + 0.02), (1.60, ROUND - 0.02), (7.50, ROUND - 0.02),
                (7.50, ROUND), (10.47, ROUND)] if near else [(0.0, ROUND - 0.055), (10.50, ROUND - 0.055)], sides,
                ["trim", "trim", "boiler", "trim", "smokebox", "smokebox"] if near else "boiler", turn, first=False, last=not near)
    if near:  # two bands round the barrel
        for x in (-4.55, -6.60):
            mesh.turned((x, 0.0, AXIS), (1, 0, 0), [(0.0, ROUND), (0.07, ROUND)], sides, "trim", turn, first=False, last=False)
    # The front wall, the round door a little lower than its middle, the star and the clamps of the door
    way = (1, 0, 0)
    door = (0.0, 0.0, 3.16)
    if near:
        mesh.turned((0.02, 0.0, AXIS), (1, 0, 0), [(0.0, ROUND), (0.05, ROUND - 0.06)], sides, ["trim", "smokebox", "smokebox"], turn, first=False)
        mesh.turned((0.07, 0.0, door[2]), (1, 0, 0), [(0.0, 0.50), (0.05, 0.47), (0.08, 0.30)], 14, ["trim", "smokebox", "smokebox", "smokebox"], first=False)
        for k in range(14):
            w = np.radians(90.0 + 360.0 * k / 14)
            out, across = np.array([0.0, np.cos(w), np.sin(w)]), np.array([0.0, -np.sin(w), np.cos(w)])
            p = np.array([0.0, 0.0, door[2]])
            foot = [p + out * r + across * q + np.array([0.075, 0, 0]) for r, q in ((0.53, -0.026), (0.53, 0.026), (0.63, 0.018), (0.63, -0.018))]
            top = p + out * 0.56 + np.array([0.125, 0, 0])
            for i in range(4):
                mesh.face([foot[i], foot[(i + 1) % 4], top], "white", way)
    front = 0.155 if near else 0.06
    spot = lambda r, k, out: (front + out, r * np.sin(np.radians(36.0 * k)), 3.18 + r * np.cos(np.radians(36.0 * k)))
    if near:
        points = [spot(0.48 if k % 2 == 0 else 0.20, k, 0.0) for k in range(10)]
        for k in range(10):
            mesh.face([points[k], points[(k + 1) % 10], spot(0.0, 0, 0.0)], "white", way)
    points = [spot((0.43 if k % 2 == 0 else 0.175) if near else (0.48 if k % 2 == 0 else 0.20), k, 0.008) for k in range(10)]
    for k in range(10):
        mesh.face([points[k], points[(k + 1) % 10], spot(0.0, 0, 0.075 if near else 0.04)], "red", way)
    if near:
        mesh.turned((front + 0.045, 0.0, 3.18), (1, 0, 0), [(0.0, 0.09), (0.035, 0.075)], 8, "gold", first=False)


def on_top(mesh, near):
    """The chimney, the long casing behind it with the wider half, headlamp, whistles, the dynamo."""
    x, _, top = CHIMNEY
    if near:
        mesh.turned((x, 0, 4.30), (0, 0, 1), [(0.0, 0.47), (0.16, 0.385), (0.42, 0.355), (top - 4.34, 0.375), (top - 4.30, 0.40), (top - 4.30, 0.31), (top - 4.60, 0.29)],
                    12, ["smokebox", "smokebox", "smokebox", "trim", "trim", "hole", "hole"], first=False, last=False)
        mesh.face([(x + 0.3 * np.cos(w), 0.3 * np.sin(w), top - 0.28) for w in np.arange(12) * np.pi / 6], "hole", (0, 0, 1))
    else:
        mesh.turned((x, 0, 4.30), (0, 0, 1), [(0.0, 0.34), (top - 4.30, 0.34)], 8, ["smokebox", "smokebox", "hole"], first=False)
    narrow = [(0.30, 4.30), (0.27, 4.88), (0.15, 5.00), (-0.15, 5.00), (-0.27, 4.88), (-0.30, 4.30)]
    broad = [(0.52, 4.25), (0.50, 4.82), (0.36, 4.98), (-0.36, 4.98), (-0.50, 4.82), (-0.52, 4.25)]
    if not near:
        narrow, broad = [(0.28, 4.30), (0.20, 4.93), (-0.20, 4.93), (-0.28, 4.30)], [(0.50, 4.25), (0.38, 4.93), (-0.38, 4.93), (-0.50, 4.25)]
    tone = ["trim", "boiler", "roof", "boiler", "trim"] if near else ["trim", "roof", "trim"]
    mesh.prism(narrow, -3.25, x - 0.30, "boiler", ends=(False, False), inks=tone + ["boiler"], skip=(len(narrow) - 1,))
    mesh.prism(broad, -5.53, -3.15, "boiler", inks=tone + ["boiler"], skip=(len(broad) - 1,))
    # Headlamp: the glass is the front end of its case
    lamp = (0.08, 0.0, 4.21)
    if near:
        mesh.turned(lamp, (1, 0, 0), [(0.0, 0.20), (0.10, 0.255), (0.48, 0.255), (0.48, 0.285), (0.54, 0.285), (0.54, 0.235)], 12,
                    ["trim", "trim", "white", "white", "white", "trim", "lens"])
        mesh.box((-0.02, -0.17, 3.90), (0.46, 0.17, 3.97), "smokebox", skip="r")
        for x in (-7.30, -7.52):
            mesh.turned((x, 0, 4.38), (0, 0, 1), [(0.0, 0.075), (0.30, 0.055)], 6, "steel", first=False)
        mesh.turned((-9.95, 0.33, 4.62), (1, 0, 0), [(0.0, 0.16), (0.62, 0.16)], 8, "trim")
        mesh.box((-9.75, 0.20, 4.25), (-9.50, 0.46, 4.52), "trim", skip="bt")
    else:
        mesh.turned(lamp, (1, 0, 0), [(0.0, 0.20), (0.53, 0.245)], 8, ["trim", "trim", "lens"], first=False)


def boards(mesh, near):
    """The running boards with their red edge, which goes down to the front as the rail of the ladder."""
    for side in (1, -1):
        rear = -8.78 if side > 0 and near else -10.40
        out, inner = 1.51, 0.90
        low, high = sorted((side * out, side * inner))
        outer = {"l" if side > 0 else "s": "red"}
        gone = "fr" + ("s" if side > 0 else "l")
        mesh.box((rear, low, 2.86), (-0.66, high, 2.95), "trim", skip=gone + ("" if near else "b"), **outer)
        if near and side > 0:  # the board on the left comes down to the cab in two steps
            mesh.box((-9.11, low, 2.57), (-8.67, high, 2.66), "trim", skip="s", **outer)
            mesh.box((-10.40, low, 2.30), (-9.05, high, 2.39), "trim", skip="s", **outer)
        a, b = (-0.70, 2.90), (0.80, 0.42)
        if not near:
            mesh.face([(a[0], side * out, 2.95), (a[0] - 0.12, side * out, 2.86), (b[0] - 0.16, side * out, b[1]), (b[0], side * out, b[1])], "red", (0, side, 0))
            for y0, y1, ink in ((out - 0.07, out, "red"), (1.07, 1.13, "smokebox")):
                mesh.face([(a[0], side * y0, 2.95), (b[0], side * y0, b[1]), (b[0], side * y1, b[1]), (a[0], side * y1, 2.95)], ink, (1, 0, 1))
            continue
        mesh.bar((a[0], side * (out - 0.02), a[1]), (b[0], side * (out - 0.02), b[1]), 0.06, 0.13, "red", ends=True)
        mesh.bar((a[0], side * 1.10, a[1]), (b[0], side * 1.10, b[1]), 0.05, 0.11, "smokebox", ends=False)
        for k in range(6):
            t = (k + 0.7) / 6.0
            x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            low, high = sorted((side * 1.12, side * 1.47))
            mesh.box((x - 0.10, low, z - 0.02), (x + 0.10, high, z + 0.02), "trim", skip="ls")
        # Handrails: along the boiler and from the ladder up to the smokebox
        mesh.bar((-9.6, side * 1.02, 3.94), (-0.55, side * 1.02, 3.94), 0.035, 0.035, "trim", ends=False, skip="s" if side > 0 else "l")
        mesh.bar((-0.10, side * 1.02, 4.00), (0.86, side * 1.16, 1.20), 0.035, 0.035, "steel", ends=False)
        # Reservoirs under the boards
        for x0, x1, z, r, n in ((-4.00, -1.72, 2.46, 0.25, 10), (-8.74, -7.33, 2.58, 0.15, 8)):
            mesh.turned((x0, side * 1.22, z), (1, 0, 0), [(0.0, r * 0.55), (0.09, r), (x1 - x0 - 0.09, r), (x1 - x0, r * 0.55)], n, "trim")
    if not near:
        for side in (1, -1):
            mesh.turned((-4.0, side * 1.22, 2.46), (1, 0, 0), [(0.0, 0.25), (2.28, 0.25)], 6, "trim", first=False)


def front(mesh, near):
    """Beam, pilot, coupler, small lamps, and the air pump on the left. This engine has no buffers."""
    for side in ((1, -1) if near else (1,)):
        low, high = (0.16, 1.07) if side > 0 else (-1.07, -0.16)
        if not near:
            low = -1.07
        mesh.box((0.72, low, 0.82), (0.88, high, 1.17), "red", skip="r" if near else "rtb")
    mesh.box((-0.60, -0.95, 1.10), (0.74, 0.95, 1.16), "smokebox", skip="r" if near else "rfb")
    # The pilot: two slanted plates that meet in the middle, dark between the bars
    for side in (1, -1):
        top, foot = [(0.86, side * 0.10, 0.84), (0.80, side * 0.56, 0.84)], [(1.36, 0.0, 0.27), (1.00, side * 0.90, 0.27)]
        top, foot = np.array(top, float), np.array(foot, float)
        at = lambda u, v: top[0] + (top[1] - top[0]) * u + (foot[0] + (foot[1] - foot[0]) * u - top[0] - (top[1] - top[0]) * u) * v
        way = (1.0, side * 0.5, 0.8)
        if near:
            us, vs = [0.0, 0.10, 0.22, 0.33, 0.45, 0.56, 0.68, 0.80, 1.0], [0.0, 0.16, 0.84, 1.0]
            mesh.plate(at, [0.0, 1.0], vs[:2], lambda i, j: "red", way)
            mesh.plate(at, us, vs[1:3], lambda i, j: "hole" if i % 2 else "red", way)
            mesh.plate(at, [0.0, 1.0], vs[2:], lambda i, j: "red", way)
            mesh.face([top[1], foot[1], foot[1] - [0.35, 0, 0], top[1] - [0.2, 0, 0]], "deep", (0, side, 0))
        else:
            mesh.plate(at, [0.0, 1.0], [0.0, 1.0], lambda i, j: "deep", way)
            mesh.face([(0.96, side * 0.72 + u, 1.64 + v) for u, v in ((-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12))], "lens", (1, 0, 0))
    if near:
        mesh.box((0.84, -0.15, 0.90), (1.18, 0.15, 1.24), "smokebox", skip="r")
        mesh.box((1.18, -0.24, 0.92), (COUPLERS[0], -0.02, 1.22), "steel", skip="r")
        mesh.box((1.18, 0.10, 0.94), (COUPLERS[0] - 0.10, 0.22, 1.20), "steel", skip="r")
        for side in (1, -1):
            mesh.box((0.80, side * 0.72 - 0.06, 1.17), (0.86, side * 0.72 + 0.06, 1.50), "red", skip="br")
            mesh.turned((0.78, side * 0.72, 1.64), (1, 0, 0), [(0.0, 0.10), (0.14, 0.145), (0.18, 0.145), (0.18, 0.115)], 8, ["trim", "white", "white", "trim", "lens"])
            mesh.bar((0.62, side * 0.45, 1.16), (-0.30, side * 0.45, 2.52), 0.07, 0.10, "smokebox", ends=False)
        # The air pump stands on the left
        mesh.turned((0.33, 0.80, 1.50), (0, 0, 1), [(0.0, 0.17), (0.48, 0.17), (0.48, 0.11), (0.66, 0.11), (0.66, 0.23), (1.22, 0.23), (1.30, 0.15)], 10,
                    ["trim", "trim", "smokebox", "trim", "trim", "trim", "trim", "trim"], first=False)
        text(mesh, "5248", lambda u, v: (0.892, 0.58 + u, 1.00 + v), 0.17, (1, 0, 0), thick=0.17)
        text(mesh, "Л", lambda u, v: (0.892, -0.52 + u, 1.00 + v), 0.17, (1, 0, 0), thick=0.17)
    else:
        mesh.box((0.88, -0.14, 0.94), (COUPLERS[0], 0.14, 1.19), "steel", skip="r")


def frame(mesh, near):
    mesh.box((-12.20, -0.60, 0.62), (0.60, 0.60, 1.28), "frame", skip="" if near else "b")
    mesh.box((-1.95, -0.66, 1.20), (-0.62, 0.66, 2.55), "smokebox", skip="tb")  # the saddle under the smokebox
    if near:
        for x in (-2.95, -3.80, -4.95):  # daylight between them, as on the real one
            mesh.box((x - 0.10, -0.80, 1.20), (x + 0.10, 0.80, 2.60), "frame", skip="tb")
    # The firebox goes down between the last wheels
    x0, x1 = -10.40, (-5.80, -6.60)
    for side in (1, -1):
        mesh.face([(x0, side * 0.99, 3.0), (x1[0], side * 0.96, 3.0), (x1[0], side * 0.90, 2.45), (x1[1], side * 0.90, 1.62), (x0, side * 0.90, 1.62)], "frame", (0, side, 0))
        if near:
            low, high = sorted((side * 0.60, side * 1.18))
            mesh.box((x0, low, 1.52), (-6.30, high, 1.62), "steel", skip="r" + ("s" if side > 0 else "l"))
    mesh.face([(x1[0], 0.90, 2.45), (x1[0], -0.90, 2.45), (x1[1], -0.90, 1.62), (x1[1], 0.90, 1.62)], "frame", (1, 0, -1))


# ---------------------------------------------------------------- the cab and the tender

CAB = (-12.25, -10.39)
WALL, FLOOR, EAVES, RIDGE = 1.57, 2.09, 3.93, 4.93
PANES = ((-12.03, -11.27), (-11.19, -10.53))
SILL, HEAD = 3.09, 3.80


def roof(near):
    steps = 8 if near else 4
    line = []
    for k in range(steps + 1):  # flat in the middle, round over the eaves
        w = np.pi * k / steps
        line.append((WALL * 1.02 * np.sign(np.cos(w)) * abs(np.cos(w)) ** 0.80, EAVES - 0.02 + (RIDGE - EAVES) * np.sin(w) ** 0.85))
    return line


def cab(mesh, near):
    rear, fore = CAB
    for side in (1, -1):
        way = (0, side, 0)
        place = lambda u, v: (u, side * WALL, v)
        if near:
            framed(mesh, place, ((rear, fore), (FLOOR, 3.06)), 0.055, "cab", way, line=0.032)
            us = [rear, PANES[0][0], PANES[0][1], PANES[1][0], PANES[1][1], fore]
            mesh.plate(place, [rear, fore], [3.06, SILL], lambda i, j: "cab", way)
            mesh.plate(place, us, [SILL, HEAD], lambda i, j: "glass" if i % 2 else "cab", way)
            mesh.plate(place, [rear, fore], [HEAD, EAVES], lambda i, j: "cab", way)
            right = -side  # to the right of the reader
            text(mesh, "Л-5248", lambda u, v: ((rear + fore) / 2 + right * u, side * (WALL + 0.012), 2.40 + v), 0.34, way)
            mesh.turned(((rear + fore) / 2, side * WALL, 2.80), (0, side, 0), [(0.0, 0.11), (0.012, 0.10)], 8, "gold", first=False)
            # The ladder behind the cab
            for x in (-12.72, -12.34):
                mesh.bar((x, side * 1.44, 0.55), (x, side * 1.44, 2.20), 0.05, 0.05, "trim", ends=False)
            for z in (0.60, 1.00, 1.40, 1.80):
                low, high = sorted((side * 1.30, side * 1.48))
                mesh.box((-12.72, low, z - 0.02), (-12.34, high, z + 0.02), "trim", skip="fr" + ("s" if side > 0 else "l"))
            mesh.bar((-12.50, side * 1.53, 2.10), (-12.50, side * 1.53, 3.85), 0.035, 0.035, "steel", ends=False)
        else:
            rows = [(FLOOR, None), (2.27, "rod"), (2.53, None), (SILL, "glass"), (HEAD, None), (EAVES, None)]  # the number, the windows
            for (low, ink), (high, _) in zip(rows, rows[1:]):
                mesh.plate(place, [rear, PANES[0][0], PANES[1][1], fore] if ink else [rear, fore], [low, high], lambda i, j: ink if i == 1 else "cab", way)
    arch = roof(near)
    # The roof stands a little over both ends; over the front wall it falls to the boiler
    for (ya, za), (yb, zb) in zip(arch, arch[1:]):
        n = np.array([0.0, zb - za, ya - yb]) * np.sign((za + zb) / 2 - EAVES + 0.5)
        n = n if n[2] >= 0 or abs(n[1]) > abs(n[2]) else -n
        middle = np.array([0.0, (ya + yb) / 2, (za + zb) / 2 - 3.6])
        mesh.face([(rear - 0.45, ya, za), (rear - 0.45, yb, zb), (fore - 0.12, yb, zb), (fore - 0.12, ya, za)], "roof", middle)
        mesh.face([(fore - 0.12, ya, za), (fore - 0.12, yb, zb), (fore + 0.06, yb * 0.90, EAVES - 0.1 + (zb - EAVES + 0.1) * 0.86), (fore + 0.06, ya * 0.90, EAVES - 0.1 + (za - EAVES + 0.1) * 0.86)], "cab", middle + [0.9, 0, 0])
    wall = [(y * 0.90, EAVES - 0.1 + (z - EAVES + 0.1) * 0.86) for y, z in arch]
    mesh.face([(fore + 0.06, y, z) for y, z in wall] + [(fore + 0.06, -WALL * 0.9, 3.2), (fore + 0.06, WALL * 0.9, 3.2)], "cab", (1, 0, 0))
    for side in (1, -1):  # the front wall beside the boiler with its narrow window
        place = lambda u, v: (fore, side * u, v)
        if near:
            mesh.plate(place, [0.95, 1.12, 1.44, WALL], [FLOOR, SILL, HEAD, EAVES], lambda i, j: "glass" if i == 1 and j == 1 else "cab", (1, 0, 0))
            mesh.face([place(*p) for p in ((0.95, EAVES), (1.485, EAVES), (1.395, 4.26), (0.95, 4.50))], "cab", (1, 0, 0))  # up under the roof
        else:
            mesh.plate(place, [0.95, WALL], [FLOOR, EAVES], lambda i, j: "cab", (1, 0, 0))
    # Behind it is dark: a wall a hand inside of the open back
    mesh.face([(rear + 0.10, y, z) for y, z in arch] + [(rear + 0.10, -WALL, FLOOR), (rear + 0.10, WALL, FLOOR)], "hole", (-1, 0, 0))
    mesh.box((rear - 0.30, -1.30, FLOOR - 0.34), (fore, 1.30, FLOOR), "frame", skip="ft" if near else "ftb")


TANK, BUNKER_END, REAR = -13.15, (-19.06, -19.62), -21.24
BODY, LOW, MID, HIGH = 1.55, 1.20, 3.25, 3.98


def tender(mesh, near):
    for side in (1, -1):
        way = (0, side, 0)
        place = lambda u, v: (u, side * BODY, v)
        if near:
            framed(mesh, place, ((REAR, TANK), (LOW, MID)), 0.09, "tender", way, line=0.04)
        else:
            mesh.plate(place, [REAR, TANK], [LOW, MID], lambda i, j: "tender", way)
        mesh.face([place(BUNKER_END[1], MID), place(TANK, MID), place(TANK, HIGH), place(BUNKER_END[0], HIGH)], "tender", way)
        if near:
            low, high = sorted((side * 1.42, side * BODY))
            mesh.box((BUNKER_END[0], low, HIGH), (TANK, high, HIGH + 0.04), "trim", skip="fb")
            mesh.face([(BUNKER_END[0], side * 1.47, HIGH), (TANK, side * 1.47, HIGH), (TANK, side * 1.47, HIGH - 0.35), (BUNKER_END[0], side * 1.47, HIGH - 0.35)], "hole", (0, -side, 0))
    mesh.face([(REAR, BODY, LOW), (REAR, -BODY, LOW), (REAR, -BODY, MID), (REAR, BODY, MID)], "tender", (-1, 0, 0))
    mesh.face([(REAR, BODY, MID), (REAR, -BODY, MID), (BUNKER_END[1], -BODY, MID), (BUNKER_END[1], BODY, MID)], "trim", (0, 0, 1))
    mesh.face([(BUNKER_END[1], BODY, MID), (BUNKER_END[1], -BODY, MID), (BUNKER_END[0], -BODY, HIGH), (BUNKER_END[0], BODY, HIGH)], "tender", (-1, 0, 1))
    mesh.face([(TANK, BODY, LOW), (TANK, -BODY, LOW), (TANK, -BODY, HIGH), (TANK, BODY, HIGH)], "frame", (1, 0, 0))
    # The hood behind the cab
    hood = [(1.52, 3.90), (1.30, 4.32), (0.80, 4.50), (-0.80, 4.50), (-1.30, 4.32), (-1.52, 3.90)] if near else [(1.45, 3.90), (0.93, 4.43), (-0.93, 4.43), (-1.45, 3.90)]
    mesh.prism(hood, -14.55, TANK + 0.02, "trim", skip=(len(hood) - 1,))
    coal(mesh, near)
    # Frame, bogies, coupler
    mesh.box((-21.52, -1.50, 0.94), (-12.93, 1.50, 1.15), "red", skip="b" if near else "bf", f="frame", t="frame")
    for side in (1, -1):
        for x in TENDER:
            at = lambda r, k, n, y: (x + r * np.cos(2 * np.pi * k / n), side * y, 0.525 + r * np.sin(2 * np.pi * k / n))
            n = 12 if near else 8
            if near:
                for k in range(n):
                    mesh.face([at(0.525, k, n, TYRE[1]), at(0.525, k + 1, n, TYRE[1]), at(0.45, k + 1, n, TYRE[1]), at(0.45, k, n, TYRE[1])], "rod", (0, side, 0))
                    mesh.face([at(0.525, k, n, TYRE[1]), at(0.525, k + 1, n, TYRE[1]), at(0.525, k + 1, n, TYRE[0]), at(0.525, k, n, TYRE[0])], "steel",
                              np.array(at(1.0, k + 0.5, n, 0.0)) - at(0.0, 0, n, 0.0))
                mesh.face([at(0.45, k, n, TYRE[1]) for k in range(n)], "frame", (0, side, 0))
                mesh.face([at(0.525, k, n, TYRE[0]) for k in range(n)], "frame", (0, -side, 0))
                mesh.box((x - 0.13, min(side * 0.98, side * 1.16), 0.38), (x + 0.13, max(side * 0.98, side * 1.16), 0.72), "steel", skip="s" if side > 0 else "l")
            else:
                mesh.face([at(0.525, k, n, TYRE[1] - 0.06) for k in range(n)], "steel", (0, side, 0))
        if near:
            for b, a in (TENDER[:2], TENDER[2:]):  # the side of a bogie is one plate with a hole to each side of its springs
                y, m = side * 1.05, (a + b) / 2
                place = lambda u, v: (u, y, v)
                mesh.face([place(a - 0.30, 0.86), place(b + 0.30, 0.86), place(b + 0.22, 0.72), place(a - 0.22, 0.72)], "steel", (0, side, 0))
                mesh.box((m - 0.34, min(side * 0.96, side * 1.12), 0.26), (m + 0.34, max(side * 0.96, side * 1.12), 0.84), "frame", skip="s" if side > 0 else "l")
                for end, back in ((a, m - 0.34), (b, m + 0.34)):
                    mesh.face([place(end, 0.44), place(end, 0.34), place(back, 0.22), place(back, 0.32)], "steel", (0, side, 0))
    mesh.box((COUPLERS[1], -0.16, 0.92), (-21.50, 0.16, 1.22), "steel", skip="f")
    if near:
        text(mesh, "Л-5248", lambda u, v: (REAR - 0.012, -u, 2.72 + v), 0.30, (-1, 0, 0))
        for y in (0.95, 1.25):
            mesh.bar((-21.34, y, 1.16), (-21.34, y, 3.30), 0.04, 0.04, "trim", ends=False)
        for k in range(5):
            mesh.box((-21.36, 0.95, 1.40 + 0.38 * k), (-21.32, 1.25, 1.44 + 0.38 * k), "trim", skip="lsfb")


def coal(mesh, near):
    """A heap of flat facets; the heights are a table, so that every run gives the same."""
    if near:
        rises = [[0.0, 0.20, 0.26, 0.18, 0.0], [0.02, 0.52, 0.66, 0.44, 0.0], [-0.02, 0.46, 0.74, 0.62, 0.03], [0.03, 0.60, 0.58, 0.68, -0.02],
                 [0.0, 0.34, 0.50, 0.30, 0.02], [-0.10, -0.04, 0.02, -0.05, -0.10]]
        xs, ys = np.linspace(-14.45, -18.95, 6), np.linspace(-1.46, 1.46, 5)
    else:
        rises, xs, ys = [[0.0, 0.30, 0.0], [0.0, 0.50, 0.0], [-0.10, 0.0, -0.10]], np.linspace(-14.45, -18.95, 3), np.linspace(-1.46, 1.46, 3)
    shift = lambda i, j: (0.16 * np.sin(5.1 * i + 2.3 * j) if 0 < i < len(xs) - 1 else 0.0, 0.10 * np.cos(3.7 * i + 4.1 * j) if 0 < j < len(ys) - 1 else 0.0)
    at = lambda i, j: (xs[i] + shift(i, j)[0], ys[j] + shift(i, j)[1], HIGH - 0.10 + rises[i][j])
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            a, b, c, d = at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)
            if (i + j) % 2:
                a, b, c, d = b, c, d, a
            mesh.face([a, b, c], "coal2" if (i * 2 + j) % 3 == 0 else "coal", (0, 0, 1))
            mesh.face([a, c, d], "coal2" if (i + j * 2) % 4 == 1 else "coal", (0, 0, 1))


def glow():
    """What burns at night, 3 cm before the glass it stands for: less is lost in the steps of the depth buffer from 60 m on,
    as seen from the cabin of the van. Of the front windows only a strip beside the boiler
    would show, in the shape of a letter: they stay dark."""
    mesh = Mesh()
    lamp = lambda x, y, z, r, n: mesh.face([(x, y + r * np.cos(2 * np.pi * k / n), z + r * np.sin(2 * np.pi * k / n)) for k in range(n)], "white", (1, 0, 0))
    lamp(0.65, 0.0, 4.21, 0.235, 12)
    for side in (1, -1):
        lamp(0.99, side * 0.72, 1.64, 0.115, 8)
        mesh.plate(lambda u, v: (u, side * (WALL + 0.03), v), [PANES[0][0], PANES[0][1], PANES[1][0], PANES[1][1]], [SILL, HEAD],
                   lambda i, j: None if i == 1 else "white", (0, side, 0))
    return mesh


def engine(near):
    mesh = Mesh()
    counts = []
    for part in (running_gear, cylinders, boiler, on_top, boards, front, frame, cab, tender):
        before = len(mesh.index)
        part(mesh, near)
        counts.append("%s %d" % (part.__name__, (len(mesh.index) - before) // 3))
    print("near:" if near else "far:", ", ".join(counts))
    return mesh


# ---------------------------------------------------------------- writing

# name: base colour, metallic, roughness
MATERIALS = {"engine": ([1.0, 1.0, 1.0, 1.0], 0.0, 0.72), "glow": ([0.95, 0.90, 0.78, 1.0], 0.0, 0.5)}


def glb(path, nodes):
    """A binary glTF of {node: (material, Mesh, with colours)} with nothing in it that changes from run to run."""
    blob = bytearray()
    views, accessors, shapes = [], [], []

    def accessor(data, component, kind, target, bounds=False, normalized=False):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if bounds:
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        if normalized:
            entry["normalized"] = True
        blob.extend(data.tobytes())
        accessors.append(entry)
        return len(accessors) - 1

    used = list(dict.fromkeys(material for material, _, _ in nodes.values()))
    for name, (material, mesh, coloured) in nodes.items():
        rows, index = mesh.welded()
        assert len(rows) <= 65535
        shape = {"POSITION": accessor(rows[:, :3].astype("<f4"), 5126, "VEC3", 34962, bounds=True),
                 "NORMAL": accessor(rows[:, 3:6].astype("<f4"), 5126, "VEC3", 34962)}
        if coloured:
            shape["COLOR_0"] = accessor(np.concatenate([rows[:, 6:9], np.full((len(rows), 1), 255.0)], 1).astype("u1"), 5121, "VEC4", 34962, normalized=True)
        shapes.append({"name": name, "primitives": [{"attributes": shape, "indices": accessor(index.astype("<u2"), 5123, "SCALAR", 34963),
                                                     "material": used.index(material)}]})
        print("%s: %d triangles, %d vertices, %s .. %s" % (name, len(index) // 3, len(rows), rows[:, :3].min(0), rows[:, :3].max(0)))
    while len(blob) % 4:
        blob.append(0)
    head = {"asset": {"version": "2.0", "generator": "build_steam_engine.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
            "nodes": [{"name": name, "mesh": i} for i, name in enumerate(nodes)], "meshes": shapes,
            "materials": [{"name": name, "pbrMetallicRoughness": {"baseColorFactor": MATERIALS[name][0], "metallicFactor": MATERIALS[name][1],
                           "roughnessFactor": MATERIALS[name][2]}} for name in used],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    body = json.dumps(head, separators=(",", ":")).encode()
    body += b" " * (-len(body) % 4)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(body) + len(blob)) + struct.pack("<I4s", len(body), b"JSON") + body
                           + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print("wrote", Path(path).name, Path(path).stat().st_size, "bytes")


def main():
    parser = argparse.ArgumentParser(prog="build_steam_engine.py")
    parser.add_argument("--out", required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    glb(args.out, {"near": ("engine", engine(True), True), "far": ("engine", engine(False), True), "glow": ("glow", glow(), False)})


if __name__ == "__main__":
    main()
