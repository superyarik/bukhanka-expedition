"""Build the light models of the van out of the owner's detailed one. The source is not in the repository:
its path is an argument, and nothing of it but the shape gets into the result (no names, extras, textures).
Usage: blender --background --factory-startup --python build_van.py -- wheel --lod1 <glb> --out art/van_wheel.glb
(Blender only for its numpy.)

wheel   One mesh for all wheels, the axle on X, two surfaces: `rubber` and `rim`, which takes the paint of
        the rims. The outline of the tyre, the disc with its slots, the hub and its cap are the rings of the
        front wheel of the source, laid again with fewer sides. What the source has only in its textures is
        modelled: the tread and the five nuts. The game turns no wheel round, so both sides are outer sides,
        and the inner hub reaches over the end of the axle beam (axle_art.gd). What must stay dark under
        every paint is `rubber`: the cap of the hub and a plate behind the slots."""
from pathlib import Path
import argparse
import json
import struct
import sys

import numpy as np

RADIUS = 0.36  # of the wheel in the physics; the source has 0.369
FRONT_WHEEL = "Wheel_FL"
HUB_END = 0.150  # from the middle of the wheel: the beam ends at 0.14, a thruster sits at 0.165
CREASE = np.cos(np.radians(35.0))  # bands of a lathe that meet at more than this keep a hard edge

SIDES = 32  # of the tyre
HUB_SIDES = 15  # three to a nut
GROOVE = 0.015  # depth of the tread
SHOULDER = 0.092  # half the width of the floor of the tread
LUGS = 26  # on each half of the tread, the halves half a step apart
# A lug: [out from the middle, radius, half its width in degrees, how far it is swept in degrees]
LUG_INNER = (-0.010, RADIUS, 2.6, -1.5)
LUG_OUTER = (0.093, RADIUS - 0.003, 3.7, 2.5)
LUG_FOOT = (0.1005, 0.312, 3.2, 3.0)
NUTS, NUT_CIRCLE, NUT_RADIUS, NUT_FROM, NUT_TO = 5, 0.076, 0.0135, 0.084, 0.107
PLATE = 0.185  # radius of the dark plate behind the slots: under the bed of the tyre

# As in the former wheel: seen from both sides, no texture, so that no shader is new.
MATERIALS = {
    "rubber": ([0.016, 0.017, 0.016, 1.0], 0.0, 0.80),
    "rim": ([0.230, 0.240, 0.220, 1.0], 0.58, 0.49),
}


# ---------------------------------------------------------------- reading the source

class Source:
    def __init__(self, path):
        data = Path(path).read_bytes()
        length, = struct.unpack_from("<I", data, 12)
        self.head = json.loads(data[20:20 + length])
        self.blob = data[28 + length:]

    def array(self, index):
        entry = self.head["accessors"][index]
        view = self.head["bufferViews"][entry["bufferView"]]
        kind = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[entry["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[entry["type"]]
        assert view.get("byteStride", np.dtype(kind).itemsize * width) == np.dtype(kind).itemsize * width
        start = view.get("byteOffset", 0) + entry.get("byteOffset", 0)
        return np.frombuffer(self.blob, kind, entry["count"] * width, start).reshape(-1, width)

    def triangles(self, name):
        """The corners (n, 3, 3) of a node in its own coordinates, and where the node stands."""
        node = next(n for n in self.head["nodes"] if n.get("name") == name)
        parts = [self.array(p["attributes"]["POSITION"])[self.array(p["indices"]).ravel()]
                 for p in self.head["meshes"][node["mesh"]]["primitives"]]
        return np.concatenate(parts).reshape(-1, 3, 3).astype(float), np.array(node.get("translation", [0.0, 0.0, 0.0]))


def loose(corners):
    """The parts of a mesh that touch nowhere."""
    _, place = np.unique(np.round(corners.reshape(-1, 3), 5), axis=0, return_inverse=True)
    place = place.reshape(-1, 3)
    label = np.arange(place.max() + 1)
    while True:
        low = label[place].min(1)
        fresh = label.copy()
        np.minimum.at(fresh, place.ravel(), np.repeat(low, 3))
        if (fresh == label).all():
            break
        label = fresh
    return [corners[label[place[:, 0]] == one] for one in np.unique(label[place[:, 0]])]


def polar(corners):
    """(out along the axle, distance from it, angle round it in degrees) of every corner."""
    return np.stack([corners[..., 0], np.hypot(corners[..., 1], corners[..., 2]),
                     np.degrees(np.arctan2(corners[..., 2], corners[..., 1]))], -1)


def rings(part):
    """The circles that a turned part is made of, (out, radius) each, the widest first."""
    flat = np.unique(np.round(polar(part).reshape(-1, 3)[:, :2], 3), axis=0)
    kept = []
    for ring in flat[np.lexsort((flat[:, 0], -flat[:, 1]))]:
        if all(np.abs(ring - other).max() > 0.0021 for other in kept):
            kept.append(ring)
    return np.array(kept)


def slots(part):
    """How many windows the disc has and half their width in degrees at their outer and inner edge."""
    seen = {}
    for face in part:
        spots = [tuple(np.round(p, 5)) for p in face]
        for a, b in zip(spots, spots[1:] + spots[:1]):
            seen.setdefault(frozenset((a, b)), []).append((a, b))
    outer, inner = [], []
    for edge in (pairs[0] for pairs in seen.values() if len(pairs) == 1):
        low, high = sorted(polar(np.array(edge)), key=lambda p: p[1])
        if high[1] - low[1] > 0.015:  # a side of a window
            outer.append(high[2] % 360.0)
            inner.append(low[2] % 360.0)
    count = len(outer) // 2
    step = 360.0 / count
    middle = np.degrees(np.angle(np.exp(1j * np.radians(np.array(outer) * count)).mean())) / count
    away = [np.abs((np.array(side) - middle + step / 2) % step - step / 2).mean() for side in (outer, inner)]
    return count, away[0], away[1]


# ---------------------------------------------------------------- building

class Mesh:
    def __init__(self):
        self.points, self.normals, self.index = [], [], []

    def face(self, points, normals):
        """A flat face through three or four points, seen from the side its normals look to."""
        points, normals = np.array(points, float), np.array(normals, float)
        order = [(0, 1, 2), (0, 2, 3)][:len(points) - 2]
        across = np.cross(points[1] - points[0], points[2] - points[0])
        first = len(self.points)
        self.points += list(points)
        self.normals += list(normals / np.linalg.norm(normals, axis=1, keepdims=True))
        for a, b, c in order:
            self.index += [first + a, first + b, first + c] if across.dot(normals.sum(0)) > 0.0 else [first + a, first + c, first + b]

    def flat(self, points, way):
        points = np.array(points, float)
        normal = np.cross(points[1] - points[0], points[2] - points[0]) + np.cross(points[2] - points[0], points[-1] - points[0])
        self.face(points, [normal if normal.dot(way) > 0.0 else -normal] * len(points))

    def lathe(self, profile, angles, gaps=None):
        """Turns `profile`, (out, radius) each, round the axle; `angles` holds the degrees of the corners of
        every ring. `gaps(band, side)` leaves a face out. The outside is on the left of the way along the
        profile."""
        profile = np.array(profile, float)
        way = np.diff(profile, axis=0)
        outward = np.stack([-way[:, 1], way[:, 0]], 1)
        outward /= np.linalg.norm(outward, axis=1, keepdims=True)
        sides = len(angles[0])
        for band in range(len(way)):
            ends = []
            for ring, other in ((band, band - 1), (band + 1, band + 1)):
                normal = outward[band]
                if 0 <= other < len(way) and normal.dot(outward[other]) > CREASE:
                    normal = normal + outward[other]
                ends.append((profile[ring], normal, angles[ring]))
            for side in range(sides):
                if gaps and gaps(band, side):
                    continue
                corners = [(ends[0], side), (ends[0], side + 1), (ends[1], side + 1), (ends[1], side)]
                points, normals = [], []
                for (at, normal, turn), k in corners:
                    angle = turn[k % sides] + 360.0 * (k // sides)
                    points.append(spot(at[0], at[1], angle))
                    normals.append(spot(normal[0], normal[1], angle))
                self.face(points, normals)

    def disc(self, out, radius, angles, way):
        ring = [spot(out, radius, angle) for angle in angles]
        for i in range(1, len(ring) - 1):
            self.face([ring[0], ring[i], ring[i + 1]], [[way, 0.0, 0.0]] * 3)

    def on_both_sides(self):
        """The same once more on the other side of the wheel."""
        count = len(self.points)
        self.points += [p * [-1.0, 1.0, 1.0] for p in self.points]
        self.normals += [n * [-1.0, 1.0, 1.0] for n in self.normals]
        for a, b, c in np.array(self.index).reshape(-1, 3):
            self.index += [count + a, count + c, count + b]
        return self

    def add(self, other):
        count = len(self.points)
        self.points += other.points
        self.normals += other.normals
        self.index += [count + i for i in other.index]
        return self

    def welded(self):
        """Every vertex once: position, normal, texture place."""
        points, normals = np.array(self.points), np.array(self.normals)
        # No texture lies on it; the engine still wants a place on one that changes in every direction.
        place = points[:, 1:] + points[:, :1] * [0.37, 0.53] + 0.5
        rows = np.round(np.concatenate([points, normals, place], 1), 6) + 0.0
        rows, back = np.unique(rows, axis=0, return_inverse=True)
        return rows, back.ravel()[np.array(self.index)]


def spot(out, radius, degrees):
    angle = np.radians(degrees)
    return np.array([out, radius * np.cos(angle), radius * np.sin(angle)])


def even(sides, turn=0.0):
    return turn + np.arange(sides) * 360.0 / sides


def tyre(outline):
    """The carcass through the rings of the source, and the lugs on it."""
    bead = outline[-1]
    belly = outline[(outline[:, 1] < 0.32) & (outline[:, 1] > bead[1] + 0.01)].mean(0)
    half = [(SHOULDER, RADIUS - GROOVE), belly, bead]
    mesh = Mesh()
    mesh.lathe([(-out, radius) for out, radius in half[::-1]] + half, [even(SIDES)] * 6)
    lug = Mesh()
    for k in range(LUGS):
        for side in (1.0, -1.0):
            middle = (k + (0.0 if side > 0.0 else 0.5)) * 360.0 / LUGS
            rows = [[spot(side * out, radius, middle + swept + way * wide) for way in (-1.0, 1.0)]
                    for out, radius, wide, swept in (LUG_INNER, LUG_OUTER, LUG_FOOT)]
            floor = [spot(side * LUG_INNER[0], RADIUS - GROOVE - 0.003, middle + LUG_INNER[3] + way * LUG_INNER[2]) for way in (-1.0, 1.0)]
            up = [p * [0.0, 1.0, 1.0] for p in (rows[0][0], rows[0][1], rows[1][1], rows[1][0])]
            lug.face([rows[0][0], rows[0][1], rows[1][1], rows[1][0]], up)
            lug.flat([rows[1][0], rows[1][1], rows[2][1], rows[2][0]], [side, 0.0, 0.0])
            lug.flat([floor[0], floor[1], rows[0][1], rows[0][0]], [-side, 0.0, 0.0])
            for i, way in enumerate((-1.0, 1.0)):
                lug.flat([floor[i], rows[0][i], rows[1][i], rows[2][i]], way * (rows[0][1] - rows[0][0]))
    return mesh.add(lug)


def disc(outline, windows):
    """The disc from the lip of the rim to the hub, with its windows."""
    count, outer, inner = windows
    step = 360.0 / count
    outline = np.delete(outline[outline[:, 1] > 0.08], 1, 0)  # without the fold in the lip, which hides in the tyre
    window = int(np.argmax((outline[:-1, 1] < 0.17) & (outline[1:, 1] > 0.12)))  # the band of the windows
    angles = []
    for ring in range(len(outline)):
        wide = outer if ring <= window else inner
        angles.append(np.concatenate([[k * step - wide, k * step + wide, (k + 0.5) * step] for k in range(count)]))
    mesh = Mesh()
    mesh.lathe(outline, angles, lambda band, side: band == window and side % 3 == 0)
    return mesh


def hub(outline):
    """The hub with its nuts, grown to HUB_END beyond its flange, and the cap that closes it."""
    outline = outline[outline[:, 1] > 0.035]
    outline = outline[np.argsort(outline[:, 0])]
    outline[outline[:, 0] > 0.11, 0] += HUB_END - outline[-1, 0]
    angles = even(HUB_SIDES, 180.0 / HUB_SIDES)
    mesh = Mesh()
    mesh.lathe(outline, [angles] * len(outline))
    for k in range(NUTS):
        centre = spot(0.0, NUT_CIRCLE, k * 360.0 / NUTS)
        ring = [centre + spot(0.0, NUT_RADIUS, k * 360.0 / NUTS + 60.0 * i) for i in range(6)]
        low, high = np.array([NUT_FROM, 0.0, 0.0]), np.array([NUT_TO, 0.0, 0.0])
        for a, b in zip(ring, ring[1:] + ring[:1]):
            mesh.flat([a + low, b + low, b + high, a + high], a + b - 2.0 * centre)
        for i in range(1, 5):
            mesh.face([ring[0] + high, ring[i] + high, ring[i + 1] + high], [[1.0, 0.0, 0.0]] * 3)
    cap = Mesh()
    cap.disc(outline[-1, 0], outline[-1, 1], angles, 1.0)
    return mesh, cap


def wheel(source):
    corners, at = source.triangles(FRONT_WHEEL)
    corners = corners * [np.sign(at[0]), 1.0, 1.0]  # the outer side to +X
    corners[..., 1:] *= RADIUS / polar(corners)[..., 1].max()
    parts = loose(corners)
    reach = [polar(part)[..., 1].max() for part in parts]
    # How far each part reaches from the axle. 0.36: the tyre. 0.20..0.25: the disc with its slots, up to its
    # lip in the bead (and the barrel of the rim, on the inner side). 0.14 and 0.077: the brake behind it.
    # 0.08..0.10: the flange of the hub. 0.03: the cap of the hub.
    carcass = parts[int(np.argmax(reach))]
    plate = next(p for p, r in zip(parts, reach) if 0.20 < r < 0.25 and p[..., 0].min() > 0.0)
    flange = next(p for p, r in zip(parts, reach) if 0.08 < r < 0.10 and p[..., 0].min() > 0.0)
    outline = rings(carcass)
    rubber = tyre(outline[outline[:, 0] > 0.0])
    rim = disc(rings(plate), slots(plate))
    middle, cap = hub(rings(flange))
    rim = rim.add(middle).on_both_sides()
    rubber.add(cap.on_both_sides())
    rubber.disc(0.0, PLATE, even(16), 1.0)
    return {"rubber": rubber, "rim": rim}


# ---------------------------------------------------------------- writing

def glb(path, nodes):
    """A binary glTF of {node: {material: Mesh}} with nothing in it that changes from run to run."""
    blob = bytearray()
    views, accessors, shapes, used = [], [], [], []

    def accessor(data, component, kind, target, bounds=False):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if bounds:
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        blob.extend(data.tobytes())
        accessors.append(entry)
        return len(accessors) - 1

    for name, surfaces in nodes.items():
        primitives, total = [], 0
        for material, mesh in surfaces.items():
            rows, index = mesh.welded()
            assert len(rows) <= 65535, "%s: %d vertices, the indices are 16 bit" % (material, len(rows))
            rows = rows.astype("<f4")
            if material not in used:
                used.append(material)
            primitives.append({"attributes": {
                "POSITION": accessor(rows[:, 0:3], 5126, "VEC3", 34962, bounds=True),
                "NORMAL": accessor(rows[:, 3:6], 5126, "VEC3", 34962),
                "TEXCOORD_0": accessor(rows[:, 6:8], 5126, "VEC2", 34962)},
                "indices": accessor(index.astype("<u2"), 5123, "SCALAR", 34963), "material": used.index(material)})
            total += len(index) // 3
            print("%s, %s: %d triangles, %d vertices, %s .. %s" % (name, material, len(index) // 3, len(rows), rows[:, :3].min(0).round(4), rows[:, :3].max(0).round(4)))
        print("%s: %d triangles" % (name, total))
        shapes.append({"name": name, "primitives": primitives})
    while len(blob) % 4:
        blob.append(0)
    materials = [{"name": name, "doubleSided": True, "pbrMetallicRoughness": {
        "baseColorFactor": MATERIALS[name][0], "metallicFactor": MATERIALS[name][1], "roughnessFactor": MATERIALS[name][2]}} for name in used]
    head = {"asset": {"version": "2.0", "generator": "build_van.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
            "nodes": [{"name": name, "mesh": i} for i, name in enumerate(nodes)], "meshes": shapes, "materials": materials,
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                           + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    print("wrote", Path(path).name, Path(path).stat().st_size, "bytes")


def main():
    parser = argparse.ArgumentParser(prog="build_van.py")
    parts = parser.add_subparsers(dest="part", required=True)
    one = parts.add_parser("wheel", help="the wheel of the van and its spare")
    one.add_argument("--lod1", required=True, help="the source with the detailed wheel")
    one.add_argument("--out", required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    glb(args.out, {"VanWheel": wheel(Source(args.lod1))})


if __name__ == "__main__":
    main()
