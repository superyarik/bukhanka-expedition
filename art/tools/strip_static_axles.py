"""Take the fixed axles out of the former body (old_van/bukhanka_body.glb): the game now draws axles that follow the wheels
(`axle_art.gd`). The two beam tubes, the rear differential lump and the single propeller shaft are
separate connected parts, found by size and place; their triangles are dropped from the index
buffers. The front differential lump is kept, enlarged and moved to the middle of the van, where
it serves as the transfer case that both new propeller shafts run into. Nothing else changes.
Usage (plain Python, no numpy): python3 strip_static_axles.py old_van/bukhanka_body.glb"""
import json
from pathlib import Path
import struct
import sys

# Bounding boxes (min xyz, max xyz) of the parts to drop, by material; metres, front is -Z.
DROP = {
    'steel dark': [((-0.617, -0.049, 1.101), (0.617, 0.049, 1.199)),     # rear beam tube
                   ((-0.617, -0.049, -1.199), (0.617, 0.049, -1.101)),   # front beam tube
                   ((-0.005, -0.065, -0.880), (0.069, 0.025, 1.080))],   # propeller shaft
    'underside': [((-0.055, -0.100, 1.050), (0.114, 0.100, 1.250))],     # rear differential
}
# The front differential lump becomes the transfer case: new centre and scale per axis.
CASE_MATERIAL = 'underside'
CASE_BOX = ((-0.055, -0.100, -1.250), (0.114, 0.100, -1.050))
CASE_CENTRE = (0.17, 0.035, -0.05)
CASE_SCALE = (1.42, 1.25, 2.1)   # 0.169 x 0.2 x 0.2 m -> 0.24 x 0.25 x 0.42 m
TOLERANCE = 0.004

path = Path(sys.argv[1])
data = path.read_bytes()
size = struct.unpack('<I', data[12:16])[0]
doc = json.loads(data[20:20 + size])
blob = bytearray(data[28 + size:])
names = [m['name'] for m in doc['materials']]


def span(index):
    acc = doc['accessors'][index]
    view = doc['bufferViews'][acc['bufferView']]
    assert 'byteStride' not in view, 'expected tightly packed buffer views'
    return acc, view.get('byteOffset', 0) + acc.get('byteOffset', 0)


def same(box, wanted):
    return all(abs(box[side][axis] - wanted[side][axis]) < TOLERANCE for side in (0, 1) for axis in range(3))


dropped = 0
moved = 0
for part in doc['meshes'][0]['primitives']:
    material = names[part['material']]
    if material not in DROP and material != CASE_MATERIAL:
        continue
    acc, at = span(part['attributes']['POSITION'])
    assert acc['componentType'] == 5126
    points = [struct.unpack_from('<3f', blob, at + 12 * i) for i in range(acc['count'])]
    index_acc, index_at = span(part['indices'])
    kind = {5123: 'H', 5125: 'I'}[index_acc['componentType']]
    index = list(struct.unpack_from(f'<{index_acc["count"]}{kind}', blob, index_at))
    # Weld vertices that share a place, then join them along the triangles.
    weld = {}
    group = list(range(len(points)))
    for i, p in enumerate(points):
        group[i] = weld.setdefault(tuple(round(c, 5) for c in p), i)

    def root(i):
        while group[i] != i:
            group[i] = group[group[i]]
            i = group[i]
        return i

    for t in range(0, len(index), 3):
        a = root(index[t])
        for corner in (1, 2):
            b = root(index[t + corner])
            if a != b:
                group[b] = a
    boxes = {}
    for i, p in enumerate(points):
        low, high = boxes.setdefault(root(i), (list(p), list(p)))
        for axis in range(3):
            low[axis] = min(low[axis], p[axis])
            high[axis] = max(high[axis], p[axis])
    gone = {g for g, box in boxes.items() if any(same(box, wanted) for wanted in DROP.get(material, []))}
    dropped += len(gone)
    if gone:
        left = [i for t in range(0, len(index), 3) if root(index[t]) not in gone for i in index[t:t + 3]]
        struct.pack_into(f'<{len(left)}{kind}', blob, index_at, *left)
        index_acc['count'] = len(left)
        index_acc.pop('min', None)
        index_acc.pop('max', None)
    if material == CASE_MATERIAL:
        normal_acc, normal_at = span(part['attributes']['NORMAL'])
        for g, box in boxes.items():
            if not same(box, CASE_BOX):
                continue
            moved += 1
            middle = [(box[0][axis] + box[1][axis]) * 0.5 for axis in range(3)]
            for i, p in enumerate(points):
                if root(i) != g:
                    continue
                points[i] = tuple(CASE_CENTRE[axis] + (p[axis] - middle[axis]) * CASE_SCALE[axis] for axis in range(3))
                struct.pack_into('<3f', blob, at + 12 * i, *points[i])
                n = struct.unpack_from('<3f', blob, normal_at + 12 * i)
                n = [n[axis] / CASE_SCALE[axis] for axis in range(3)]
                length = sum(c * c for c in n) ** 0.5
                struct.pack_into('<3f', blob, normal_at + 12 * i, *(c / length for c in n))
        acc['min'] = [min(p[axis] for p in points) for axis in range(3)]
        acc['max'] = [max(p[axis] for p in points) for axis in range(3)]
assert dropped == 4, f'expected 4 parts to drop, found {dropped} (already stripped?)'
assert moved == 1, f'expected one front differential lump, found {moved}'
text = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode()
text += b' ' * (-len(text) % 4)
rest = data[20 + size:28 + size] + bytes(blob)
path.write_bytes(struct.pack('<III', 0x46546C67, 2, 20 + len(text) + len(rest))
                 + struct.pack('<I4s', len(text), b'JSON') + text + rest)
print(f'{path.name}: dropped {dropped} parts, moved the transfer case')
