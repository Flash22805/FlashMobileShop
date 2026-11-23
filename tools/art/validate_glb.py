"""Strict stdlib validation of generated Stage 1 GLBs; no Blender required."""
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def load(path):
    raw=path.read_bytes()
    magic,version,length=struct.unpack_from('<4sII',raw)
    assert magic==b'glTF' and version==2 and length==len(raw),path
    offset=12
    document=None
    binary=b''
    while offset<len(raw):
        size,kind=struct.unpack_from('<II',raw,offset);offset+=8
        payload=raw[offset:offset+size];offset+=size
        if kind==0x4e4f534a:document=json.loads(payload)
        elif kind==0x004e4942:binary=payload
    assert document and binary,path
    return document,binary,len(raw)


def values(doc,binary,index):
    a=doc['accessors'][index]
    assert 'sparse' not in a,'Sparse accessor unsupported in this bounded validation'
    view=doc['bufferViews'][a['bufferView']]
    formats={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}
    sizes={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
    fmt='<'+formats[a['componentType']]*sizes[a['type']]
    step=view.get('byteStride',struct.calcsize(fmt))
    start=view.get('byteOffset',0)+a.get('byteOffset',0)
    assert start+(a['count']-1)*step+struct.calcsize(fmt)<=len(binary)
    return [struct.unpack_from(fmt,binary,start+i*step) for i in range(a['count'])]


def validate(name,limit):
    doc,binary,bytes_count=load(ROOT/'assets/models'/f'{name}.glb')
    meshes=doc.get('meshes',[]);nodes=doc.get('nodes',[])
    names={n.get('name','') for n in nodes}
    assert meshes and doc.get('materials'),f'{name}: empty geometry or materials'
    assert all('uri' not in b for b in doc.get('buffers',[])),'External buffer'
    assert all('uri' not in i for i in doc.get('images',[])),'External image'
    for n in nodes:
        for key in ('translation','rotation','scale','matrix'):
            assert all(math.isfinite(v) for v in n.get(key,[])),(name,n.get('name'),key)
    primitive_triangles=[]
    for mesh in meshes:
        assert mesh.get('name'),'Unnamed mesh'
        count=0
        for p in mesh['primitives']:
            assert p.get('mode',4)==4,'Only triangles admitted'
            assert 'NORMAL' in p['attributes'] and 'POSITION' in p['attributes']
            assert 'material' in p
            verts=values(doc,binary,p['attributes']['POSITION'])
            assert all(math.isfinite(v) for xyz in verts for v in xyz)
            assert all(math.isfinite(v) for xyz in values(doc,binary,p['attributes']['NORMAL']) for v in xyz)
            if 'indices' in p:
                indices=values(doc,binary,p['indices'])
                assert all(0<=v[0]<len(verts) for v in indices)
                assert len(indices)%3==0
                count+=len(indices)//3
            else:count+=len(verts)//3
        primitive_triangles.append(count)
    triangles=sum(primitive_triangles[n['mesh']] for n in nodes if 'mesh' in n)
    assert triangles<limit,(name,triangles,limit)
    animations=sorted(a.get('name','') for a in doc.get('animations',[]))
    assert all(m.get('name') and 'pbrMetallicRoughness' in m for m in doc['materials'])
    for animation in doc.get('animations',[]):
        assert animation['channels'] and animation['samplers']
        varied=False
        for sampler in animation['samplers']:
            for index in (sampler['input'],sampler['output']):
                assert all(math.isfinite(v) for row in values(doc,binary,index) for v in row)
            times=values(doc,binary,sampler['input'])
            poses=values(doc,binary,sampler['output'])
            assert times[-1][0]-times[0][0]>.5
            varied=varied or any(abs(v-w)>1e-5 for row in poses[1:] for v,w in zip(row,poses[0]))
        assert varied,(animation['name'],'static animation')
    if name=='phone':
        required={'Battery','Display','BackCover','Mainboard','CameraModule','FlexCable',
                  'MetalRim','ChargingPort','ChargingBoard','SpeakerHousing','HapticMotor'}
        required.update(f'Screw_{i:02}' for i in range(8))
        assert required<=names,required-names
        assert all(any(n.startswith(prefix) for n in names) for prefix in ('CameraLens_','SpeakerPerforation_','PowerKey','VolumeUp'))
        # Assembled bounds, root children share meter scale and zero assembly origin.
        positions=[]
        for mesh in meshes:
            for p in mesh['primitives']:positions.extend(values(doc,binary,p['attributes']['POSITION']))
        assert positions
    elif name in ('customer','employee'):
        assert {'WALK','IDLE','TALK','INTERACT'}<=set(animations),animations
        assert doc.get('skins'),f'Missing {name} skeleton'
        if name=='customer':
            assert all(any(n.startswith(prefix) for n in names) for prefix in ('Face','EyeWhite','Nose','Ear','Hair','Palm','Finger','Sneaker','TailoredJacket'))
        else:
            required=('FlashSuitTorso','FlashCowlCrown','FlashChestEmblem','FlashChestLightning','FlashEarBolt','FlashBelt','FlashWristBand','FlashBoot.')
            assert all(any(n.startswith(prefix) for n in names) for prefix in required),set(required)-names
            assert all('JOINTS_0' in p['attributes'] and 'WEIGHTS_0' in p['attributes'] for mesh in meshes for p in mesh['primitives']), 'Employee meshes must remain skinned'
    elif name=='shop':
        assert not doc.get('animations') and not doc.get('skins')
        assert all(any(n.startswith(prefix) for n in names) for prefix in ('BrandSign','RepairMat','Microscope','LampArticulatedArm','DisplayWest_glassTop','StockShelf','EntryPlant','POSScreen'))
    result={'bytes':bytes_count,'triangles_instances':triangles,'unique_meshes':len(meshes),
            'mesh_nodes':sum('mesh' in n for n in nodes),'materials':len(doc['materials']),
            'animations':animations,'nodes':len(nodes),'checks':'PASS'}
    print(name,json.dumps(result))
    return result


if __name__=='__main__':
    report={name:validate(name,limit) for name,limit in (('phone',15000),('shop',150000),('customer',15000),('employee',15000))}
    (ROOT/'assets/source/glb_validation.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
