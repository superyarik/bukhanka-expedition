"""Paint the atlas of the trees of a PC: branches and bark from a fixed seed, no third-party source.
Usage: blender --background --factory-startup --python build_foliage.py -- [out dir]
(Blender only for its numpy; the out dir defaults to art/forest.)

foliage_1024.png, colour and alpha. Two columns of bark on the left, 160 wide: birch, fir. Of each the
middle 128 go once round a trunk and repeat on both sides, so that no mipmap shows a seam; the foot of
the trunk is at the bottom. To the right eight cells of 352x256, a branch in each with its root on the
left: four of fir in the left column, four of birch in the right one. build_forest_pc.py lays the cards on them.
The numbers are tones, not colours to be decoded: 0.5 is the tone of the vertex, and every branch and
bark has that mean, so that the far levels of a tree, which have no picture, match it.
The colour runs on past the edges of the shapes, or dark or light fringes would show at a distance."""
from pathlib import Path
import struct
import sys
import zlib

import numpy as np

SEED = 452281
SIZE = 1024
FINE = 4                 # drawn this many times larger, then averaged: the alpha gets soft edges
BARK, MARGIN = 160, 16
WIDE, HIGH = 352, 256    # of a cell
TAU = 2.0 * np.pi


class Cell:
    """One branch. Places are in pixels of the atlas; later shapes lie over earlier ones."""

    def __init__(self):
        self.rgb = np.zeros((HIGH * FINE, WIDE * FINE, 3), np.float32)
        self.alpha = np.zeros((HIGH * FINE, WIDE * FINE), np.float32)

    def box(self, points, room):
        low = np.floor((np.min(points, 0) - room) * FINE).astype(int)
        high = np.ceil((np.max(points, 0) + room) * FINE).astype(int) + 1
        x0, y0 = np.maximum(low, 0)
        x1, y1 = min(high[0], WIDE * FINE), min(high[1], HIGH * FINE)
        y, x = np.mgrid[y0:y1, x0:x1]
        return (slice(y0, y1), slice(x0, x1)), (x + 0.5) / FINE, (y + 0.5) / FINE

    def put(self, where, mask, tone):
        self.rgb[where] = np.where(mask[..., None], tone, self.rgb[where])
        self.alpha[where] = np.maximum(self.alpha[where], mask)

    def stroke(self, a, b, r0, r1, tone0, tone1, round_=0.25):
        """A needle or a piece of a twig: from a to b, its half width going from r0 to r1."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        where, x, y = self.box([a, b], max(r0, r1))
        d = b - a
        long = max(d.dot(d), 1e-6)
        t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / long, 0.0, 1.0)
        off = np.hypot(x - a[0] - d[0] * t, y - a[1] - d[1] * t)
        side = ((x - a[0]) * d[1] - (y - a[1]) * d[0]) / np.sqrt(long)
        reach = r0 + (r1 - r0) * t
        tone = np.asarray(tone0)[None, None] + (np.asarray(tone1) - np.asarray(tone0))[None, None] * t[..., None]
        self.put(where, off <= reach, tone * (1.0 + round_ * np.clip(side / np.maximum(reach, 0.3), -1.0, 1.0))[..., None])

    def leaf(self, root, angle, long, wide, tone):
        """A leaf of a birch: widest at a third, pointed, with a rib and a darker half."""
        out = np.array([np.cos(angle), np.sin(angle)])
        where, x, y = self.box([root, root + out * long], wide)
        s = ((x - root[0]) * out[0] + (y - root[1]) * out[1]) / long
        t = (-(x - root[0]) * out[1] + (y - root[1]) * out[0]) / wide
        inside = np.clip(s, 0.0, 1.0)
        shape = np.where(inside < 0.34, np.sin(np.minimum(inside / 0.34, 1.0) * TAU / 4) ** 0.7, np.clip(1.0 - (inside - 0.34) / 0.66, 0.0, 1.0) ** 0.8)
        shape = shape * (0.94 + 0.06 * np.sin(inside * 40.0))  # the teeth of its edge
        mask = (s >= 0.0) & (s <= 1.0) & (np.abs(t) <= shape)
        veins = 1.0 - 0.10 * (np.abs(np.sin((s - np.abs(t) * 0.35) * 22.0)) > 0.93)
        light = np.where(t > 0.0, 1.06, 0.88) * veins * (1.0 - 0.22 * np.clip(np.abs(t) / np.maximum(shape, 0.05), 0, 1) ** 3)
        light = np.where(np.abs(t) < 0.07, 1.2, light)
        self.put(where, mask, np.asarray(tone)[None, None] * light[..., None])

    def finish(self):
        """RGBA of the size of the atlas, mean tone 0.5, the colour spread over all of the cell."""
        cover = self.alpha.reshape(HIGH, FINE, WIDE, FINE).mean((1, 3))
        rgb = (self.rgb * self.alpha[..., None]).reshape(HIGH, FINE, WIDE, FINE, 3).mean((1, 3))
        rgb /= np.maximum(cover, 1e-6)[..., None]
        solid = cover > 0.5
        rgb *= 0.5 / rgb[solid].mean(0)  # every channel: the tint of the tree gives the hue
        rgb = np.where(cover[..., None] > 0.3, rgb, spread(rgb, cover))
        return np.dstack([rgb, cover])


def spread(rgb, cover):
    """The colour of the shapes everywhere: where there is none, from ever coarser means."""
    if min(cover.shape) <= 4 or cover.min() > 0.0:
        mean = (rgb * cover[..., None]).sum((0, 1)) / cover.sum()
        return np.where(cover[..., None] > 0.02, rgb, mean)
    h, w = (cover.shape[0] + 1) // 2 * 2, (cover.shape[1] + 1) // 2 * 2
    c = np.pad(cover, ((0, h - cover.shape[0]), (0, w - cover.shape[1])))
    p = np.pad(rgb * cover[..., None], ((0, h - cover.shape[0]), (0, w - cover.shape[1]), (0, 0)))
    small = c.reshape(h // 2, 2, w // 2, 2).mean((1, 3))
    colour = p.reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3)) / np.maximum(small, 1e-6)[..., None]
    wide = spread(colour, small).repeat(2, 0).repeat(2, 1)[:cover.shape[0], :cover.shape[1]]
    keep = np.clip(cover * 4.0, 0.0, 1.0)[..., None]
    return rgb * keep + wide * (1.0 - keep)


# ---------------------------------------------------------------- branches

def way(angle):
    return np.array([np.cos(angle), np.sin(angle)])


def path(start, angle, long, bend, steps=8):
    """Points and directions along a twig that turns by `bend` from its root to its tip."""
    at, points, angles = np.asarray(start, float), [], []
    for k in range(steps + 1):
        turned = angle + bend * k / steps
        points.append(at.copy())
        angles.append(turned)
        at = at + way(turned) * long / steps
    return points, angles


def along(points, angles, t):
    k = min(int(t * (len(points) - 1)), len(points) - 2)
    f = t * (len(points) - 1) - k
    return points[k] + (points[k + 1] - points[k]) * f, angles[k] + (angles[k + 1] - angles[k]) * f


WOOD = np.array([0.40, 0.31, 0.22])


def needles(cell, rng, start, angle, long, bend, shade, tip_light=1.0):
    """A twig of a fir with its needles: the last ones are this year's, lighter and yellower."""
    points, angles = path(start, angle, long, bend)
    for a, b in zip(points, points[1:]):
        cell.stroke(a, b, 1.5, 1.3, WOOD * shade, WOOD * shade)
    count = max(int(long / 2.7), 3)
    for i in range(count):
        t = (i + rng.random() * 0.6) / count
        at, turned = along(points, angles, t)
        young = np.clip((t - 0.55) / 0.45, 0.0, 1.0) * tip_light
        size = 12.5 * (0.72 + 0.28 * min(1.0, t * 5.0)) * (1.0 - 0.35 * max(0.0, t - 0.8) / 0.2) * rng.uniform(0.85, 1.12)
        tone = np.array([0.40 + 0.12 * young, 0.44 + 0.12 * young, 0.40 + 0.02 * young]) * shade * rng.uniform(0.82, 1.18)
        for side in (-1.0, 1.0):
            open_ = side * rng.uniform(0.70, 1.02) * (1.0 - 0.45 * t)
            cell.stroke(at, at + way(turned + open_) * size, 1.75, 0.85, tone * 0.74, tone * 1.14)
        if i % 2 == 0:  # the ones that lie on top of the twig
            cell.stroke(at, at + way(turned + rng.uniform(-0.3, 0.3)) * size * 0.75, 1.5, 0.7, tone * 0.95, tone * 1.4)


def fir(rng, reach, open_, gap, forked):
    """A bough from above: a stem, twigs to both sides that get shorter to the tip, needles on all."""
    cell = Cell()
    stem, angles = path((7.0, 128.0), rng.uniform(-0.05, 0.05), 318.0, rng.uniform(-0.10, 0.10), 12)
    twigs = []
    t, side = 0.035, 1.0
    while t < 0.95:
        at, turned = along(stem, angles, t)
        long = reach * (1.0 - t) ** 0.68 * min(1.0, 0.62 + t * 2.4) * rng.uniform(0.82, 1.08) + 12.0
        lean = open_ * (1.0 - 0.38 * t) * rng.uniform(0.92, 1.08)
        # Not over the edge of the cell.
        room = (HIGH / 2 - 8 - 11) - side * (at[1] - 128.0)
        long = min(long, room / np.sin(lean))
        twigs.append((at, turned + side * lean, long, -side * 0.30, t, side))
        side = -side
        t += gap * rng.uniform(0.8, 1.2) * 0.5
    # From the root to the tip and the forks below: what is nearer to the tip lies on top.
    for at, angle, long, bend, t, side in twigs:
        points, turned = path(at, angle, long, bend)
        if long > 44.0:
            for k, f in enumerate(np.arange(0.26, 0.86, forked / long)):
                fork, way_ = along(points, turned, f)
                turn = 1.0 if k % 2 else -1.0
                needles(cell, rng, fork, way_ + turn * 0.72, long * 0.40 * (1.0 - f * 0.55), -turn * 0.2, 0.80 + 0.12 * f)
        needles(cell, rng, at, angle, long, bend, 0.86 + 0.16 * min(1.0, long / 90.0))
    for a, b in zip(stem, stem[1:]):
        cell.stroke(a, b, 2.9 - 1.5 * (a[0] / WIDE), 2.7 - 1.5 * (a[0] / WIDE), WOOD, WOOD)
    needles(cell, rng, stem[3], angles[3], 318.0 * 0.75, angles[-1] - angles[3], 1.0)
    return cell.finish()


def birch(rng, twigs, leaves, spread_, size):
    """A hanging spray: thin twigs with leaves to both sides, yellow, some still green, some brown."""
    cell = Cell()
    stem, angles = path((6.0, 128.0), rng.uniform(-0.08, 0.08), 300.0, rng.uniform(-0.12, 0.12), 12)
    dark = np.array([0.26, 0.19, 0.15])
    for a, b in zip(stem, stem[1:]):
        cell.stroke(a, b, 2.2, 1.6, dark, dark)
    places = []
    for k in range(twigs):
        t = 0.05 + 0.80 * k / max(twigs - 1, 1)
        at, turned = along(stem, angles, t)
        side = 1.0 if k % 2 else -1.0
        angle = turned + side * spread_ * rng.uniform(0.75, 1.15) * (1.0 - 0.35 * t)
        long = min(rng.uniform(115.0, 165.0) * (1.0 - 0.45 * t), (HIGH / 2 - 30) / abs(np.sin(angle)), WIDE - 34 - at[0])
        points, turns = path(at, angle, long, -side * rng.uniform(0.25, 0.6))
        for a, b in zip(points, points[1:]):
            cell.stroke(a, b, 1.5, 1.2, dark, dark)
        places += [(points, turns, f) for f in (np.arange(leaves) + 0.6) / leaves]
    places += [(stem, angles, f) for f in np.arange(0.12, 1.0, 0.07)]
    rng.shuffle(places)
    for k, (points, turns, f) in enumerate(places):
        at, turned = along(points, turns, min(f, 0.999))
        side = 1.0 if k % 2 else -1.0
        angle = turned + side * rng.uniform(0.35, 1.05) * (1.0 if f < 0.95 else 0.2)
        long = size * rng.uniform(0.78, 1.18)
        petiole = at + way(angle) * 3.5
        tip = petiole + way(angle) * long
        if not (9 < tip[0] < WIDE - 9 and 11 < tip[1] < HIGH - 11 and 14 < petiole[1] < HIGH - 14):
            continue
        cell.stroke(at, petiole, 0.9, 0.9, dark, dark)
        warm = rng.normal(0.0, 0.5)  # below 0 still green, above 0 turning brown
        tone = np.array([0.52 + 0.06 * warm, 0.50 - 0.03 * warm, 0.42 - 0.06 * warm - 0.05 * abs(warm)]) * rng.uniform(0.74, 1.22)
        cell.leaf(petiole, angle, long, long * 0.36, tone)
    return cell.finish()


# ---------------------------------------------------------------- bark

def waves(rng, shape, stretch, low):
    """Noise that repeats on all sides; `stretch` > 1 draws it out along the trunk."""
    f = np.fft.fftfreq(shape[0]) * shape[0] * (stretch * shape[1] / shape[0])
    g = np.fft.fftfreq(shape[1]) * shape[1]
    radius = np.hypot(f[:, None], g[None, :])
    gain = (1.0 + (radius / low) ** 4) ** -0.6
    gain[0, 0] = 0.0
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal(shape)) * gain).real
    return out / out.std()


def plates(rng, shape, across, along_):
    """Cells round scattered points, on a trunk that closes: (depth of the cracks 0..1, a tone for each cell)."""
    jitter, tones = rng.random((along_, across, 2)) * 0.8 + 0.1, rng.random((along_, across))
    y, x = np.mgrid[0:shape[0], 0:shape[1]]
    y, x = (y + 0.5) / shape[0] * along_, (x + 0.5) / shape[1] * across
    best, second, tone = np.full(shape, 9.0), np.full(shape, 9.0), np.zeros(shape)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            row, col = np.floor(y).astype(int) + dy, np.floor(x).astype(int) + dx
            px, py = col + jitter[row % along_, col % across, 0], row + jitter[row % along_, col % across, 1]
            d = np.hypot(x - px, y - py)
            closer = d < best
            second = np.where(closer, best, np.minimum(second, d))
            tone = np.where(closer, tones[row % along_, col % across], tone)
            best = np.minimum(best, d)
    return 1.0 - np.clip((second - best) / 0.28, 0.0, 1.0), tone


def fir_bark(rng):
    """Small flakes, grey and rusty, longer than wide, in no order."""
    shape = (SIZE, BARK - 2 * MARGIN)
    cracks, tone = plates(rng, shape, 17, 92)
    small, flake = plates(rng, shape, 27, 190)
    grain, large = waves(rng, shape, 2.5, 12.0), waves(rng, shape, 5.0, 4.0)
    light = 1.0 + (tone - 0.5) * 0.34 + (flake - 0.5) * 0.22 + grain * 0.12 + large * 0.10 - cracks * np.clip(0.26 + large * 0.22, 0.0, 0.55) - small * 0.10
    rust = np.clip(tone * 0.8 - 0.2 + large * 0.25, 0.0, 1.0)[..., None]
    return light[..., None] * (1.0 + rust * np.array([0.14, 0.0, -0.10]))


def birch_bark(rng):
    shape = (SIZE, BARK - 2 * MARGIN)
    y, x = np.mgrid[0:shape[0], 0:shape[1]].astype(float)
    ink = np.zeros(shape)

    def dash(cy, cx, half, tall, bow=0.0):
        dx = (x - cx + shape[1] / 2) % shape[1] - shape[1] / 2
        t = np.clip(np.abs(dx) / half, 0.0, 1.0)
        dy = y - cy - bow * (1.0 - t * t)
        edge = tall * np.sqrt(1.0 - t * t) + ragged * 1.2
        return np.clip((edge - np.abs(dy)) / 1.2 + 0.5, 0.0, 1.0) * (t < 1.0)

    ragged = waves(rng, shape, 0.6, 14.0)
    for _ in range(170):  # the thin dashes that a birch breathes through
        ink = np.maximum(ink, dash(rng.uniform(0, SIZE), rng.uniform(0, shape[1]), rng.uniform(5, 24), rng.uniform(0.6, 1.9)) * rng.uniform(0.45, 0.95))
    for k in range(15):  # the black scars, more of them to the foot
        cy = SIZE * (0.06 + 0.90 * ((k + rng.uniform(0.0, 1.0)) / 15) ** 0.75)
        ink = np.maximum(ink, dash(cy, rng.uniform(0, shape[1]), rng.uniform(9, 36), rng.uniform(2.5, 9), -rng.uniform(0, 13)))
    # The rough foot: the black runs up between the last of the white.
    rough = waves(rng, shape, 5.0, 9.0) + ragged * 0.5
    foot = np.clip((y / SIZE - 0.84) / 0.12, 0.0, 1.0)
    ink = np.maximum(ink, np.clip((rough + foot * 3.2 - 2.0) * 1.6, 0.0, 0.9))
    paper = 1.0 + waves(rng, shape, 0.25, 5.0) * 0.045 + ragged * 0.02
    warm = np.clip(waves(rng, shape, 0.4, 4.0) * 0.5, 0.0, 1.0)[..., None]
    white = paper[..., None] * (1.0 + warm * np.array([0.02, -0.03, -0.12]))
    return white * (1.0 - ink[..., None]) + np.array([0.15, 0.135, 0.13]) * ink[..., None]


def column(bark):
    bark = bark * 0.5 / bark.mean()
    return np.dstack([np.concatenate([bark[:, -MARGIN:], bark, bark[:, :MARGIN]], 1), np.ones((SIZE, BARK))])


# ---------------------------------------------------------------- file

def png(path_, image):
    """An 8-bit RGBA PNG with nothing in it that changes from run to run."""
    height, width, _ = image.shape
    rows = b"".join(b"\0" + image[y].tobytes() for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    head = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path_.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))
    print("wrote", path_.name, path_.stat().st_size, "bytes")


def paint():
    rng = np.random.default_rng(SEED)
    atlas = np.zeros((SIZE, SIZE, 4))
    atlas[:, 0:BARK] = column(birch_bark(rng))
    atlas[:, BARK:BARK * 2] = column(fir_bark(rng))
    branches = [fir(rng, 168.0, 1.08, 0.112, 26.0), fir(rng, 152.0, 1.00, 0.126, 30.0), fir(rng, 176.0, 0.92, 0.140, 26.0), fir(rng, 120.0, 0.92, 0.130, 30.0),
                birch(rng, 11, 6, 1.00, 33.0), birch(rng, 12, 5, 0.92, 32.0), birch(rng, 10, 6, 0.86, 35.0), birch(rng, 9, 5, 0.70, 33.0)]
    for k, cell in enumerate(branches):
        x, y = BARK * 2 + (k // 4) * WIDE, (k % 4) * HIGH
        atlas[y:y + HIGH, x:x + WIDE] = cell
        print("%s %d: %.0f %% of its cell" % ("birch" if k // 4 else "fir", k % 4, (cell[..., 3] > 0.45).mean() * 100))
    return np.clip(np.floor(atlas * 255.0 + 0.5), 0, 255).astype(np.uint8)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "forest"
    out.mkdir(parents=True, exist_ok=True)
    png(out / "foliage_1024.png", paint())


main()
