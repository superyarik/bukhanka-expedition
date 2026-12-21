"""Split only GLB triangle indices; coordinates, normals and original day materials are preserved."""
from collections import defaultdict
from copy import deepcopy
import json
from pathlib import Path
import struct
import sys

INPUT, OUTPUT = map(Path, sys.argv[1:3])
with INPUT.open('rb') as f:
    f.seek(12)
    n, _ = struct.unpack('<II', f.read(8))
    doc = json.loads(f.read(n))
    n, _ = struct.unpack('<II', f.read(8))
    buf = bytearray(f.read(n))
assert len(doc['meshes']) == 1, 'Expected one batched Bukhanka body mesh'

def accessor(i):
    a = doc['accessors'][i]
    v = doc['bufferViews'][a['bufferView']]
    return a, v.get('byteOffset', 0) + a.get('byteOffset', 0), v

def append_indices(indices):
    while len(buf) % 4:
        buf.append(0)
    offset = len(buf)
    buf.extend(struct.pack(f'<{len(indices)}I', *indices))
    v = len(doc['bufferViews'])
    doc['bufferViews'].append(dict(buffer=0, byteOffset=offset, byteLength=len(indices)*4,target=34963))
    i = len(doc['accessors'])
    doc['accessors'].append(dict(bufferView=v, componentType=5125, count=len(indices), type='SCALAR',
                                 min=[min(indices)],max=[max(indices)]))
    return i

def channel(name,pos):
    x,y,z = pos
    side = 'l' if x < 0 else 'r'
    if name in ('white lens','lamp fluting','lens rib'):
        if z < -1.96 and 0.50 < y < 0.77: return 'head'
        if z > 1.94 and 0.58 < y < 0.675: return 'reverse'
    if name == 'red' and z > 1.94 and 0.51 < y < 0.59:
        return 'tail'
    if name == 'amber' and abs(x) > 0.60 and y < 0.87:
        if y < 0.44 and z < -1.94: return 'corner_' + side
        if z > 1.94 or z < -1.60 and abs(x)>0.88: return 'blinker_' + side
    return ''

mesh = doc['meshes'][0]
all_prims = []
counts = defaultdict(int)
for prim in mesh['primitives']:
    original = doc['materials'][prim['material']]
    name = original['name']
    if name not in {'white lens','lamp fluting','lens rib','red','amber'}:
        all_prims.append(prim)
        continue
    a, p, v = accessor(prim['attributes']['POSITION'])
    points = [struct.unpack_from('<fff',buf,p+i*v.get('byteStride',12)) for i in range(a['count'])]
    a, offset, _ = accessor(prim['indices'])
    kind = {5123:'H',5125:'I'}[a['componentType']]
    indices = struct.unpack_from(f"<{a['count']}{kind}",buf,offset)
    groups = defaultdict(list)
    for k in range(0,len(indices),3):
        triangle = indices[k:k+3]
        center = [sum(points[idx][d] for idx in triangle)/3 for d in range(3)]
        groups[channel(name,center)].extend(triangle)
    for group, ix in groups.items():
        new = deepcopy(prim)
        if group:
            variant = deepcopy(original)
            variant['name'] = 'vanlamp_' + group + '__' + name
            new['material'] = len(doc['materials'])
            doc['materials'].append(variant)
            counts[group] += len(ix)//3
        new['indices'] = append_indices(ix)
        all_prims.append(new)
mesh['primitives']=all_prims
assert set(counts)=={'head','tail','reverse','corner_l','corner_r','blinker_l','blinker_r'},counts
doc['buffers'][0]['byteLength']=len(buf)
chunk=json.dumps(doc,separators=(',', ':'),ensure_ascii=False).encode()
chunk += b' '*(-len(chunk)%4)
buf += b'\x00'*(-len(buf)%4)
OUTPUT.write_bytes(struct.pack('<III',0x46546C67,2,28+len(chunk)+len(buf))+
                   struct.pack('<II',len(chunk),0x4E4F534A)+chunk+
                   struct.pack('<II',len(buf),0x004E4942)+buf)
print(dict(counts))
