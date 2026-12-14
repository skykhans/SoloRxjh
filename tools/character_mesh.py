"""Build skinned robes and faces on the exported Fang Chen and Cao Bin rigs.
Run with Python 3 after editing these profiles, or via export_game_models.py.
Coordinates below are millimetres, +Y up and -Z forward in glTF.
"""
import json
import math
from pathlib import Path
import struct


PALETTE = {
    'Worn leather': '593837', 'Dark robe': '202e4c', 'Servant teal cloth': '43577e',
    'Warm skin': 'efbc99', 'Linen': 'e8ca89', 'Ink hair': '1e202d',
}
BOOT, INK, JADE, SKIN, GOLD, HAIR = PALETTE


def unit(vector):
    length = math.hypot(*vector)
    return tuple(v / length for v in vector)


def normal(a, b, c):
    x, y, z = (v - u for u, v in zip(a, b))
    i, j, k = (v - u for u, v in zip(a, c))
    return unit((y*k-z*j, z*i-x*k, x*j-y*i))


def model(joints):
    surfaces = {key: ([], [], [], [], []) for key in PALETTE}

    def loft(mat, bone, rows, n=16, folds=0):
        # Each ring is (height, half-width, depth radius, x, z), bottom first.
        pos, normals, uv, bones, indices = surfaces[mat]
        first = len(pos)
        for r, (y, w, d, x, z) in enumerate(rows):
            for i in range(n):
                a = math.tau * i / n
                f = 1 + folds * math.cos(8*a)
                pos.append(((x+w*math.sin(a)*f)*.001, y*.001, (z-d*math.cos(a)*f)*.001))
                normals.append([0., 0., 0.])
                uv.append((i/n, r/(len(rows)-1)))
                bones.append((joints.index(bone), 0, 0, 0))

        def face(a, b, c):
            indices.extend((a, b, c))
            direction = normal(pos[a], pos[b], pos[c])
            for v in (a, b, c):
                for k in range(3):
                    normals[v][k] += direction[k]

        for j in range(len(rows)-1):
            for i in range(n):
                a = first + j*n + i
                b = first + j*n + (i+1) % n
                face(a, a+n, b)
                face(b, a+n, b+n)
        top = len(pos)-n
        for i in range(1, n-1):
            face(first, first+i, first+i+1)
            face(top, top+i+1, top+i)

    def oval(mat, bone, x, y, z, w, h, d, tilt=0, n=12):
        loft(mat, bone, [(y+h*math.sin(t), w*math.cos(t), d*math.cos(t),
                          x+tilt*math.sin(t), z) for t in (-1.5, -1, -.48, 0, .48, 1, 1.5)], n)

    for sign, side in ((-1,'L'), (1,'R')):
        leg, arm = 'Leg'+side, 'Arm'+side
        x = sign*128
        loft(INK, leg, [(210,55,63,x,0),(337,72,76,x,0),(365,94,94,x,0),
                        (462,101,102,x,0),(640,109,116,x,0),(824,102,103,sign*107,0)])
        loft(BOOT, leg, [(0,76,132,x,-54),(32,79,140,x,-55),(67,75,138,x,-55),
                         (99,65,93,x,-21),(136,59,69,x,0),(275,77,84,x,0),(331,79,89,x,0)])
        loft(HAIR, leg, [(0,81,143,x,-54),(24,82,144,x,-54),(30,79,140,x,-54)])
        for y, w in ((127,65),(274,79),(314,82)):
            loft(GOLD if y==314 else INK, leg, [(y,w,w+9,x,0),(y+13,w+1,w+10,x,0)])
        # Layered sleeves, bound cuffs and gloves, attached to the original wrist.
        x = sign*331
        loft(JADE, arm, [(969,78,88,x,0),(1008,103,112,x,8),(1062,102,113,x,7),
                         (1220,95,110,sign*287,0),(1281,78,92,sign*269,0),(1315,41,60,sign*241,0)])
        loft(INK, arm, [(1185,111,128,sign*301,0),(1270,104,120,sign*284,0),
                        (1318,88,101,sign*254,0),(1345,35,65,sign*210,0)])
        loft(GOLD, arm, [(1190,112,129,sign*301,0),(1202,113,130,sign*301,0)])
        loft(BOOT, arm, [(821,56,61,x,-10),(856,61,67,x,-9),(995,81,89,x,0),(1013,78,83,x,0)])
        for y, w in ((835,61),(958,81),(982,83)):
            loft(GOLD, arm, [(y,w,w+6,x,-4),(y+9,w,w+6,x,-4)])
        hand = 'WristR' if side=='R' and 'WristR' in joints else arm
        oval(SKIN, hand, x,771,-27,55,79,70)
        oval(SKIN, hand, x-sign*43,786,-66,22,41,31)
        # Side panels split along the legs so the hem follows the gait.
        x = sign*128
        loft(INK, leg, [(443,126,139,x,14),(481,128,141,x,14),(795,118,149,sign*109,0)], 24,.038)
        loft(GOLD, leg, [(462,128,143,x,14),(472,129,144,x,14)],24,.038)
        loft(JADE, leg, [(487,131,151,x,13),(545,132,155,x,10),(797,119,151,sign*109,0)],24,.04)

    loft(JADE,'Root',[(641,260,181,0,0),(718,245,176,0,0),(935,181,124,0,0)],32,.035)
    loft(INK,'Chest',[(851,175,117,0,0),(1003,187,128,0,0),(1200,242,149,0,0),
                      (1297,257,124,0,0),(1343,139,105,0,0),(1357,78,75,0,0)],24)
    loft(SKIN,'Chest',[(1280,73,65,0,0),(1436,65,63,0,0)])
    loft(JADE,'Chest',[(1307,133,115,0,0),(1362,111,100,0,0),(1386,99,88,0,0)])
    for s in (-1,1):
        end = 115 if s==1 else 0
        bottom = 942 if s==1 else 1130
        z = -154 if s==1 else -139
        loft(JADE,'Chest',[(bottom,59,19,end,-116),(1150,56,22,0,z),
                           (1285,51,26,-85*s,-114),(1357,31,39,-103*s,-69)])
        loft(GOLD,'Chest',[(bottom,9,8,end+33*s,-132),(1150,11,8,33*s,z-19),
                           (1285,11,9,-53*s,-135),(1363,10,14,-79*s,-98)])
    loft(BOOT,'Chest',[(840,218,151,0,0),(883,211,151,0,0),(946,200,145,0,0)])
    for y, w in ((851,218),(925,206)):
        loft(GOLD,'Chest',[(y,w,154,0,0),(y+10,w,154,0,0)])
    oval(GOLD,'Chest',0,895,-154,63,52,18)
    oval(JADE,'Chest',0,895,-169,38,36,15)
    loft(INK,'Root',[(492,25,10,108,-170),(670,33,12,83,-185),(855,38,18,53,-138)])
    oval(GOLD,'Root',96,550,-183,17,27,10)
    # Jaw, cheeks, swept hair and high knot.
    loft(SKIN,'Head',[(1381,29,53,0,-63),(1399,74,92,0,-37),(1448,113,126,0,-13),
                      (1510,131,136,0,-5),(1585,131,136,0,0),(1652,99,111,0,5)],32)
    loft(HAIR,'Head',[(1390,78,60,0,76),(1465,137,100,0,52),(1569,145,151,0,1),
                      (1635,138,140,0,2),(1680,96,105,0,12),(1703,43,61,0,23)],32,.016)
    oval(HAIR,'Head',0,1734,34,76,70,77,n=20)
    loft(GOLD,'Head',[(1680,68,69,0,31),(1711,70,71,0,31)])
    loft(HAIR,'Head',[(1199,8,8,-71,215),(1340,40,30,-44,192),(1560,56,62,0,173),(1735,45,60,0,66)])
    for s in (-1,1):
        oval(SKIN,'Head',s*124,1476,3,22,40,19)
        loft(HAIR,'Head',[(1401,3,3,s*125,-70),(1495,14,18,s*115,-82),
                          (1583,30,44,s*105,-69),(1647,32,39,s*78,-67)])
        loft(HAIR,'Head',[(1514,2,2,s*106,-111),(1580,34,22,s*77,-123),
                          (1640,40,27,s*41,-106),(1664,27,20,0,-81)])
        oval(GOLD,'Head',s*49,1502,-127,26,10,13,4*s)
        oval(HAIR,'Head',s*49,1504,-136,14,12,7)
        oval(GOLD,'Head',s*43,1509,-143,3,3,2,n=8)
        loft(HAIR,'Head',[(1527,6,4,s*19,-139),(1537,22,7,s*47,-132),(1548,11,5,s*80,-112)],10)
    loft(HAIR,'Head',[(1533,2,2,-34,-153),(1587,23,14,-7,-150),(1646,30,13,37,-113)])
    loft(SKIN,'Head',[(1461,12,12,0,-139),(1470,16,19,0,-139),(1517,6,8,0,-132)],12)
    oval(BOOT,'Head',0,1434,-138,29,3,4)
    return surfaces


def rebuild(path):
    """Replace just the body streams, retaining Blender's animation and skin data."""
    raw = path.read_bytes()
    end = 20 + struct.unpack_from('<I',raw,12)[0]
    gltf = json.loads(raw[20:end])
    views = gltf['bufferViews']
    streams = [raw[end+8+v['byteOffset']:end+8+v['byteOffset']+v['byteLength']] for v in views]
    joints = [gltf['nodes'][i]['name'] for i in gltf['skins'][0]['joints']]
    parts = model(joints)

    def stream(index, fmt, values):
        accessor = gltf['accessors'][index]
        accessor['count'] = len(values)
        if 'min' in accessor:
            accessor.update(min=list(map(min,zip(*values))), max=list(map(max,zip(*values))))
        pack = struct.Struct('<'+fmt).pack
        streams[accessor['bufferView']] = b''.join(pack(*v) for v in values)

    body = next(node for node in gltf['nodes'] if node['name']==path.stem+'_Body')
    # Blender may deduplicate matching index buffers across skinned meshes.
    shared = {p['indices'] for i, mesh in enumerate(gltf['meshes'])
              if i != body['mesh'] for p in mesh['primitives']}
    for primitive in gltf['meshes'][body['mesh']]['primitives']:
        if primitive['indices'] in shared:
            accessor = gltf['accessors'][primitive['indices']].copy()
            views.append(views[accessor['bufferView']].copy())
            streams.append(b'')
            accessor['bufferView'] = len(views)-1
            primitive['indices'] = len(gltf['accessors'])
            gltf['accessors'].append(accessor)
        material = gltf['materials'][primitive['material']]
        name = material['name']
        if name == 'Steward ochre':
            name = JADE
            rgb = bytes.fromhex('ad5328')
        else:
            rgb = bytes.fromhex(PALETTE[name])
        material['pbrMetallicRoughness']['baseColorFactor'] = [(c/255)**2.2 for c in rgb]+[1]
        pos, normals, uv, bones, indices = parts[name]
        attrs = primitive['attributes']
        stream(attrs['POSITION'],'3f',pos)
        stream(attrs['NORMAL'],'3f',list(map(unit,normals)))
        stream(attrs['TEXCOORD_0'],'2f',uv)
        stream(attrs['JOINTS_0'],'4B',bones)
        stream(attrs['WEIGHTS_0'],'4f',[(1,0,0,0)]*len(pos))
        stream(primitive['indices'],'H',[(i,) for i in indices])

    binary = bytearray()
    for view,data in zip(views,streams):
        view.update(byteOffset=len(binary),byteLength=len(data))
        binary.extend(data)
        binary.extend(bytes(-len(binary)%4))
    gltf['buffers'][0]['byteLength'] = len(binary)
    meta = json.dumps(gltf,separators=(',',':')).encode()
    meta += b' '*(-len(meta)%4)
    header = struct.pack('<4sIII4s',b'glTF',2,28+len(meta)+len(binary),len(meta),b'JSON')
    path.write_bytes(header + meta + struct.pack('<I4s',len(binary),b'BIN\0') + binary)
    print(path.stem, 'body triangles:',sum(len(p[-1])//3 for p in parts.values()))


if __name__ == '__main__':
    for character in ('fang_chen', 'cao_bin'):
        rebuild(Path(__file__).resolve().parents[1]/'assets/models/characters'/(character+'.glb'))
