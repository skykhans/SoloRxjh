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
BLOSSOM = {**PALETTE, BOOT: '76445a', INK: 'f0cfcb', JADE: 'cd8597', GOLD: 'ffd894'}


def unit(vector):
    length = math.hypot(*vector)
    return tuple(v / length for v in vector)


def normal(a, b, c):
    x, y, z = (v - u for u, v in zip(a, b))
    i, j, k = (v - u for u, v in zip(a, c))
    return unit((y*k-z*j, z*i-x*k, x*j-y*i))


def model(joints, female):
    surfaces = {key: ([], [], [], [], []) for key in PALETTE}

    def loft(mat, bone, rows, n=16, folds=0):
        # Each ring is (height, half-width, depth radius, x, z), bottom first.
        pos, normals, uv, bones, indices = surfaces[mat]
        first = len(pos)
        for r, (y, w, d, x, z) in enumerate(rows):
            for i in range(n):
                a = math.tau * i / n
                f = 1 + folds * math.cos(8*a)
                px, pz = x+w*math.sin(a)*f, z-d*math.cos(a)*f
                if bone == 'Head':
                    px, pz = px*.79, pz*.83
                    height = 1530 + (y-1530)*.87
                else:
                    height = y
                    if female and bone in ('Chest','Root','ArmL','ArmR'):
                        px *= .83 + .17 * max(0, min(1, (1120-y)/280))
                pos.append((px*.001, height*.001, pz*.001))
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
        x = sign*113
        loft(INK, leg, [(210,48,57,x,0),(330,63,69,x,0),(375,74,76,x,0),
                        (462,79,87,x,0),(640,84,95,x,0),(824,98,99,sign*98,0)])
        loft(BOOT, leg, [(0,65,121,x,-54),(32,68,129,x,-55),(67,64,126,x,-55),
                         (99,57,84,x,-21),(136,49,59,x,0),(275,63,70,x,0),(331,65,76,x,0)])
        loft(HAIR, leg, [(0,69,132,x,-54),(24,70,133,x,-54),(30,68,129,x,-54)])
        for y, w in ((127,55),(274,65),(314,68)):
            loft(GOLD if y==314 else INK, leg, [(y,w,w+9,x,0),(y+13,w+1,w+10,x,0)])
        # Layered sleeves, bound cuffs and gloves, attached to the original wrist.
        x = sign*331
        loft(JADE, arm, [(969,57,70,x,0),(1008,89,94,x,13),(1062,85,98,sign*309,9),
                         (1220,72,88,sign*268,0),(1295,63,74,sign*239,0)],24,.045)
        loft(INK, arm, [(1200,84,103,sign*268,0),(1260,85,105,sign*255,0),
                        (1300,80,95,sign*222,0),(1335,39,65,sign*185,0)])
        for y in (1202,1220):
            loft(GOLD, arm, [(y,86,106,sign*267,0),(y+6,86,106,sign*267,0)])
        loft(BOOT, arm, [(821,45,53,x,-10),(856,49,58,x,-9),(995,63,71,x,0),(1013,62,69,x,0)])
        for y, w in ((835,49),(958,63),(982,65)):
            loft(GOLD, arm, [(y,w,w+6,x,-4),(y+9,w,w+6,x,-4)])
        hand = 'WristR' if side=='R' and 'WristR' in joints else arm
        oval(SKIN, hand, x,778,-27,43,75,58)
        oval(SKIN, hand, x-sign*34,790,-60,17,38,25)
        if female:
            continue
        # Long open panels follow the legs, leaving room for the running stride.
        loft(INK,leg,[(224,83,153,sign*188,47),(784,68,140,sign*145,47)],24,.045)
        for y in (248,269):
            loft(GOLD,leg,[(y,83,153,sign*188,47),(y+6,83,153,sign*188,47)],24,.045)
        loft(JADE,leg,[(307,77,151,sign*185,39),(540,74,154,sign*172,32),
                       (856,61,114,sign*134,22)],24,.045)
    hem = 275 if female else 465
    loft(INK,'Root',[(hem,244,189,0,0),(658,228,168,0,0),(910,165,119,0,0)],40,.045)
    for y in (hem+14,hem+36):
        loft(GOLD,'Root',[(y,245,191,0,0),(y+6,245,191,0,0)],40,.045)
    loft(JADE,'Root',[(hem+61,243,194,0,0),(730,220,169,0,0),(920,162,120,0,0)],40,.04)
    loft(INK,'Chest',[(851,160,117,0,0),(1003,158,128,0,0),(1200,210,149,0,0),
                      (1297,225,124,0,0),(1343,139,105,0,0),(1357,78,75,0,0)],24)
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
    loft(BOOT,'Chest',[(840,193,151,0,0),(883,181,151,0,0),(946,175,145,0,0)])
    for y, w in ((851,193),(925,179)):
        loft(GOLD,'Chest',[(y,w,154,0,0),(y+10,w,154,0,0)])
    oval(GOLD,'Chest',0,895,-154,63,52,18)
    oval(JADE,'Chest',0,895,-169,38,36,15)
    loft(INK,'Root',[(388,26,10,135,-194),(670,33,12,83,-185),(855,38,18,53,-138)])
    oval(GOLD,'Root',120,452,-205,17,27,10)
    # Jaw, cheeks, swept hair and high knot.
    loft(SKIN,'Head',[(1381,29,53,0,-63),(1399,74,92,0,-37),(1448,113,126,0,-13),
                      (1510,131,136,0,-5),(1585,131,136,0,0),(1652,99,111,0,5)],32)
    loft(HAIR,'Head',[(1390,78,60,0,76),(1465,137,100,0,52),(1569,145,151,0,1),
                      (1635,138,140,0,2),(1680,96,105,0,12),(1703,43,61,0,23)],32,.016)
    oval(HAIR,'Head',0,1740,34,67,81,76,n=20)
    for y in (1681,1703):
        loft(GOLD,'Head',[(y,70,73,0,31),(y+12,71,74,0,31)])
    locks = 5 if female else 3
    for i in range(-locks,locks+1):
        loft(HAIR,'Head',[((570 if female else 828)+abs(i)*61,2,3,-119+35*i,264),(1040+abs(i)*42,19,16,-42+26*i,259),
                          (1290,25,26,22*i,223),(1510,22,30,19*i,180),(1735,15,38,11*i,68)],12)
    for s in (-1,1):
        if female:
            for petal in range(5):
                angle = math.tau*petal/5
                oval(JADE,'Head',s*(113+26*math.cos(angle)),1620+26*math.sin(angle),-84,16,17,12)
            oval(GOLD,'Head',s*113,1620,-92,14,14,10)
            loft(GOLD,'Head',[(1468,3,3,s*142,-65),(1620,4,4,s*122,-81)])
            oval(GOLD,'Head',s*142,1453,-65,9,21,9)
        loft(GOLD,'Head',[(1668,10,14,s*43,-27),(1708,15,10,s*48,-31),(1763,2,3,s*99,-12)])
        loft(JADE,'Head',[(952,4,4,-48+s*132,250),(1090,18,7,s*94,255),
                          (1430,16,6,s*65,184),(1693,11,14,s*42,79)])
        oval(SKIN,'Head',s*124,1476,3,22,40,19)
        loft(HAIR,'Head',[(1401,3,3,s*125,-70),(1495,14,18,s*115,-82),
                          (1583,30,44,s*105,-69),(1647,32,39,s*78,-67)])
        loft(HAIR,'Head',[(1514,2,2,s*106,-111),(1580,34,22,s*77,-123),
                          (1640,40,27,s*41,-106),(1664,27,20,0,-81)])
        oval(GOLD,'Head',s*49,1502,-127,26,10,13,4*s)
        oval(HAIR,'Head',s*49,1504,-136,14,12,7)
        oval(GOLD,'Head',s*43,1509,-143,3,3,2,n=8)
        if female:
            loft(HAIR,'Head',[(1531,4,4,s*23,-139),(1536,24,6,s*48,-132),(1541,8,5,s*78,-112)],10)
        else:
            loft(HAIR,'Head',[(1527,6,4,s*19,-139),(1537,22,7,s*47,-132),(1548,11,5,s*80,-112)],10)
    loft(HAIR,'Head',[(1533,2,2,-34,-153),(1587,23,14,-7,-150),(1646,30,13,37,-113)])
    loft(SKIN,'Head',[(1461,12,12,0,-139),(1470,16,19,0,-139),(1517,6,8,0,-132)],12)
    oval(BOOT,'Head',0,1434,-138,29,3,4)
    return surfaces


def rebuild(path, female=False):
    """Replace just the body streams, retaining Blender's animation and skin data."""
    raw = path.read_bytes()
    end = 20 + struct.unpack_from('<I',raw,12)[0]
    gltf = json.loads(raw[20:end])
    views = gltf['bufferViews']
    streams = [raw[end+8+v['byteOffset']:end+8+v['byteOffset']+v['byteLength']] for v in views]
    joints = [gltf['nodes'][i]['name'] for i in gltf['skins'][0]['joints']]
    parts = model(joints, female)
    palette = BLOSSOM if female else PALETTE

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
            rgb = bytes.fromhex(palette[name])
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
    if female:
        path = path.with_name('blossom.glb')
    path.write_bytes(header + meta + struct.pack('<I4s',len(binary),b'BIN\0') + binary)
    print(path.stem, 'body triangles:',sum(len(p[-1])//3 for p in parts.values()))


if __name__ == '__main__':
    directory = Path(__file__).resolve().parents[1]/'assets/models/characters'
    rebuild(directory/'fang_chen.glb')
    rebuild(directory/'fang_chen.glb', female=True)
    rebuild(directory/'cao_bin.glb')
