"""Turn the white middle section of the rear corner clusters into red: real vans carry one separate
reversing lamp on the left door. Only the material index of the `vanlamp_reverse` surface changes.
Usage: python3 rear_cluster_red.py body.glb [more.glb]"""
import json
from pathlib import Path
import struct
import sys

for path in map(Path, sys.argv[1:]):
    data = path.read_bytes()
    size = struct.unpack('<I', data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    names = [m['name'] for m in doc['materials']]
    red = next(i for i, n in enumerate(names) if n.startswith('vanlamp_tail'))
    moved = 0
    for mesh in doc['meshes']:
        for part in mesh['primitives']:
            if names[part.get('material', red)].startswith('vanlamp_reverse'):
                part['material'] = red
                moved += 1
    assert moved == 1, f'{path}: expected one reversing surface, found {moved}'
    text = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode()
    text += b' ' * (-len(text) % 4)
    rest = data[20 + size:]
    path.write_bytes(struct.pack('<III', 0x46546C67, 2, 20 + len(text) + len(rest))
                     + struct.pack('<I4s', len(text), b'JSON') + text + rest)
