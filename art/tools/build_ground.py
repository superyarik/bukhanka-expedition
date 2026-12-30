"""Paint the maps of the ground material: seamless noise from a fixed seed, no third-party source.
Usage: blender --background --factory-startup --python build_ground.py -- [out dir]
(Blender only for its numpy; the out dir defaults to art/ground.)

ground_512.png (phones) and ground_1024.png (PC) hold the same picture, one thing per channel:
R patches: large blotches, a 97 m tile (features of about 24 m);
G damp: the main pattern, a 13 m tile (features of about 3 m), also the ragged edge of wet ground;
B grit: crumbs and small stones, a 1.7 m tile (clumps of up to 0.4 m, stones of 6 cm).
Every channel has the mean 0.5, so that the shader can vary the colour around what it was.
ground_normal_1024.png (PC) is the relief of the grit: R = -dh/du, G = -dh/dv as 0.5 + 0.5 * n."""
from pathlib import Path
import struct
import sys
import zlib

import numpy as np

SEED = 452281
SPREAD = 0.17   # standard deviation of a channel, in shares of white
STONES = 28     # places for a stone across the grit tile
STONY = 0.45    # of the places that have one
RELIEF = 0.9    # how steep the flank of a stone is in the normal map


def waves(rng, size, low, high):
    """Periodic noise: white noise with only the frequencies of low..high cycles per tile."""
    f = np.fft.fftfreq(size) * size
    radius = np.hypot(f[None, :], f[:, None])
    gain = np.where(radius > 0, (1.0 + (radius / low) ** 4) ** -0.5 / np.maximum(radius, low), 0.0)
    gain *= np.exp(-(radius / high) ** 4)
    # Drawn at one fixed size, so that both sizes get the same waves.
    spectrum = np.fft.fft2(rng.standard_normal((512, 512)))
    keep = np.r_[0:256, -256:0]
    full = np.zeros((size, size), complex)
    full[np.ix_(keep, keep)] = spectrum[np.ix_(keep, keep)]
    out = np.fft.ifft2(full * gain).real
    return out / out.std()


def stones(rng, size):
    """A periodic field of rounded stones: (height 0..1, shade of each stone -1..1)."""
    jitter = rng.random((STONES, STONES, 2))
    reach = 0.25 + 0.55 * rng.random((STONES, STONES)) ** 2
    reach[rng.random((STONES, STONES)) > STONY] = 1e-3 # bare soil
    shade = rng.random((STONES, STONES)) * 2.0 - 1.0
    at = (np.arange(size) + 0.5) / size * STONES
    x, y = np.meshgrid(at, at)
    height = np.zeros((size, size))
    tone = np.zeros((size, size))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            col = (np.floor(x).astype(int) + dx) % STONES
            row = (np.floor(y).astype(int) + dy) % STONES
            px = np.floor(x) + dx + jitter[row, col, 0]
            py = np.floor(y) + dy + jitter[row, col, 1]
            dome = 1.0 - ((x - px) ** 2 + (y - py) ** 2) / reach[row, col] ** 2
            dome = np.sqrt(np.clip(dome, 0.0, None))
            top = dome > height
            height = np.where(top, dome, height)
            tone = np.where(top, shade[row, col], tone)
    return height, tone


def level(field):
    """Mean 0.5 and the same spread for every channel, to bytes."""
    field = (field - field.mean()) / field.std()
    out = field * SPREAD * 255.0
    shift = 127.5
    for _ in range(8):  # clipping and rounding move the mean: put it back
        bytes_ = np.clip(np.floor(out + shift + 0.5), 0, 255)
        shift -= bytes_.mean() - 127.5
    return bytes_.astype(np.uint8)


def paint(size):
    """(RGB maps, RGB normal map) of one size."""
    rng = np.random.default_rng(SEED)
    patches = waves(rng, size, 4.0, 48.0)
    damp = waves(rng, size, 4.0, 64.0)
    clumps = waves(rng, size, 5.0, 24.0)
    crumbs = waves(rng, size, 90.0, 180.0)
    height, tone = stones(rng, size)
    stone = height > 0
    grit = clumps * 0.6 + crumbs * 0.45 + np.where(stone, tone * 1.5 + height * 0.8, 0.0)
    maps = np.dstack([level(patches), level(damp), level(grit)])
    relief = (height + clumps * 0.2 + crumbs * 0.08) * RELIEF * size / STONES / 2.0
    nx = -(np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * 0.5
    ny = -(np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * 0.5
    length = np.sqrt(nx * nx + ny * ny + 1.0)
    normal = np.dstack([nx / length, ny / length, 1.0 / length])
    return maps, np.floor(normal * 127.5 + 127.5 + 0.5).astype(np.uint8)


def png(path, image):
    """An 8-bit RGB PNG with nothing in it that changes from run to run."""
    height, width, _ = image.shape
    rows = b"".join(b"\0" + image[y].tobytes() for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    head = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))
    print("wrote", path.name, image.reshape(-1, 3).mean(0).round(2), image.reshape(-1, 3).std(0).round(2))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(args[0]) if args else Path(__file__).resolve().parent.parent / "ground"
    out.mkdir(parents=True, exist_ok=True)
    png(out / "ground_512.png", paint(512)[0])
    maps, normal = paint(1024)
    png(out / "ground_1024.png", maps)
    png(out / "ground_normal_1024.png", normal)


main()
