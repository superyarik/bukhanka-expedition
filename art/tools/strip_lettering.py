"""Remove the small raised letters from the tail of sports_car.glb. They are separate connected parts,
found by size and place; only triangle indices change, so everything else stays byte for byte.
Usage (needs numpy, e.g. Blender's Python): python3 strip_lettering.py sports_car.glb"""
import json
from pathlib import Path
import struct
import sys

import numpy as np

TYPES = {5126: '<f4', 5125: '<u4', 5123: '<u2'}
path = Path(sys.argv[1])
data = path.read_bytes()
size = struct.unpack('<I', data[12:16])[0]
doc = json.loads(data[20:20 + size])
blob = bytearray(data[28 + size:])


def span(index):
    acc = doc['accessors'][index]
    return acc, doc['bufferViews'][acc['bufferView']].get('byteOffset', 0) + acc.get('byteOffset', 0)


removed = 0
for mesh in doc['meshes']:
    for part in mesh['primitives']:
        acc, at = span(part['attributes']['POSITION'])
        points = np.frombuffer(blob, '<f4', acc['count'] * 3, at).reshape(-1, 3)
        acc, at = span(part['indices'])
        kind = TYPES[acc['componentType']]
        index = np.frombuffer(blob, kind, acc['count'], at).copy()
        spots, weld = np.unique(np.round(points, 5), axis=0, return_inverse=True)
        faces = weld.ravel()[index].reshape(-1, 3)
        label = np.arange(len(spots))
        while True:
            before = label.copy()
            low = label[faces].min(1)
            for corner in range(3):
                np.minimum.at(label, faces[:, corner], low)
            label = label[label]
            if (label == before).all():
                break
        owner = label[faces[:, 0]]
        keep = np.ones(len(faces), bool)
        for group in np.unique(owner):
            box = spots[np.unique(faces[owner == group])]
            low, high = box.min(0), box.max(0)
            if (high[2] < -2.34 and high[2] - low[2] < 0.003 and np.abs(box[:, 0]).max() < 0.13
                    and high[1] - low[1] < 0.04 and low[1] > 0.39):
                keep[owner == group] = False
                removed += 1
        if not keep.all():
            left = index.reshape(-1, 3)[keep].ravel()
            blob[at:at + left.nbytes] = left.tobytes()
            acc['count'] = len(left)
            acc.pop('min', None)
            acc.pop('max', None)
assert removed == 17, f'expected 17 letters, found {removed}'
text = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode()
text += b' ' * (-len(text) % 4)
rest = data[20 + size:28 + size] + bytes(blob)
path.write_bytes(struct.pack('<III', 0x46546C67, 2, 20 + len(text) + len(rest))
                 + struct.pack('<I4s', len(text), b'JSON') + text + rest)
