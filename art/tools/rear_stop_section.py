"""Give the middle section of the rear corner clusters its own material, `vanlamp_stop__red`: it is the
stop lamp, the lower section stays the tail lamp (`vanlamp_tail__red`). Both shared one material before.
Only the material index of the middle surface changes.
Usage: python3 rear_stop_section.py body.glb [more.glb]"""
from copy import deepcopy
import json
from pathlib import Path
import struct
import sys

MIDDLE_FROM = 0.59  # the lower section ends at y 0.587, the middle one starts at 0.595

for path in map(Path, sys.argv[1:]):
    data = path.read_bytes()
    size = struct.unpack('<I', data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    names = [m['name'] for m in doc['materials']]
    assert not any(n.startswith('vanlamp_stop') for n in names), f'{path}: already split'
    tail = next(i for i, n in enumerate(names) if n.startswith('vanlamp_tail'))
    stop = deepcopy(doc['materials'][tail])
    stop['name'] = 'vanlamp_stop__red'
    doc['materials'].append(stop)
    moved = 0
    for mesh in doc['meshes']:
        for part in mesh['primitives']:
            if part.get('material') != tail:
                continue
            # every triangle of a section lies inside it, so the vertices the surface uses tell which one it is
            binary = data[20 + size + 8:]
            def view(index):
                accessor = doc['accessors'][index]
                span = doc['bufferViews'][accessor['bufferView']]
                return accessor, span.get('byteOffset', 0) + accessor.get('byteOffset', 0), span
            accessor, at, span = view(part['indices'])
            kind = {5123: 'H', 5125: 'I'}[accessor['componentType']]
            used = set(struct.unpack_from(f"<{accessor['count']}{kind}", binary, at))
            accessor, at, span = view(part['attributes']['POSITION'])
            step = span.get('byteStride', 12)
            lowest = min(struct.unpack_from('<fff', binary, at + i * step)[1] for i in used)
            if lowest > MIDDLE_FROM:
                part['material'] = len(doc['materials']) - 1
                moved += 1
    assert moved == 1, f'{path}: expected one middle section, found {moved}'
    text = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode()
    text += b' ' * (-len(text) % 4)
    rest = data[20 + size:]
    path.write_bytes(struct.pack('<III', 0x46546C67, 2, 20 + len(text) + len(rest))
                     + struct.pack('<I4s', len(text), b'JSON') + text + rest)
