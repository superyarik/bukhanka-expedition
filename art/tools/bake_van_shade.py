"""Bake a soft shade of arches, filler pockets and the underside into the vertex colours of the van's body
(art/van_body.glb), after build_van.py has written it, and of both 8×8 (art/bukhanka_8x8_van.glb and _cab.glb), after
build_eight_by_eight_game.py. Only a PC shows it: shade_van() of graphics_lighting.gd switches it off on a phone.
Only `COLOR_0` accessors are appended to the GLB: every other accessor, material, node and surface
stays byte for byte, which the script checks before it writes. `cabin` has its paint in the vertex colours:
it gets no shade and keeps them. The side door gets none: of its paint only the lower edge would be dark.
Usage: blender --background --factory-startup --python bake_van_shade.py -- [--rebake] body.glb [out.glb]
`--rebake` takes a file that is shaded already: the old shade goes first.
(Blender only for its ray casts; `out.glb` defaults to the input.)"""
from copy import deepcopy
import json
import math
from pathlib import Path
import struct
import sys

from mathutils import Vector
from mathutils.bvhtree import BVHTree

# The cab of the 8×8 has no filler pocket, and nothing else of its paint would take a shade.
SHADED = {'olive', 'bumper', 'underside', 'steel', 'Bukhanka van slate', 'Tracked chassis charcoal', 'Armor satin black', 'Wear edges'}
# Glass lets the light in; the lamps and what is in `cabin` (hinges, plates, mirrors) are small and would leave
# blots on the panels.
NO_SHADOW = {'Clear glazing', 'cabin'}
RAYS = 96
REACH = 0.45          # metres: how far a surface can shade another
GROUND_Y = -0.62      # the ground under the van, in the body's own frame; under an 8×8 it is as much lower as that stands higher
UNDER_Y = 0.45        # below this, what looks down sees little light
DEPTH = 0.65          # the darkest shade is 1 - DEPTH, a share of the screen value as the renderer of the game takes it
OPEN, CLOSED = 0.10, 0.70   # share of blocked rays where the shade begins and where it is full
INSET = 0.02          # metres from the vertex towards its faces, off the shared edge
LIFT = 0.012          # metres a ray starts above the surface
# Paint takes a shade only in the two filler pockets (x, y, z from and to). On the panels and their edges a few dark
# corners smear over big triangles and read as dirt; and the importer looks at the colours when it makes the
# levels of detail: shaded edges would keep a phone on the full mesh for 1-2 m more.
PAINTED = {'olive', 'Bukhanka van slate'}
POCKETS = (((0.80, 0.94), (0.40, 0.62), (-0.62, -0.43)), ((-0.94, -0.80), (0.40, 0.62), (-0.08, 0.11)))
# Full up to the arches, gone above the sills: on the large upper panels a shade reads as dirt.
FADE_FROM, FADE_TO = 0.40, 0.75
SIZE = {5121: 'B', 5123: 'H', 5125: 'I', 5126: 'f'}


def read(path):
    data = path.read_bytes()
    size = struct.unpack('<I', data[12:16])[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def shaded_parts(doc):
    """The surfaces that take a shade. The colours of any other are its paint."""
    return [part for mesh in doc['meshes'] for part in mesh['primitives']
            if doc['materials'][part['material']]['name'] in SHADED]


def values(doc, blob, index, width):
    accessor = doc['accessors'][index]
    view = doc['bufferViews'][accessor['bufferView']]
    kind = SIZE[accessor['componentType']]
    item = struct.calcsize(kind) * width
    start = view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
    step = view.get('byteStride', item)
    return [struct.unpack_from(f'<{width}{kind}', blob, start + i * step) for i in range(accessor['count'])]


def hemisphere():
    """The same cosine-weighted directions for every vertex: a shade without noise."""
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(RAYS):
        radius = math.sqrt((i + 0.5) / RAYS)
        yield Vector((radius * math.cos(golden * i), radius * math.sin(golden * i),
                      math.sqrt(1.0 - radius * radius)))


DIRECTIONS = list(hemisphere())


def shade(tree, point, normal):
    frame = normal.to_track_quat('Z', 'Y')
    blocked = 0.0
    for direction in DIRECTIONS:
        hit = tree.ray_cast(point + normal * LIFT, frame @ direction, REACH)
        if hit[0] is not None:
            blocked += 1.0 - (hit[3] / REACH) ** 2
    blocked /= RAYS
    if point.y < UNDER_Y:
        blocked = max(blocked, CLOSED * max(-normal.y, 0.0))
    t = min(max((blocked - OPEN) / (CLOSED - OPEN), 0.0), 1.0)
    high = min(max((point.y - FADE_FROM) / (FADE_TO - FADE_FROM), 0.0), 1.0)
    return 1.0 - DEPTH * (1.0 - high * high * (3.0 - 2.0 * high)) * t * t * (3.0 - 2.0 * t)


def in_a_pocket(point):
    return any(all(low < value < high for value, (low, high) in zip(point, box)) for box in POCKETS)


def placed(doc):
    """Every mesh with its place in the frame of the van's body, and how high that stands over the wheels. Only the 8×8 have
    other parts beside it. What hangs on a pivot, a wiper, is left out."""
    nodes = [doc['nodes'][i] for i in doc['scenes'][0]['nodes'] if 'mesh' in doc['nodes'][i]]
    places = [Vector(node.get('translation', (0.0, 0.0, 0.0))) for node in nodes]
    lift = max(place.y for place in places)
    return [(doc['meshes'][node['mesh']], place - Vector((0.0, lift, 0.0))) for node, place in zip(nodes, places)], lift


def bake(doc, blob):
    """One colour list per POSITION accessor of the shaded surfaces."""
    points, faces, shaded = [], [], {}
    meshes, lift = placed(doc)
    for mesh, place in meshes:
        for part in mesh['primitives']:
            name = doc['materials'][part['material']]['name']
            position = part['attributes']['POSITION']
            own = [Vector(p) + place for p in values(doc, blob, position, 3)]
            indices = [i[0] for i in values(doc, blob, part['indices'], 1)]
            triangles = [indices[k:k + 3] for k in range(0, len(indices), 3)]
            if name not in NO_SHADOW and not name.startswith('vanlamp_'):
                base = len(points)
                points += own
                faces += [[base + i for i in t] for t in triangles]
            if name in SHADED:
                entry = shaded.setdefault(position, {'points': own, 'triangles': [],
                                                     'painted': name in PAINTED,
                                                     'normals': values(doc, blob, part['attributes']['NORMAL'], 3)})
                assert entry['normals'] and len(entry['points']) == len(own)
                entry['triangles'] += triangles
    base = len(points)
    points += [Vector((x, GROUND_Y - lift, z)) for x, z in ((-6, -6), (6, -6), (6, 6), (-6, 6))]
    faces.append([base, base + 1, base + 2, base + 3])
    tree = BVHTree.FromPolygons(points, faces)
    colours = {}
    for position, entry in shaded.items():
        own = entry['points']
        inward = [Vector() for _ in own]
        for triangle in entry['triangles']:
            centre = sum((own[i] for i in triangle), Vector()) / 3.0
            for i in triangle:
                inward[i] += centre - own[i]
        row = []
        for i, point in enumerate(own):
            normal = Vector(entry['normals'][i]).normalized()
            # Along the surface only: on a rounded edge a step towards the faces would go under it.
            step = inward[i] - normal * inward[i].dot(normal)
            if step.length > INSET:
                step *= INSET / step.length
            clean = entry['painted'] and not in_a_pocket(point)
            row.append(1.0 if clean else shade(tree, point + step, normal))
        colours[position] = row
    return colours


def append(doc, blob, colours):
    out = deepcopy(doc)
    buf = bytearray(blob[:doc['buffers'][0]['byteLength']])
    made = {}
    for position, row in colours.items():
        while len(buf) % 4:
            buf.append(0)
        offset = len(buf)
        for value in row:
            grey = round(value * 255)
            buf.extend((grey, grey, grey, 255))
        out['bufferViews'].append(dict(buffer=0, byteOffset=offset, byteLength=4 * len(row), target=34962))
        made[position] = len(out['accessors'])
        out['accessors'].append(dict(bufferView=len(out['bufferViews']) - 1, componentType=5121,
                                     normalized=True, count=len(row), type='VEC4'))
    for part in shaded_parts(out):
        part['attributes']['COLOR_0'] = made[part['attributes']['POSITION']]
    out['buffers'][0]['byteLength'] = len(buf)
    return out, bytes(buf)


def strip(doc, blob):
    """The file without the shade. A later tool may have appended data behind it."""
    out = deepcopy(doc)
    colours = {part['attributes'].pop('COLOR_0') for part in shaded_parts(out) if 'COLOR_0' in part['attributes']}
    gone = {out['accessors'][a]['bufferView'] for a in colours}
    assert not any(a['bufferView'] in gone for i, a in enumerate(out['accessors']) if i not in colours)
    assert not any(image.get('bufferView') is not None for image in out.get('images', [])), 'images are not handled'
    buf = bytearray(blob[:out['buffers'][0]['byteLength']])
    for index in sorted(gone, key=lambda v: -out['bufferViews'][v]['byteOffset']):
        start, length = out['bufferViews'][index]['byteOffset'], out['bufferViews'][index]['byteLength']
        del buf[start:start + length]
        for view in out['bufferViews']:
            if view.get('byteOffset', 0) > start:
                view['byteOffset'] -= length
    views = [v for v in range(len(out['bufferViews'])) if v not in gone]
    kept = [a for a in range(len(out['accessors'])) if a not in colours]
    out['bufferViews'] = [out['bufferViews'][v] for v in views]
    out['accessors'] = [dict(out['accessors'][a], bufferView=views.index(out['accessors'][a]['bufferView']))
                        for a in kept]
    for mesh in out['meshes']:
        for part in mesh['primitives']:
            part['attributes'] = {name: kept.index(a) for name, a in part['attributes'].items()}
            part['indices'] = kept.index(part['indices'])
    out['buffers'][0]['byteLength'] = len(buf)
    return out, bytes(buf)


def check(old, old_blob, new, new_blob):
    """What is left of the new file without the shade must be the old file."""
    bare = deepcopy(new)
    added = {part['attributes'].pop('COLOR_0') for part in shaded_parts(bare)}
    assert added == set(range(len(old['accessors']), len(new['accessors']))), 'foreign accessors'
    bare['accessors'] = bare['accessors'][:len(old['accessors'])]
    bare['bufferViews'] = bare['bufferViews'][:len(old['bufferViews'])]
    bare['buffers'][0]['byteLength'] = old['buffers'][0]['byteLength']
    assert bare == old, 'something besides COLOR_0 changed in the JSON'
    kept = old['buffers'][0]['byteLength']
    assert new_blob[:kept] == old_blob[:kept], 'old binary data changed'
    print(f"unchanged: {len(old['accessors'])} accessors, {len(old['materials'])} materials, "
          f"{len(old['nodes'])} nodes, {sum(len(m['primitives']) for m in old['meshes'])} surfaces, "
          f"{kept} bytes of data byte for byte; added {len(added)} COLOR_0 accessors")


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    rebake = '--rebake' in args
    args = [a for a in args if a != '--rebake']
    source, target = Path(args[0]), Path(args[-1])
    before = source.stat().st_size
    doc, blob = read(source)
    if rebake:
        doc, blob = strip(doc, blob)
    assert not any('COLOR_0' in part['attributes'] for part in shaded_parts(doc)), 'already shaded: pass --rebake'
    colours = bake(doc, blob)
    new, new_blob = append(doc, blob, colours)
    check(doc, blob, new, new_blob)
    chunk = json.dumps(new, separators=(',', ':'), ensure_ascii=False).encode()
    chunk += b' ' * (-len(chunk) % 4)
    new_blob += b'\x00' * (-len(new_blob) % 4)
    target.write_bytes(struct.pack('<III', 0x46546C67, 2, 28 + len(chunk) + len(new_blob))
                       + struct.pack('<II', len(chunk), 0x4E4F534A) + chunk
                       + struct.pack('<II', len(new_blob), 0x004E4942) + new_blob)
    everything = [v for row in colours.values() for v in row]
    print(f"{len(everything)} vertices, shade {min(everything):.2f}..{max(everything):.2f}, "
          f"{sum(v < 0.9 for v in everything)} darker than 0.9; {before} -> {target.stat().st_size} bytes")


main()
