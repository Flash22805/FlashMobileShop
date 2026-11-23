"""Blender round-trip inspection: reopen sources and independently import GLBs."""
import bpy
import json
import math
from pathlib import Path
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[2]
report={}
for name in ('phone','shop','customer'):
    bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/source'/f'{name}.blend'))
    source_names={o.name for o in bpy.context.scene.objects if o.type=='MESH'}
    source_meshes=len(source_names)
    assert source_meshes>0 and bpy.context.scene.camera
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(ROOT/'assets/models'/f'{name}.glb'))
    bone_shapes={p.custom_shape for o in bpy.context.scene.objects if o.type=='ARMATURE'
                 for p in o.pose.bones if p.custom_shape}
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and o not in bone_shapes]
    assert len(meshes)==source_meshes,(name,len(meshes),source_meshes)
    assert source_names=={o.name for o in meshes},(name,'node names changed')
    points=[o.matrix_world@Vector(v) for o in meshes for v in o.bound_box]
    lo=[min(p[i] for p in points) for i in range(3)]
    hi=[max(p[i] for p in points) for i in range(3)]
    size=[hi[i]-lo[i] for i in range(3)]
    assert all(math.isfinite(v) for v in lo+hi+size)
    if name=='phone':
        assert .073<size[0]<.079 and .155<size[1]<.159 and .008<size[2]<.012,size
    if name=='customer':
        assert 1.6<size[2]<1.9,size
        assert any(o.type=='ARMATURE' for o in bpy.context.scene.objects)
    report[name]={'source_reopened':True,'glb_reimported':True,'meshes':len(meshes),
                  'importer_bone_gizmos_excluded':[o.name for o in bone_shapes],
                  'bounds_min_blender_m':lo,'bounds_max_blender_m':hi,'size_blender_m':size}
    print('ROUNDTRIP',name,json.dumps(report[name]))
(ROOT/'assets/source/roundtrip_validation.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
