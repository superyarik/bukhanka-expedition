"""Build the trees that a PC draws near the camera: bark and cards with branches from the atlas of
build_foliage.py, out of the same boughs and tufts as the opaque trees of build_forest.py.
Usage: blender --background --factory-startup --python build_forest_pc.py -- [out dir]
(Blender only for its numpy; the out dir defaults to art/forest.)

trees_pc.glb holds four meshes, one surface each: fir_full, fir_sparse, birch_full, birch_sparse.
A tree is 1 high, Y up, the foot of the trunk in the origin. The sparse tree has some of the cards of the
full one, larger and flat. Every vertex of a card of the full tree knows its way there, onto its card or
into its root: the shader thins the tree out along it before the hand-over, so that the change does not
show. Only the bark has none. foliage_cards.gdshader reads:
COLOR rgb the tone (0.5 is the tint of the tree), a 0 for bark, which takes no tint, else the light on
      the lower side of a card;
UV    the place in the atlas;
UV2   x the wind, 0 at the root .. 1 at the tips, y how well the place holds snow;
CUSTOM0 (TEXCOORD_2 and 3) xyz the way to the place in the sparse tree, w the number of the bough,
      0..1, by which the shader gives every tree boughs of its own; 0 for the trunk."""
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True  # no __pycache__ beside the tools
import build_forest as plain
from build_forest import BIRCH_BARK, CROWN, FIR_BARK, FOOT, SEED, TAU, TUFTS, UP, WHORLS, around, unit

ATLAS = 1024.0
BIRCH_COLUMN, FIR_COLUMN = 16, 176       # where 128 pixels of bark go once round the trunk
FIR_CELLS, BIRCH_CELLS = 320, 672        # the left edge of the cells
WIDE, HIGH = 352, 256                    # of a cell
NEEDLES_BELOW, LEAVES_BELOW = 0.48, 0.84  # the light on the lower side: leaves let more through


class Cards(plain.Mesh):
    """`full` draws every card with its bends; else only the kept ones, straight."""

    def __init__(self, full):
        super().__init__()
        self.full = full

    def vertex(self, at, normal, tone, below, uv, wind, snow, way=(0.0, 0.0, 0.0), number=0.0):
        self.rows.append(np.concatenate([at, unit(np.asarray(normal, float)), np.clip(np.ones(3) * tone, 0.0, 1.0), [below], uv,
                                         np.clip((wind, snow), 0.0, 1.0), way, [number]]))
        return len(self.rows) - 1

    def bark(self, rings, sides, tone, column, scale, wind=(0.0, 0.0), number=0.0, tip=False, from_=0.0, lit=0.0):
        """A trunk or a limb through `rings` of (centre, radius); `scale` heights of a tree fill the picture,
        which starts `from_` above the foot of its trunk; `lit` as in Mesh.tube of the opaque trees."""
        rows = []
        walked = from_
        for k, (centre, radius) in enumerate(rings):
            before, after = rings[max(k - 1, 0)][0], rings[min(k + 1, len(rings) - 1)][0]
            axis = unit(after - before)
            side = unit(np.cross(axis, [0.31, 0.17, 0.93]))
            other = np.cross(side, axis)
            walked += np.linalg.norm(centre - before)
            along = k / (len(rings) - 1)
            shade = tone(centre) if callable(tone) else tone
            row = []
            for i in range(sides + 1):
                out = side * np.cos(i * TAU / sides) + other * np.sin(i * TAU / sides)
                uv = ((column + 128.0 * i / sides) / ATLAS, np.clip(1.0 - walked / scale, 0.0, 1.0))
                row.append(self.vertex(centre + out * radius, out + UP * lit, shade, 0.0, uv, wind[0] + (wind[1] - wind[0]) * along, 0.0, number=number))
            rows.append(row)
        for k, (low, high) in enumerate(zip(rows, rows[1:])):
            axis = unit(rings[k + 1][0] - rings[k][0])
            for i in range(sides):
                self.outward(low[i], low[i + 1], high[i] if tip and k == len(rows) - 2 else high[i + 1], rings[k][0], axis)
                if not (tip and k == len(rows) - 2):
                    self.outward(low[i], high[i + 1], high[i], rings[k][0], axis)

    def card(self, cell, bends, place, aim, look, below, number, up, tip=1.0):
        """A branch folded along its stem: `bends` rows from the root to the tip, three points across.
        place(u, v) is where a point is, aim(u, v) where an end of the card goes in the sparse tree, and the
        points between the ends go on straight lines between them; u 0..1 from the root, v -1..1 across.
        look(at, u, v) gives its normal, tone, wind and snow; `up` the way its upper side looks;
        `tip` is the share of the picture's width that is left at the tip, where there is nothing in its corners."""
        rows = [0.0, 1.0] if not self.full else np.linspace(0.0, 1.0, bends + 1)
        grid = []
        ends = [[aim(u, v) for v in (-half, 0.0, half)] for u, half in ((0.0, 1.0), (1.0, tip))]
        for u in rows:
            row = []
            half = 1.0 + (tip - 1.0) * u
            for i, v in enumerate((-half, 0.0, half)):
                target = ends[0][i] + (ends[1][i] - ends[0][i]) * u
                at = place(u, v) if self.full else target
                normal, tone, wind, snow = look(at, u, v)
                uv = ((cell[0] + 3.0 + (WIDE - 6.0) * u) / ATLAS, (cell[1] + HIGH * 0.5 + (HIGH * 0.5 - 4.0) * v) / ATLAS)
                row.append(self.vertex(at, normal, tone, below, uv, wind, snow, target - at, number))
            grid.append(row)
        for low, high in zip(grid, grid[1:]):
            for i in range(2):
                way = up((low[i], high[i + 1]))
                self.turned(low[i], low[i + 1], high[i + 1], way)
                self.turned(low[i], high[i + 1], high[i], way)


# ---------------------------------------------------------------- fir

DROOP = np.array([0.0, 0.24, 0.66, 0.97])  # how far a bough has gone down at its thirds: it hangs, the tip lifts again


def fir_card(mesh, kept, cell, angle, root, reach, drop, width, lift, number, fold=0.42, shade=1.0):
    out, side = around(angle), around(angle + TAU / 4)
    larger = 1.03

    def at(u, v, down, size):
        return UP * (root - drop * size * down - abs(v) * width * size * fold * min(1.0, u * 2.0 + 0.3)) + out * reach * size * u + side * v * width * size

    def place(u, v):
        return at(u, v, np.interp(u, np.linspace(0.0, 1.0, 4), DROOP), 1.0)

    def aim(u, v):
        return at(u, v, u * 0.98, larger) if kept else UP * root

    def look(p, u, v):
        tone = (0.21 + 0.57 * u ** 0.8 + 0.05 * abs(v)) * (0.92 + 0.22 * lift) * shade
        return out * (0.45 + 0.35 * u) + side * v * 0.35 + UP * 0.62, tone, 0.10 + 0.85 * u, 0.40 + 0.60 * u

    if kept or mesh.full:
        mesh.card((FIR_CELLS, cell * HIGH), 3 if reach > 0.09 else 2, place, aim, look, NEEDLES_BELOW, number, lambda _: UP + out * 0.4, 0.5)


def fir(full):
    mesh = Cards(full)
    rng = np.random.default_rng(SEED + 7)
    numbers = iter(rng.permutation(400) / 401.0 + 1.0 / 401.0)

    def shade(p):  # dark in the crown
        return FIR_BARK * (1.0 - 0.55 * np.clip((p[1] - 0.20) / 0.2, 0.0, 1.0))

    if full:
        rings = [(FOOT, 0.050), (0.02, 0.038), (0.10, 0.033), (0.28, 0.029), (0.60, 0.018), (0.94, 0.003)]
    else:
        rings = [(FOOT, 0.040), (0.21, 0.030), (0.94, 0.003)]
    mesh.bark([(UP * y, r) for y, r in rings], 8 if full else 5, shade, FIR_COLUMN, 1.8)
    boughs = list(plain.fir_boughs())
    for k, (angle, root, reach, drop, room, lift) in enumerate(boughs):
        fir_card(mesh, True, k % 3, angle, root, reach * 0.95, drop * 0.94, reach * 0.40, lift, next(numbers))
    # Between the whorls, shorter: the light comes through there in the opaque tree.
    for k, ((low, l0, h0, _), (high, l1, h1, _)) in enumerate(zip(WHORLS, WHORLS[1:])):
        count = [6, 6, 5, 4, 4, 3, 2][k]
        for i in range(count):
            angle = k * 1.7 + 0.5 + (i + rng.uniform(-0.2, 0.2)) * TAU / count
            fir_card(mesh, True, (i + k) % 3, angle, (low + high) / 2 + rng.uniform(-0.012, 0.012), (l0 + l1) / 2 * rng.uniform(0.68, 0.88), (h0 + h1) / 2 * rng.uniform(0.60, 0.80),
                     (l0 + l1) / 2 * 0.34, (k + 0.5) / 7, next(numbers), shade=0.86)
    for k, ((low, l0, h0, _), (high, l1, h1, _)) in enumerate(zip(WHORLS[:6], WHORLS[1:])):
        for i in range(6 if k < 4 else 4):
            angle = k * 0.9 + (i + rng.uniform(-0.3, 0.3)) * TAU / (6 if k < 4 else 4)
            root = low + (high - low) * rng.uniform(0.1, 0.9)
            fir_card(mesh, False, 3, angle, root, l0 * rng.uniform(0.70, 1.02), h0 * rng.uniform(0.5, 1.0), l0 * 0.26, k / 7, next(numbers), shade=0.90)
    # The leader and its youngest whorl: two crossed cards, a third between them near the camera.
    for i, angle in enumerate((0.4, 0.4 + TAU / 4, 0.4 + TAU / 8) if full else (0.4, 0.4 + TAU / 4)):
        side, face = around(angle), around(angle + TAU / 4)

        def place(u, v):
            return UP * (0.915 + 0.135 * u) + side * v * 0.034

        def aim(u, v):
            return place(u, v if i < 2 else 0.0)

        mesh.card((FIR_CELLS, 3 * HIGH), 1, place, aim, lambda p, u, v: (side * v + UP * 0.8 + face * 0.4, 0.38 + 0.2 * u, 0.4 + 0.15 * u, 0.7 + 0.2 * u),
                  1.0, 0.0, lambda _: face, 0.6)
    return mesh


# ---------------------------------------------------------------- birch

# The tufts of the opaque birch and two more inside: the crown closes there. Where their limbs leave the trunk.
SPRAYS = TUFTS + [((-0.060, 0.800, -0.060), 0.085, 0.085), ((-0.010, 0.960, 0.085), 0.080, 0.080)]
LIMBS = [0.40, 0.49, 0.45, 0.60, 0.56, 0.64, 0.74, 0.70, 0.82, 0.92, 0.67, 0.79]


def birch_card(mesh, kept, cell, root, turn, lift, reach, roll, centre, number, warm, tone):
    """A spray that starts out from its limb and then hangs."""
    out, larger = around(turn), 1.10
    first = unit(out * np.cos(lift) + UP * np.sin(lift))
    last = unit(out * 0.35 - UP)
    while True:  # shorter, if it would stick out of the room of a tree (SPREAD in forest_visuals.gd)
        middle = root + first * reach * 0.52
        tip = middle + last * reach * 0.48
        if max(np.hypot(*(root + (p - root) * larger)[[0, 2]]) for p in (middle, tip)) < 0.242:
            break
        reach *= 0.95
    chord = unit(tip - root)
    across = np.cross(chord, unit(np.cross(chord, UP) + chord * 1e-3))
    flat = np.cross(across, chord)
    side = flat * np.cos(roll) + across * np.sin(roll)
    fold = np.cross(side, chord)
    fold = fold if fold[1] < 0.0 else -fold
    width = reach * 0.46

    def at(u, v, bent, size):
        spine = (root + (middle - root) * u * 2.0 if u <= 0.5 else middle + (tip - middle) * (u * 2.0 - 1.0)) if bent else root + (tip - root) * u
        return root + (spine - root) * size + side * v * width * size + fold * abs(v) * width * size * 0.40

    def place(u, v):
        return at(u, v, True, 1.0)

    def aim(u, v):
        return at(u, v, False, larger) if kept else root

    def look(p, u, v):
        normal = unit(p - centre + UP * 0.03) * 0.5 + unit((p - CROWN) * [1.0, 0.8, 1.0]) * 0.5 + UP * 0.30
        deep = np.clip(np.linalg.norm((p - CROWN) * [1.0, 0.75, 1.0]) / 0.24, 0.0, 1.0)
        return normal, warm * tone * (0.72 + 0.34 * deep), 0.35 + 0.65 * u, np.clip(0.39 + 2.2 * (p[1] - centre[1] + 0.06), 0.10, 0.90)

    if kept or mesh.full:
        mesh.card((BIRCH_CELLS, cell * HIGH), 2, place, aim, look, LEAVES_BELOW, number, lambda _: unit(tip - CROWN) + UP, 0.65)


def birch(full):
    mesh = Cards(full)
    rng = np.random.default_rng(SEED + 8)
    bends = [(0.0, 0.0, FOOT, 0.034), (0.012, -0.008, 0.30, 0.027), (-0.008, 0.012, 0.62, 0.019), (0.030, 0.020, 0.98, 0.006)]
    if full:
        bends = [(0.0, 0.0, FOOT, 0.046), (0.001, -0.001, 0.02, 0.036), (0.006, -0.004, 0.13, 0.031)] + bends[1:2] + [(0.004, 0.003, 0.46, 0.0225)] + bends[2:]
    trunk = [(np.array([x, y, z]), r) for x, z, y, r in bends]
    mesh.bark(trunk, 8 if full else 5, BIRCH_BARK, BIRCH_COLUMN, 1.25, lit=0.9)
    for k, (centre, reach, tall) in enumerate(SPRAYS):
        centre = np.array(centre)
        number = (k + 1.0) / (len(SPRAYS) + 1.0)
        root = np.array([0.004, LIMBS[k], 0.006])
        joint = centre * [0.76, 1.0, 0.76] + UP * tall * 0.35
        elbow = root + (joint - root) * [0.62, 0.42, 0.62]
        limb = [(root, 0.012), (elbow, 0.007), (joint, 0.002)] if full else [(root, 0.011), (joint, 0.001)]
        if full or k < 6:
            mesh.bark(limb, 4 if full else 3, BIRCH_BARK * 0.62, BIRCH_COLUMN, 1.25, wind=(0.0, 0.3), number=number, tip=not full, from_=0.45 + 0.05 * k)
        turn = rng.random() * TAU
        for i in range(12):
            kept = i < 6
            start = joint + rng.normal(0.0, 0.15, 3) * [reach, tall, reach] - UP * tall * (0.25 if kept else 0.5) * rng.random()
            angle = turn + (i + rng.uniform(-0.3, 0.3)) * TAU / 6
            warm = rng.uniform(-1.0, 1.0)
            tint = np.array([1.0 + 0.05 * warm, 1.0 - 0.05 * warm, 1.0 - 0.14 * warm])
            birch_card(mesh, kept, int(rng.integers(4)), start, angle, rng.uniform(-0.85, 0.55), reach * rng.uniform(1.50, 1.95), rng.uniform(-1.1, 1.1),
                       centre, number, tint, rng.uniform(0.44, 0.58))
    return mesh


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "forest"
    out.mkdir(parents=True, exist_ok=True)
    plain.glb(out / "trees_pc.glb", {"fir_full": fir(True), "fir_sparse": fir(False), "birch_full": birch(True), "birch_sparse": birch(False)})


if __name__ == "__main__":
    main()
