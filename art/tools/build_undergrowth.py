"""Build the grass tufts and the ferns beside the roads: plain meshes from a fixed seed, no texture.
Usage: blender --background --factory-startup --python build_undergrowth.py -- [out dir]
(Blender only for its numpy; the out dir defaults to art/forest.)

undergrowth.glb holds four meshes, one surface each: tuft and fern, and tuft_pc and fern_pc with more leaves.
A plant is 1 high (undergrowth.gd scales it), Y up, its foot in the origin. Its leaves go ROOT below it, because
the ground bends under a group of plants. The vertices are those of build_forest.py, for the same
foliage.gdshader, with two uses of their own:
UV    folds the plant into the ground, where the near tree takes the outline of the far one;
UV2.x the wind, up to WIND at the tips: a plant is low, and the shader counts in heights of it."""
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True  # no __pycache__ beside the tools
import build_forest as plain
from build_forest import SEED, TAU, UP, around

ROOT = -0.5
WIND = 6.0


class Plant(plain.Mesh):
    def leaf(self, spine, widths, tones, side, snow=0.55):
        """A leaf through the points of `spine`, the last one its tip, seen from both sides. The normals
        look up: a plant takes the light as the ground under it does."""
        lean = spine[-1] - spine[0]
        normal = UP + np.array([lean[0], 0.0, lean[2]]) * 0.35
        for turned in (1.0, -1.0):
            rows = []
            for point, width, tone in zip(spine, widths, tones):
                up = np.clip((point[1] - ROOT) / (1.0 - ROOT), 0.0, 1.0)
                corners = [0.0] if width == 0.0 else [-0.5, 0.5]
                rows.append([self.grown(point + side * width * at, normal, tone, up, snow) for at in corners])
            for low, high in zip(rows, rows[1:]):
                for tri in self.between(low, high):
                    self.face(*(tri if turned > 0.0 else tri[::-1]))

    @staticmethod
    def between(low, high):
        if len(low) == 1:
            return [(low[0], high[1], high[0])]
        if len(high) == 1:
            return [(low[0], low[1], high[0])]
        return [(low[0], low[1], high[1]), (low[0], high[1], high[0])]

    def grown(self, at, normal, tone, up, snow):
        i = self.vertex(at, normal, tone, 0.45, 0.0, snow * up, (0.35, ROOT - 0.05 - at[1]))
        self.rows[i][12] = WIND * up ** 1.5
        return i


def tuft(blades, bent, width):
    """`blades` of its own length each, the long ones upright in the middle, the short ones leaning out
    round them; the last `bent` of them have a knee and hang over."""
    rng = np.random.default_rng(SEED + 21)
    mesh = Plant()
    for i in range(blades):
        out_, lean = i / (blades - 1.0), rng.uniform(-0.08, 0.08)
        angle = (i * 0.382 + rng.uniform(-0.06, 0.06)) * TAU
        out, side = around(angle), around(angle + TAU / 4)
        length = 1.0 - 0.45 * out_ + (rng.uniform(-0.10, 0.10) if i else 0.0)
        reach = 0.15 + 0.60 * out_ + lean
        foot = out * (0.04 + 0.34 * out_)
        tone = rng.uniform(0.90, 1.10)
        tip = foot + out * reach + UP * length
        if i >= blades - bent:
            knee = foot + out * reach * 0.36 + UP * length * 0.66
            tip -= UP * length * 0.14
            mesh.leaf([foot + UP * ROOT, knee, tip], [0.0, width, 0.0], [0.32 * tone, 0.50 * tone, 0.62 * tone], side)
        else:
            mesh.leaf([foot + UP * ROOT, tip], [width * 1.3, 0.0], [0.34 * tone, 0.62 * tone], side)
    return mesh


def fern(fronds, barbs):
    """`fronds` that arch out of one root; `barbs` pairs of side leaves on each, or one broad leaf."""
    rng = np.random.default_rng(SEED + 22)
    mesh = Plant()
    for i in range(fronds):
        angle = (i + rng.uniform(-0.2, 0.2)) * TAU / fronds
        out, side = around(angle), around(angle + TAU / 4)
        reach, tall, tone = rng.uniform(0.95, 1.25), rng.uniform(0.75, 1.0), rng.uniform(0.88, 1.12)
        root = UP * ROOT + out * 0.03
        crest, tip = out * reach * 0.60 + UP * tall, out * reach * 1.20 + UP * tall * 0.50
        mesh.leaf([root, crest, tip], [0.0, 0.16 if barbs else 0.44, 0.0], [0.24 * tone, 0.50 * tone, 0.62 * tone], side)
        for k in range(barbs):
            along = k / barbs
            stem = crest * (0.72 + 0.28 * along) + (tip - crest) * 0.45 * along
            for way in (-1.0, 1.0):
                end = stem + side * way * (0.46 - 0.16 * along) + out * 0.24 - UP * 0.08
                mesh.leaf([stem, end], [0.26, 0.0], [0.46 * tone, 0.62 * tone], out)
    return mesh


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "forest"
    out.mkdir(parents=True, exist_ok=True)
    plain.glb(out / "undergrowth.glb", {"tuft": tuft(5, 2, 0.17), "fern": fern(6, 0), "tuft_pc": tuft(10, 9, 0.12), "fern_pc": fern(5, 2)})


if __name__ == "__main__":
    main()
