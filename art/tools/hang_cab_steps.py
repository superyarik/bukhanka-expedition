"""Hang the two cab steps of the former body (old_van/bukhanka_body.glb) on brackets. In the model the steps behind the front
wheels float 6-12 cm under the sill. Each step gets two bracket plates that run from inside the step
up into the body. The plates join the primitive of the steps (material 'bumper'), so the draw calls
stay the same. Running the tool twice changes nothing.
Usage (plain Python, no numpy): python3 hang_cab_steps.py old_van/bukhanka_body.glb"""
import json
from pathlib import Path
import struct
import sys

MATERIAL = 'bumper'
# The left step (min xyz, max xyz); the right one mirrors it. Metres, front is -Z.
STEP = ((-0.922, -0.059, -0.590), (-0.732, -0.007, -0.360))
TOLERANCE = 0.004
# A bracket plate: across (x from the middle of the van), height, and the two places along the step.
ACROSS = (0.745, 0.905)
HEIGHT = (-0.030, 0.078)       # from inside the step into the body: its underside rises outwards from 0.055 to 0.111
PLACES = (-0.575, -0.375)
THICK = 0.028

path = Path(sys.argv[1])
data = path.read_bytes()
size = struct.unpack('<I', data[12:16])[0]
doc = json.loads(data[20:20 + size])
blob = bytearray(data[28 + size:28 + size + doc['buffers'][0]['byteLength']])
names = [m['name'] for m in doc['materials']]


def span(index):
    acc = doc['accessors'][index]
    view = doc['bufferViews'][acc['bufferView']]
    assert 'byteStride' not in view, 'expected tightly packed buffer views'
    return acc, view.get('byteOffset', 0) + acc.get('byteOffset', 0)


def read(index, width):
    acc, at = span(index)
    assert acc['componentType'] == 5126
    return [struct.unpack_from(f'<{width}f', blob, at + 4 * width * i) for i in range(acc['count'])]


def store(values, fmt, kind, component, target, bounds=False):
    """Append `values` to the buffer as a new view and accessor; returns the accessor index."""
    while len(blob) % 4:
        blob.append(0)
    at = len(blob)
    flat = [c for v in values for c in v] if kind != 'SCALAR' else list(values)
    blob.extend(struct.pack(f'<{len(flat)}{fmt}', *flat))
    doc['bufferViews'].append({'buffer': 0, 'byteOffset': at, 'byteLength': len(blob) - at, 'target': target})
    acc = {'bufferView': len(doc['bufferViews']) - 1, 'componentType': component, 'count': len(values), 'type': kind}
    if bounds:
        acc['min'] = [min(v[axis] for v in values) for axis in range(3)]
        acc['max'] = [max(v[axis] for v in values) for axis in range(3)]
    doc['accessors'].append(acc)
    return len(doc['accessors']) - 1


def box(low, high):
    """24 corners with flat normals and 36 indices; the faces look outwards (counter-clockwise in glTF)."""
    points, normals, index = [], [], []
    for axis in range(3):
        for way in (0, 1):
            u, v = (axis + 1) % 3, (axis + 2) % 3
            normal = [0.0, 0.0, 0.0]
            normal[axis] = 1.0 if way else -1.0
            corners = []
            for cu, cv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = [0.0, 0.0, 0.0]
                p[axis] = high[axis] if way else low[axis]
                p[u] = high[u] if cu else low[u]
                p[v] = high[v] if cv else low[v]
                corners.append(tuple(p))
            first = len(points)
            points.extend(corners)
            normals.extend([tuple(normal)] * 4)
            order = (0, 1, 2, 0, 2, 3) if way else (0, 2, 1, 0, 3, 2)
            index.extend(first + k for k in order)
    return points, normals, index


done = False
for part in doc['meshes'][0]['primitives']:
    part['attributes'].pop('COLOR_0', None)   # the new plates have no shade: run bake_van_shade.py after this
for part in doc['meshes'][0]['primitives']:
    if names[part['material']] != MATERIAL:
        continue
    assert set(part['attributes']) == {'POSITION', 'NORMAL', 'TEXCOORD_0'}, part['attributes']
    points = read(part['attributes']['POSITION'], 3)
    normals = read(part['attributes']['NORMAL'], 3)
    coords = read(part['attributes']['TEXCOORD_0'], 2)
    index_acc, index_at = span(part['indices'])
    kind = {5123: 'H', 5125: 'I'}[index_acc['componentType']]
    index = list(struct.unpack_from(f'<{index_acc["count"]}{kind}', blob, index_at))
    in_step = [i for i, p in enumerate(points) if all(STEP[0][a] - TOLERANCE <= p[a] <= STEP[1][a] + TOLERANCE for a in range(3))]
    if not in_step:
        continue
    low = [min(points[i][a] for i in in_step) for a in range(3)]
    high = [max(points[i][a] for i in in_step) for a in range(3)]
    assert all(abs(low[a] - STEP[0][a]) < TOLERANCE and abs(high[a] - STEP[1][a]) < TOLERANCE for a in range(3)), 'the step is not where it was'
    if any(abs(p[1] - HEIGHT[1]) < 0.001 and abs(abs(p[0]) - ACROSS[0]) < 0.001 for p in points):
        print('the brackets are already there')
        sys.exit(0)
    paint = coords[in_step[0]]
    added = 0
    for side in (-1.0, 1.0):
        for place in PLACES:
            xs = sorted((side * ACROSS[0], side * ACROSS[1]))
            p, n, ix = box((xs[0], HEIGHT[0], place - THICK * 0.5), (xs[1], HEIGHT[1], place + THICK * 0.5))
            first = len(points)
            points.extend(p)
            normals.extend(n)
            coords.extend([paint] * len(p))
            index.extend(first + k for k in ix)
            added += 1
    wide = len(points) > 65535
    part['attributes']['POSITION'] = store(points, 'f', 'VEC3', 5126, 34962, True)
    part['attributes']['NORMAL'] = store(normals, 'f', 'VEC3', 5126, 34962)
    part['attributes']['TEXCOORD_0'] = store(coords, 'f', 'VEC2', 5126, 34962)
    part['indices'] = store(index, 'I' if wide else 'H', 'SCALAR', 5125 if wide else 5123, 34963)
    print(f'added {added} bracket plates to the primitive of the steps')
    done = True
    break
assert done, 'no step found'

# The old arrays of that primitive are dead weight now: keep only what something still uses.
assert 'animations' not in doc and 'skins' not in doc
used = []
for mesh in doc['meshes']:
    for part in mesh['primitives']:
        assert 'targets' not in part
        used.extend(part['attributes'].values())
        used.append(part['indices'])
keep = sorted(set(used))
views = sorted({doc['accessors'][a]['bufferView'] for a in keep} | {image['bufferView'] for image in doc.get('images', []) if 'bufferView' in image})
packed = bytearray()
moved_views = {}
for old_view in views:
    view = doc['bufferViews'][old_view]
    while len(packed) % 4:
        packed.append(0)
    start = view.get('byteOffset', 0)
    view = dict(view, byteOffset=len(packed))
    packed.extend(blob[start:start + view['byteLength']])
    moved_views[old_view] = view
doc['bufferViews'] = [moved_views[v] for v in views]
moved = {a: n for n, a in enumerate(keep)}
doc['accessors'] = [dict(doc['accessors'][a], bufferView=views.index(doc['accessors'][a]['bufferView'])) for a in keep]
for mesh in doc['meshes']:
    for part in mesh['primitives']:
        part['attributes'] = {name: moved[a] for name, a in part['attributes'].items()}
        part['indices'] = moved[part['indices']]
for image in doc.get('images', []):
    if 'bufferView' in image:
        image['bufferView'] = views.index(image['bufferView'])
blob = packed
while len(blob) % 4:
    blob.append(0)
doc['buffers'][0]['byteLength'] = len(blob)
text = json.dumps(doc, separators=(',', ':')).encode()
text += b' ' * (-len(text) % 4)
out = struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(text) + 8 + len(blob))
out += struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(blob), b'BIN\x00') + bytes(blob)
path.write_bytes(out)
