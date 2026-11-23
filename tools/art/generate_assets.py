"""Original FlashMobile Shop Stage 1 assets. Blender 4.5+, no external inputs.

Run: .tools/blender-4.5.16/blender.exe -b -t 4 --python tools/art/generate_assets.py
All dimensions in meters. Blender Z up; glTF exporter converts to Y up.
"""
from __future__ import annotations

import bpy
import json
import math
import random
import sys
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
MODEL = ROOT / 'assets/models'
SOURCE = ROOT / 'assets/source'
PREVIEW = ROOT / 'docs/previews'
for directory in (MODEL, SOURCE, PREVIEW):
    directory.mkdir(parents=True, exist_ok=True)
random.seed(28)
STATS = {}
M = {}
FONT = None
ARGS = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
NO_RENDER = '--no-render' in ARGS


def material(name, color, metal=0, rough=.4, alpha=1, transmission=0, emission=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, alpha)
    mat.use_nodes = True
    p = mat.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (*color, alpha)
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = rough
    p.inputs['Alpha'].default_value = alpha
    p.inputs['Transmission Weight'].default_value = transmission
    p.inputs['IOR'].default_value = 1.46
    if emission:
        p.inputs['Emission Color'].default_value = (*color, 1)
        p.inputs['Emission Strength'].default_value = emission
    if alpha < 1:
        mat.surface_render_method = 'DITHERED'
        mat.use_transparent_shadow = True
    M[name] = mat
    return mat


def palette():
    material('Navy enamel', (.022, .047, .085), .25, .32)
    material('Champagne brushed metal', (.61, .45, .27), .75, .28)
    material('Walnut', (.24, .105, .052), 0, .38)
    material('Walnut light', (.37, .185, .088), 0, .42)
    material('Porcelain warm', (.65, .67, .65), 0, .58)
    material('Grout', (.26, .31, .33), 0, .8)
    material('Plaster', (.72, .76, .74), 0, .83)
    material('Cobalt blue', (.025, .25, .69), .22, .27)
    material('Ice blue LED', (.15, .65, 1), .1, .23, emission=2)
    material('Warm LED', (1, .76, .42), 0, .25, emission=3)
    material('Glass clear', (.52, .79, .83), .05, .1, .13, .65)
    material('Glass edge', (.2, .58, .65), .25, .2, .62, .25)
    material('Graphite rubber', (.022, .03, .04), 0, .75)
    material('Paper ivory', (.89, .85, .73), 0, .6)
    material('Phone silver titanium', (.53, .6, .65), .86, .24)
    material('Phone midnight ceramic', (.045, .105, .16), .3, .23)
    material('Screen black glass', (.004, .012, .023), .23, .13)
    material('Display blue', (.025, .23, .58), .12, .2, emission=.3)
    material('Screen white UI', (.83, .93, 1), 0, .8, emission=1)
    material('Optical lens', (.028, .095, .13), .68, .09)
    material('Lens coating', (.08, .3, .47), .65, .1)
    material('Mainboard green', (.025, .16, .105), .18, .45)
    material('Battery foil', (.18, .22, .25), .65, .4)
    material('Flex copper', (.56, .25, .055), .6, .34)
    material('Skin warm', (.66, .36, .22), 0, .56)
    material('Hair espresso', (.047, .024, .019), 0, .7)
    material('Fabric navy', (.035, .09, .15), 0, .84)
    material('Fabric olive', (.16, .22, .16), 0, .9)
    material('Flash suit red', (.56, .018, .035), 0, .67)
    material('Flash suit shadow', (.23, .009, .023), 0, .72)
    material('Flash gold', (.92, .48, .055), .48, .29)
    material('Flash emblem white', (.94, .94, .86), .04, .3)
    material('Shoe chalk', (.72, .76, .73), 0, .68)
    material('Eye white', (.89, .91, .86), 0, .4)
    material('Iris brown', (.11, .055, .02), 0, .4)
    material('Leaves jade', (.045, .24, .13), 0, .58)
    material('Leaves sage', (.18, .38, .2), 0, .6)
    material('Terracotta', (.45, .2, .12), 0, .8)
    # Small procedural, baked-independent wood grain for source/render. GLB keeps PBR base.
    for name in ('Walnut', 'Walnut light'):
        nt = M[name].node_tree
        tex = nt.nodes.new('ShaderNodeTexNoise')
        tex.inputs['Scale'].default_value = 4
        tex.inputs['Detail'].default_value = 2
        coord = nt.nodes.new('ShaderNodeTexCoord')
        mapping = nt.nodes.new('ShaderNodeVectorMath')
        mapping.operation = 'MULTIPLY'
        mapping.inputs[1].default_value = (3, 65, 6)
        nt.links.new(coord.outputs['Generated'], mapping.inputs[0])
        nt.links.new(mapping.outputs[0], tex.inputs['Vector'])
        bump = nt.nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = .12
        bump.inputs['Distance'].default_value = .012
        nt.links.new(tex.outputs['Fac'], bump.inputs['Height'])
        nt.links.new(bump.outputs[0], nt.nodes['Principled BSDF'].inputs['Normal'])


def reset():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.resolution_percentage = 100
    scene.world.color = (.25, .25, .25)
    scene.view_settings.view_transform = 'AgX'
    scene.render.film_transparent = False
    scene.render.fps = 24


def finish(obj, name, mat, bevel=0):
    obj.name = name
    obj.data.materials.append(M[mat])
    if bevel:
        mod = obj.modifiers.new('Manufactured edge radii', 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if obj.type == 'MESH':
        for p in obj.data.polygons:
            p.use_smooth = True
        # Explicit split normals preserve planes and rounded edges in glTF.
        mod = obj.modifiers.new('Weighted corner normals', 'WEIGHTED_NORMAL')
        mod.keep_sharp = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def box(name, loc, size, mat, bevel=.01):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, name, mat, min(bevel, min(size) * .24))


def sphere(name, loc, scale, mat, seg=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1, location=loc)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, name, mat)


def cylinder(name, loc, radius, depth, mat, vertices=16, rot=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    o = bpy.context.object
    if rot:
        o.rotation_euler = rot
    return finish(o, name, mat, 0 if depth < radius*.5 else min(radius * .12, depth * .16))


def rod(name, a, b, radius, mat, vertices=10):
    a, b = Vector(a), Vector(b)
    o = cylinder(name, (a + b) * .5, radius, (b - a).length, mat, vertices)
    o.rotation_euler = (b - a).to_track_quat('Z', 'Y').to_euler()
    return o


def text_mesh(name, text, loc, size, mat, rot=(math.pi / 2, 0, 0)):
    curve = bpy.data.curves.new(name, 'FONT')
    curve.body = text
    curve.font = FONT
    curve.align_x = 'CENTER'
    curve.align_y = 'CENTER'
    curve.size = size
    curve.extrude = size * .008 if name == 'BrandSign' else 0
    curve.bevel_depth = 0
    curve.resolution_u = 2
    o = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(o)
    o.location, o.rotation_euler = loc, rot
    o.data.materials.append(M[mat])
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target='MESH')
    if name.startswith(('Lock','BackBrand','BackModel','BatterySafety')):
        o.visible_shadow = False
    o.select_set(False)
    return o


def parent_keep(obj, parent):
    matrix = obj.matrix_world.copy()
    obj.parent = parent
    obj.matrix_world = matrix


def empty(name, loc=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.location = loc
    return o


def camera(loc, target, ortho, name='PresentationCamera'):
    bpy.ops.object.camera_add(location=loc)
    o = bpy.context.object
    o.name = name
    o.rotation_euler = (Vector(target) - o.location).to_track_quat('-Z', 'Y').to_euler()
    o.data.type = 'ORTHO'
    o.data.ortho_scale = ortho
    bpy.context.scene.camera = o
    return o


def light(name, loc, power, size, color=(1, .89, .74), target=(0, 0, 0)):
    bpy.ops.object.light_add(type='AREA', location=loc)
    o = bpy.context.object
    o.name = name
    o.data.energy, o.data.shape, o.data.size, o.data.color = power, 'DISK', size, color
    o.rotation_euler = (Vector(target) - o.location).to_track_quat('-Z', 'Y').to_euler()
    return o


def render(name, width=1200, height=1000):
    if NO_RENDER:
        return
    s = bpy.context.scene
    s.render.resolution_x, s.render.resolution_y = width, height
    s.render.filepath = str(PREVIEW / (name + '.png'))
    bpy.ops.render.render(write_still=True)


def export(name):
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
    mats = sorted({m.name for o in meshes for m in o.data.materials if m})
    STATS[name] = {'triangles_source': tris, 'mesh_objects': len(meshes), 'materials': mats,
                   'material_count': len(mats), 'blender': bpy.app.version_string}
    (SOURCE/(name+'_stats.json')).write_text(json.dumps(STATS[name],indent=2),encoding='utf-8')
    limit=150000 if name=='shop' else 15000
    if tris>=limit:
        print('LARGEST_MESHES',sorted([(o.name,sum(len(p.vertices)-2 for p in o.data.polygons)) for o in meshes],key=lambda item:-item[1])[:20])
    assert tris<limit, f'{name}: {tris} triangles exceeds {limit}'
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.context.scene.objects:
        if o.type in {'MESH', 'ARMATURE', 'EMPTY'}:
            o.select_set(True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / (name + '.blend')))
    bpy.ops.export_scene.gltf(filepath=str(MODEL / (name + '.glb')), export_format='GLB',
        use_selection=True, export_apply=True, export_yup=True, export_animations=True,
        export_animation_mode='NLA_TRACKS', export_force_sampling=True,
        export_frame_range=False, export_cameras=False, export_lights=False,
        export_extras=True, export_texcoords=True)
    print('ASSET_STATS', name, json.dumps(STATS[name]))


def rounded_phone_part(name, z, w, h, d, radius, mat):
    # True rounded outline, not merely chamfered cube. Six arc steps per corner.
    verts = []
    for zz in (-d / 2, d / 2):
        for cx, cy, start in ((w/2-radius, h/2-radius, 0), (-w/2+radius, h/2-radius, 90),
                              (-w/2+radius, -h/2+radius, 180), (w/2-radius, -h/2+radius, 270)):
            for i in range(7):
                t = math.radians(start + i * 15)
                verts.append((cx + radius * math.cos(t), cy + radius * math.sin(t), zz))
    n = len(verts) // 2
    faces = [tuple(reversed(range(n))), tuple(range(n, n*2))]
    faces.extend((i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(o)
    o.location.z = z
    return finish(o, name, mat, .00018)


def phone_rim():
    verts=[]
    for w,h,r,z in ((.074,.156,.009,-.0038),(.074,.156,.009,.0038),
                     (.069,.151,.0065,-.0038),(.069,.151,.0065,.0038)):
        for cx,cy,start in ((w/2-r,h/2-r,0),(-w/2+r,h/2-r,90),(-w/2+r,-h/2+r,180),(w/2-r,-h/2+r,270)):
            for i in range(7):
                t=math.radians(start+i*15)
                verts.append((cx+r*math.cos(t),cy+r*math.sin(t),z))
    faces=[]
    n=28
    for a,b in ((0,1),(1,3),(3,2),(2,0)):
        for i in range(n):
            j=(i+1)%n
            faces.append((a*n+i,a*n+j,b*n+j,b*n+i))
    mesh=bpy.data.meshes.new('Hollow CNC rim')
    mesh.from_pydata(verts,[],faces);mesh.update()
    o=bpy.data.objects.new('MetalRim',mesh);bpy.context.collection.objects.link(o)
    return finish(o,'MetalRim','Phone silver titanium',.00018)


def phone():
    reset()
    root = empty('AstraOne_RepairAssembly')
    root['family'] = 'Astra One; original fictional 6.1-inch serviceable phone'
    root['dimensions_m'] = '0.074 x 0.156 x 0.008 body; lens protrusion 0.0014'
    root['repair_sequence'] = 'BackCover > Screw_00..07 > FlexCable > Battery; Display independent service part'
    phone_rim()
    # Internal cavity is represented with a thin dark liner and visible separated service parts.
    rounded_phone_part('ChassisInterior', .0017, .069, .151, .0005, .0065, 'Graphite rubber')
    rounded_phone_part('Display', .00365, .072, .154, .0007, .0085, 'Screen black glass')
    rounded_phone_part('DisplayActiveArea', .00403, .068, .147, .00012, .007, 'Display blue')
    rounded_phone_part('DisplayWallpaper', .004105, .065, .084, .00004, .012, 'Cobalt blue')
    rounded_phone_part('DisplayIsland', .00418, .021, .0057, .0001, .0028, 'Screen black glass').location.y = .063
    for x in (-.005, .005):
        cylinder('FrontCamera' if x<0 else 'FaceSensor', (x, .063, .0043), .0011, .0001, 'Optical lens', 16)
    text_mesh('LockClock', '09:41', (0, .038, .00422), .012, 'Screen white UI', rot=(0,0,0))
    text_mesh('LockDate', 'MONDAY  23', (0, .025, .00422), .0032, 'Screen white UI', rot=(0,0,0))
    rounded_phone_part('GestureBar', .0042, .021, .0011, .00004, .0005, 'Paper ivory').location.y = -.067
    rounded_phone_part('BackCover', -.0037, .072, .154, .0006, .0086, 'Phone midnight ceramic')
    camera_plate = rounded_phone_part('CameraModule', -.0044, .029, .039, .0012, .006, 'Phone midnight ceramic')
    camera_plate.location.x, camera_plate.location.y = -.018, .049
    for i, (x, y) in enumerate(((-.025,.058),(-.011,.046),(-.025,.033))):
        cylinder(f'CameraRing_{i}', (x,y,-.00515), .0062, .0012, 'Phone silver titanium', 24)
        cylinder(f'CameraLens_{i}', (x,y,-.00579), .0049, .00015, 'Optical lens', 24)
        cylinder(f'CameraOptic_{i}', (x,y,-.0059), .0027, .0001, 'Lens coating', 20)
        cylinder(f'CameraPupil_{i}', (x,y,-.00598), .0013, .00005, 'Screen black glass', 16)
    cylinder('CameraFlash', (-.011,.064,-.0052), .0023, .0003, 'Paper ivory', 16)
    text_mesh('BackBrand', 'ASTRA', (0,-.021,-.00404), .008, 'Phone silver titanium', rot=(math.pi,0,0))
    text_mesh('BackModel', 'ONE  /  01', (0,-.055,-.00404), .003, 'Phone silver titanium', rot=(math.pi,0,0))
    rounded_phone_part('Battery', -.0005, .046, .079, .0037, .002, 'Battery foil').location.y = -.019
    text_mesh('BatterySafetyLabel', 'ASTRA\nLi-ion  4100 mAh\n+   SERVICE   -', (0,-.018,-.0024), .004, 'Paper ivory', rot=(math.pi,0,0))
    rounded_phone_part('Mainboard', -.0001, .063, .034, .0025, .003, 'Mainboard green').location.y = .052
    for i in range(4):
        box('MainboardShield_'+str(i), (-.02+i*.013,.054,-.0015), (.01,.022,.0007), 'Phone silver titanium',.0005)
        for j in range(3):
            box(f'BoardConnector_{i}_{j}',(-.02+i*.013,.034+j*.002,-.0014),(.007,.0007,.0004),'Champagne brushed metal',.0001)
    box('ChargingBoard',(0,-.062,-.0001),(.057,.012,.002),'Mainboard green',.001)
    box('SpeakerHousing',(.018,-.052,-.001),(.019,.015,.002),'Graphite rubber',.001)
    box('HapticMotor',(-.018,-.052,-.001),(.02,.008,.002),'Phone silver titanium',.001)
    flex = box('FlexCable',(.026,-.012,-.0024),(.006,.081,.00018),'Flex copper',.0001)
    flex['disconnect_before_battery'] = True
    for y in (-.047,.026):
        box('FlexConnector',(.026,y,-.0027),(.009,.004,.0005),'Champagne brushed metal',.0002)
    for i,(x,y) in enumerate(((-.029,-.065),(.029,-.065),(-.029,.015),(.029,.015),(-.029,.067),(.029,.067),(-.029,-.028),(.029,-.028))):
        cylinder(f'Screw_{i:02}',(x,y,-.00285),.0011,.0008,'Phone silver titanium',12)
        box(f'ScrewSlot_{i:02}',(x,y,-.00329),(.0013,.00025,.00004),'Screen black glass',.00002)
    for i in range(6):
        for s in (-1,1):
            cylinder(f'SpeakerPerforation_{s}_{i}', (s*(.013+i*.0028),-.07802,0),.0006,.0002,'Screen black glass',10,rot=(math.pi/2,0,0))
    port=box('ChargingPort',(0,-.07805,0),(.009,.0004,.0027),'Graphite rubber',.001)
    box('ChargingPortTongue',(0,-.07829,0),(.0055,.00018,.00065),'Champagne brushed metal',.00015)
    for name,x,y,h in (('PowerKey',.037,.024,.017),('VolumeUp',-.037,.03,.012),('VolumeDown',-.037,.012,.012)):
        box(name,(x,y,0),(.0012,h,.0026),'Phone silver titanium',.0005)
    for x in (-.0371,.0371):
        for y in (-.056,.056):
            box('AntennaBreak',(x,y,0),(.0002,.001,.006),'Paper ivory',.00004)
    # Logical ownership: repair children move with their removable parent.
    for o in list(bpy.context.scene.objects):
        if o.type=='MESH':
            p = root
            if o.name.startswith(('CameraRing','CameraLens','CameraOptic','CameraPupil','CameraFlash')):
                p=camera_plate
            elif o.name.startswith(('DisplayActive','DisplayWallpaper','DisplayIsland','Lock','Gesture','FrontCamera','FaceSensor')):
                p=bpy.data.objects['Display']
            elif o.name.startswith(('BackBrand','BackModel')):
                p=bpy.data.objects['BackCover']
            elif o.name.startswith('BatterySafety'):
                p=bpy.data.objects['Battery']
            elif o.name.startswith(('MainboardShield','BoardConnector')):
                p=bpy.data.objects['Mainboard']
            elif o.name.startswith('FlexConnector'):
                p=flex
            elif o.name.startswith('ScrewSlot_'):
                p=bpy.data.objects[o.name.replace('ScrewSlot_','Screw_')]
            parent_keep(o,p)
    camera((.19,-.22,.29),(0,0,0),.225)
    light('Phone softbox',(.1,-.08,.35),8,.2,color=(.8,.9,1))
    light('Phone warm rim',(-.2,.12,.1),5,.15)
    light('Phone underside',(.1,.08,-.25),6,.18,color=(.65,.8,1))
    export('phone')
    render('phone_front',900,1100)
    cam=bpy.context.scene.camera
    cam.location=(.18,-.17,-.28)
    cam.rotation_euler=(Vector((0,0,0))-cam.location).to_track_quat('-Z','Y').to_euler()
    render('phone_back',900,1100)
    offsets={'BackCover':-.063,'CameraModule':-.068,'Battery':-.031,'Mainboard':-.024,'FlexCable':-.045}
    for name,off in offsets.items():
        bpy.data.objects[name].location.z += off
    bpy.data.objects['BackCover'].location.x += .105
    bpy.data.objects['BackCover'].location.y -= .032
    bpy.data.objects['CameraModule'].location.x += .105
    bpy.data.objects['CameraModule'].location.y += .019
    bpy.data.objects['Battery'].location.x -= .069
    bpy.data.objects['Mainboard'].location.y += .07
    flex.location.x += .04
    for o in list(bpy.context.scene.objects):
        if o.name.startswith('Screw_'):
            o.location.z -= .047
    cam.location=(.22,-.30,-.40)
    cam.rotation_euler=(Vector((0,0,-.026))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.40
    render('phone_exploded',1100,1100)


def display_phone(name, x, y, z, angle=0, color='Phone midnight ceramic'):
    # Compact merchandising LOD: distinct rim, screen, lens cluster, stand.
    group=empty(name,(x,y,z))
    parts=[]
    parts.append(box(name+'_rim',(0,0,0),(.074,.009,.156),'Phone silver titanium',.004))
    parts.append(box(name+'_screen',(0,-.005,0),(.066,.001,.144),'Display blue',.005))
    parts.append(box(name+'_island',(0,-.0057,.059),(.021,.001,.004),'Screen black glass',.001))
    parts.append(box(name+'_back',(0,.005,0),(.07,.001,.151),color,.004))
    for xx,zz in ((-.022,.056),(-.008,.041),(-.022,.026)):
        parts.append(cylinder(name+'_lens',(xx,.006,zz),.0055,.002,'Optical lens',12,rot=(math.pi/2,0,0)))
    for o in parts:
        o.parent=group
    group.rotation_euler=(math.radians(-13),0,angle)
    box(name+'_standBase',(x,y+.014,z-.085),(.1,.085,.012),'Paper ivory',.005)
    rod(name+'_standStem',(x,y+.02,z-.08),(x,y+.025,z-.01),.009,'Champagne brushed metal')


def cabinet(name, x, y, length=2.2):
    box(name+'_navyPlinth',(x,y,.14),(length,.8,.22),'Navy enamel',.045)
    box(name+'_walnutBase',(x,y,.45),(length-.05,.75,.42),'Walnut',.025)
    box(name+'_brassKick',(x,y-.403,.11),(length-.14,.018,.025),'Champagne brushed metal',.006)
    box(name+'_displayDeck',(x,y,.68),(length,.8,.045),'Paper ivory',.01)
    for sx in (-1,1):
        for sy in (-1,1):
            box(name+'_cornerUpright',(x+sx*(length/2-.025),y+sy*.375,.96),(.025,.025,.55),'Champagne brushed metal',.005)
    box(name+'_glassTop',(x,y,1.245),(length,.8,.012),'Glass clear',.003)
    box(name+'_glassFront',(x,y-.39,.96),(length-.04,.008,.54),'Glass clear',.002)
    box(name+'_glassBack',(x,y+.39,.96),(length-.04,.008,.54),'Glass clear',.002)
    for sx in (-1,1):
        box(name+'_glassEnd',(x+sx*(length/2-.01),y,.96),(.008,.77,.54),'Glass clear',.002)
    for sy in (-1,1):
        box(name+'_glassRim',(x,y+sy*.397,1.25),(length,.008,.016),'Glass edge',.002)
    for i in range(4):
        px=x+(i-1.5)*.42
        display_phone(name+f'_Astra{i}',px,y,.83,angle=(i-1.5)*.08)
        box(name+'_priceCard',(px,y-.18,.716),(.16,.085,.004),'Paper ivory',.002)
        text_mesh(name+'_price','ASTRA ONE',(px,y-.18,.719),.018,'Navy enamel',rot=(0,0,0))
    for sx in (-1,1):
        box(name+'_drawer',(x+sx*length*.24,y-.386,.46),(length*.44,.016,.28),'Walnut light',.015)
        box(name+'_handle',(x+sx*length*.24,y-.41,.52),(.22,.025,.016),'Champagne brushed metal',.006)
    box(name+'_underlight',(x,y-.39,.661),(length-.08,.015,.008),'Ice blue LED',.002)


def package(name, x,y,z, w=.16,h=.25, mat='Paper ivory'):
    box(name,(x,y,z+h/2),(w,.11,h),mat,.01)
    box(name+'_label',(x,y-.057,z+h*.5),(w*.7,.002,h*.62),'Navy enamel',.004)
    box(name+'_labelStripe',(x,y-.059,z+h*.5),(w*.45,.001,h*.04),'Ice blue LED',.001)


def plant(name,x,y,scale=1):
    cylinder(name+'_pot',(x,y,.22*scale),.22*scale,.4*scale,'Terracotta',20)
    cylinder(name+'_soil',(x,y,.425*scale),.19*scale,.018*scale,'Hair espresso',20)
    for i in range(7):
        theta=i*2.399
        h=(.9+(i%3)*.19)*scale
        tip=(x+math.cos(theta)*.24*scale,y+math.sin(theta)*.24*scale,h)
        rod(name+'_stem',(x,y,.42*scale),tip,.009*scale,'Leaves jade',6)
        for f in (0,1):
            center=Vector(tip)+Vector((math.cos(theta+f)*.09*scale,math.sin(theta+f)*.09*scale,-f*.17*scale))
            leaf=sphere(name+'_leaf',center,(.10*scale,.027*scale,.22*scale),'Leaves sage' if i%2 else 'Leaves jade',10,6)
            leaf.rotation_euler=(.35*math.sin(theta),.5*math.cos(theta),theta)


def desk():
    x,y=2.25,3.30
    box('RepairDesk_WalnutTop',(x,y,.96),(2.5,.92,.085),'Walnut light',.035)
    for xx in (x-1.04,x+1.04):
        box('RepairDesk_SteelLeg',(xx,y,.45),(.075,.73,.90),'Navy enamel',.025)
    box('RepairDesk_Drawer',(x+.76,y-.04,.73),(.65,.76,.3),'Navy enamel',.025)
    box('RepairDesk_DrawerPull',(x+.76,y-.45,.75),(.25,.03,.018),'Champagne brushed metal',.008)
    box('RepairMat',(x-.12,y-.09,1.012),(1.22,.63,.02),'Cobalt blue',.012)
    # Raised silicone screw/part compartments.
    for i in range(7):
        box('Mat_compartmentRim',(x-.65+i*.17,y+.13,1.029),(.15,.105,.014),'Navy enamel',.012)
        box('Mat_compartmentWell',(x-.65+i*.17,y+.13,1.037),(.125,.08,.002),'Cobalt blue',.006)
    display_phone('RepairDesk_Astra',x-.24,y-.12,1.10,angle=.3)
    # Tool tray with three different machined handles and tips.
    box('ToolTray',(x+.76,y-.17,1.025),(.47,.37,.026),'Graphite rubber',.025)
    for i in range(3):
        xx=x+.61+i*.14
        rod(f'DriverHandle_{i}',(xx,y-.29,1.065),(xx,y-.12,1.065),.022,'Cobalt blue',12)
        rod(f'DriverShaft_{i}',(xx,y-.12,1.065),(xx,y+.01,1.065),.005,'Phone silver titanium',10)
        for j in range(3):
            cylinder('DriverGrip', (xx,y-.25+j*.035,1.065),.024,.009,'Graphite rubber',12,rot=(math.pi/2,0,0))
    for dx in (0,.025):
        rod('PrecisionTweezers',(x+.63+dx,y-.32,1.105),(x+.72+dx*.2,y-.10,1.105),.004,'Phone silver titanium',6)
    # Articulated lamp with believable hinges and twin sprung arms.
    cylinder('LampBase',(x-1.0,y+.19,1.04),.15,.055,'Navy enamel',24)
    joints=[(x-1,y+.19,1.08),(x-1.07,y+.20,1.47),(x-.72,y+.13,1.75)]
    for i in range(2):
        for dx in (-.025,.025):
            a,b=Vector(joints[i]),Vector(joints[i+1]);a.x+=dx;b.x+=dx
            rod('LampArticulatedArm',a,b,.013,'Champagne brushed metal')
    for p in joints:
        cylinder('LampHinge',p,.035,.075,'Navy enamel',16,rot=(0,math.pi/2,0))
    rod('LampNeck',joints[-1],(x-.56,y+.10,1.7),.018,'Navy enamel')
    shade=cylinder('LampShade',(x-.53,y+.08,1.68),.13,.10,'Navy enamel',24)
    shade.rotation_euler=(0,.4,0)
    cylinder('LampDiffuser',(x-.55,y+.08,1.625),.115,.01,'Warm LED',24)
    # Stereo microscope: broad base, post, head, binocular eyepieces, objective.
    box('MicroscopeBase',(x+.84,y+.23,1.04),(.31,.28,.055),'Paper ivory',.035)
    rod('MicroscopePost',(x+.91,y+.28,1.07),(x+.91,y+.28,1.52),.025,'Phone silver titanium',16)
    box('MicroscopeCarriage',(x+.86,y+.18,1.43),(.15,.22,.12),'Paper ivory',.025)
    cylinder('MicroscopeObjective',(x+.82,y+.09,1.34),.045,.14,'Graphite rubber',16)
    for dx in (-.045,.045):
        rod('MicroscopeEyepiece',(x+.82+dx,y+.06,1.48),(x+.82+dx,y-.05,1.57),.025,'Graphite rubber',12)
    cylinder('MicroscopeFocus',(x+.97,y+.18,1.43),.045,.05,'Graphite rubber',16,rot=(0,math.pi/2,0))
    # Organizer and inspection screen on the service wall.
    box('RepairPegboard',(x,4.35,1.79),(2.56,.06,1.13),'Navy enamel',.025)
    for i in range(10):
        for j in range(4):
            cylinder('PegboardHole',(x-1.05+i*.23,4.313,1.40+j*.24),.012,.004,'Graphite rubber',8,rot=(math.pi/2,0,0))
    for i in range(4):
        xx=x-.9+i*.27
        box('OrganizerBin',(xx,4.17,1.48),(.22,.26,.14),'Cobalt blue',.018)
        rod('HangingDriver',(xx,4.27,1.79),(xx,4.27,2.07),.016,'Champagne brushed metal')
    box('RepairMonitor',(x+.72,4.255,1.96),(.74,.06,.44),'Graphite rubber',.025)
    box('RepairMonitorScreen',(x+.72,4.218,1.96),(.67,.006,.37),'Display blue',.008)
    text_mesh('RepairMonitorType','ASTRA\nDIAGNOSTICS',(x+.72,4.211,1.96),.065,'Paper ivory')
    text_mesh('ServiceLabel','PRECISION SERVICE',(x,4.302,2.48),.125,'Paper ivory')
    # Five-foot service stool with upholstered seat and foot ring.
    cylinder('StoolSeat',(x,y-.92,.66),.25,.09,'Navy enamel',24)
    rod('StoolPost',(x,y-.92,.14),(x,y-.92,.63),.04,'Phone silver titanium',16)
    for i in range(5):
        a=i*math.tau/5
        end=(x+math.cos(a)*.31,y-.92+math.sin(a)*.31,.10)
        rod('StoolFoot',(x,y-.92,.17),end,.024,'Navy enamel')
        sphere('StoolCaster',end,(.045,.045,.045),'Graphite rubber',10,6)


def shop():
    reset()
    box('ShopFoundation',(0,0,-.13),(8.25,9.25,.25),'Navy enamel',.07)
    box('FloorGrout',(0,0,.009),(8,9,.028),'Grout',.005)
    for i in range(16):
        for j in range(18):
            box(f'PorcelainTile_{i:02}_{j:02}',(-3.75+i*.5,-4.25+j*.5,.032),(.491,.491,.024),'Porcelain warm',.004)
    # Back and west walls; open south/east cutaway preserves a full usable 8x9m interior.
    box('BackWall',(0,4.5,1.58),(8.2,.20,3.16),'Plaster',.035)
    box('WestWall',(-4.08,.1,1.58),(.18,9,3.16),'Plaster',.03)
    for y in (-3.6,3.6):
        box('WestWalnutPilaster',(-3.96,y,1.55),(.12,.18,3.08),'Walnut',.02)
    box('BackNavyWainscot',(0,4.37,.52),(8,.09,.96),'Navy enamel',.018)
    box('BackBrassChairRail',(0,4.30,1.03),(7.96,.024,.025),'Champagne brushed metal',.005)
    box('WestNavyWainscot',(-3.95,0,.52),(.09,8.8,.96),'Navy enamel',.018)
    for x in (-3.92,3.92):
        box('BackCornerTrim',(x,4.36,1.63),(.055,.055,3.15),'Champagne brushed metal',.012)
    box('BackCornice',(0,4.34,3.13),(8.1,.22,.12),'Navy enamel',.025)
    box('WestCornice',(-3.96,.0,3.13),(.22,9,.12),'Navy enamel',.025)
    box('BackCoveLED',(0,4.20,3.07),(7.65,.025,.024),'Warm LED',.004)
    # Wide recessed storefront window on west wall.
    box('WindowRecess',(-3.955,-1.8,1.91),(.025,2.65,1.55),'Navy enamel',.02)
    box('WindowGlass',(-3.9,-1.8,1.91),(.016,2.44,1.34),'Glass clear',.005)
    for yy in (-3.1,-1.8,-.5):
        box('WindowMullion',(-3.87,yy,1.91),(.08,.055,1.53),'Champagne brushed metal',.008)
    for zz in (1.15,2.67):
        box('WindowFrame',(-3.87,-1.8,zz),(.08,2.66,.06),'Champagne brushed metal',.009)
    box('WindowSill',(-3.80,-1.8,1.12),(.33,2.85,.07),'Walnut',.018)
    # Entry portal at south; no giant glass pane obscures the cutaway presentation.
    for xx in (-1.0,1.0):
        box('EntryJamb',(xx,-4.4,1.35),(.095,.14,2.66),'Champagne brushed metal',.018)
    box('EntryLintel',(0,-4.4,2.69),(2.1,.14,.12),'Navy enamel',.018)
    box('DoorLeafFrame',(.92,-4.4,1.35),(.042,.06,2.57),'Navy enamel',.01)
    rod('EntryDoorPull',(.82,-4.48,1.02),(.82,-4.48,1.42),.018,'Champagne brushed metal',12)
    box('WelcomeMat',(0,-3.91,.06),(1.64,.73,.02),'Graphite rubber',.045)
    text_mesh('WelcomeType','FLASHMOBILE',(0,-3.9,.072),.11,'Paper ivory',rot=(0,0,0))
    # Signature central wall sign, with dimensional lettering and warm halo panel.
    box('BrandHalo',(-1.4,4.345,2.43),(4.38,.035,.9),'Warm LED',.08)
    box('BrandPanel',(-1.4,4.305,2.43),(4.3,.08,.84),'Navy enamel',.075)
    text_mesh('BrandSign','FLASHMOBILE SHOP',(-1.4,4.252,2.51),.30,'Paper ivory')
    text_mesh('BrandDescriptor','DEVICES  /  ACCESSORIES  /  REPAIR',(-1.4,4.249,2.21),.085,'Champagne brushed metal')
    # Signature slatted checkout, with POS tablet, till, scanner and bag storage.
    x,y=-1.0,2.73
    box('CheckoutBody',(x,y,.55),(2.2,.9,1.0),'Navy enamel',.06)
    for i in range(23):
        box('CheckoutWalnutFlute',(x-1.03+i*.094,y-.466,.56),(.042,.045,.87),'Walnut light',.014)
    box('CheckoutCounter',(x,y,1.09),(2.32,1.01,.10),'Paper ivory',.035)
    box('CheckoutBrassToe',(x,y-.48,.15),(2.14,.035,.035),'Champagne brushed metal',.01)
    box('TillDrawer',(x+.57,y,1.17),(.42,.43,.06),'Navy enamel',.015)
    cylinder('POSBase',(x-.42,y+.10,1.17),.13,.035,'Graphite rubber',20)
    rod('POSStem',(x-.42,y+.10,1.18),(x-.42,y+.10,1.43),.035,'Champagne brushed metal')
    pos=box('POSTablet',(x-.42,y+.05,1.5),(.47,.035,.30),'Navy enamel',.025)
    screen=box('POSScreen',(x-.42,y+.028,1.5),(.41,.004,.244),'Display blue',.01)
    text_mesh('POSScreenType','FLASH\nWELCOME',(x-.42,y+.024,1.5),.044,'Paper ivory')
    box('CardTerminal',(x+.58,y-.19,1.23),(.14,.24,.06),'Graphite rubber',.015)
    box('CardTerminalScreen',(x+.58,y-.22,1.267),(.11,.09,.004),'Display blue',.007)
    for i in range(3):
        package('CheckoutBag',x+.23+i*.18,y+.20,1.15,w=.14,h=.27)
    text_mesh('CheckoutFrontType','F / M',(x,y-.497,.65),.2,'Champagne brushed metal')
    cabinet('DisplayWest',-2.15,-1.20,2.55)
    cabinet('DisplayEast',1.65,-.70,2.55)
    # Mid-floor accessory island with sculpted corner radius and inset displays.
    box('AccessoryIslandPlinth',(.0,-2.65,.17),(1.4,.8,.26),'Navy enamel',.1)
    box('AccessoryIslandBody',(.0,-2.65,.58),(1.34,.74,.6),'Walnut',.08)
    box('AccessoryIslandTop',(.0,-2.65,.91),(1.5,.87,.07),'Paper ivory',.045)
    for i in range(5):
        package('IslandAccessory',-.48+i*.24,-2.65,.95,.15,.22,'Cobalt blue' if i%2 else 'Paper ivory')
    # West merchandising wall: floating shelves, packages, earbuds and headphone display.
    for row,z in enumerate((1.2,1.8,2.4)):
        box('WestAccessoryShelf',(-3.65,1.45,z),(.62,3.2,.055),'Walnut light',.016)
        box('WestShelfLED',(-3.32,1.45,z-.012),(.014,3.08,.012),'Ice blue LED',.002)
        for j in range(9):
            box('WallPackage',(-3.64,.14+j*.32,z+.18),(.11,.14,.26 if row!=1 else .32),'Paper ivory' if j%3 else 'Cobalt blue',.008)
            box('WallCartonBrand',(-3.578,.14+j*.32,z+.18),(.003,.10,.13),'Navy enamel',.001)
    text_mesh('WestWallType','CURATED ESSENTIALS',(-3.84,1.45,2.89),.14,'Navy enamel',rot=(math.pi/2,0,-math.pi/2))
    # Stock shelving in east service corner.
    for xx in (3.08,3.84):
        for yy in (1.28,2.22):
            box('StockShelfPost',(xx,yy,1.12),(.045,.045,2.12),'Navy enamel',.01)
    for z in (.16,.70,1.24,1.78,2.22):
        box('StockShelf',(3.46,1.75,z),(.83,1.02,.05),'Walnut',.015)
        if z<2:
            for j in range(3):
                package('StockBox',3.22+j*.23,1.63,z+.035,.19,.34,'Paper ivory')
    desk()
    plant('EntryPlant',3.31,-3.48,1.05)
    plant('CheckoutPlant',-3.15,3.52,.9)
    # Framed device artwork on left return, actual layered profile silhouette.
    box('ArtFrame',(-3.90,-3.65,2.08),(.05,.75,.98),'Champagne brushed metal',.025)
    box('ArtPrint',(-3.865,-3.65,2.08),(.008,.67,.9),'Navy enamel',.006)
    box('ArtDevice',(-3.85,-3.65,2.08),(.014,.31,.63),'Cobalt blue',.06)
    # Two suspended tracks and six detailed downlight fixtures, no ceiling in cutaway.
    for x in (-2.45,1.72):
        box('LightingTrack',(x,.05,3.32),(.055,6.7,.065),'Navy enamel',.014)
        for y in (-2.5,0,2.5):
            rod('TrackPendant',(x,y,3.31),(x,y,3.04),.013,'Champagne brushed metal')
            cylinder('SpotlightHousing',(x,y,3.01),.09,.17,'Navy enamel',16)
            cylinder('SpotlightLens',(x,y,2.918),.076,.012,'Warm LED',16)
    camera((12,-16,13),(0,.3,.65),14.4)
    light('Shop large softbox',(1,-3,9),1700,7,color=(.82,.9,1),target=(0,0,0))
    light('Shop warm bounce',(-4,-1,5),900,5,target=(0,1,1))
    light('Shop service fill',(3,3,5),750,4,color=(.65,.79,1),target=(1,2,1))
    export('shop')
    render('shop_hero',1500,1250)
    cam=bpy.context.scene.camera
    cam.location=(.5,-2.8,4.5)
    target=Vector((1.7,3.1,1.2))
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=4.7
    render('repair_bench',1200,1000)


def character(employee=False):
    asset_name = 'employee' if employee else 'customer'
    reset()
    # Single rigid-weighted skeleton: overlapping tailored shapes hide joint gaps.
    bpy.ops.object.armature_add(location=(0,0,0))
    rig=bpy.context.object
    rig.name='Customer_Rig'
    bpy.ops.object.mode_set(mode='EDIT')
    rig.data.edit_bones.remove(rig.data.edit_bones[0])
    skeleton={
        'Root':((0,0,0),(0,0,.2),None),
        'Pelvis':((0,0,.88),(0,0,1.02),'Root'),
        'Spine':((0,0,1.00),(0,0,1.36),'Pelvis'),
        'Head':((0,0,1.40),(0,0,1.73),'Spine'),
    }
    for side,sgn in (('L',1),('R',-1)):
        skeleton.update({
            'UpperArm.'+side:((sgn*.19,0,1.32),(sgn*.30,-.01,1.09),'Spine'),
            'Forearm.'+side:((sgn*.30,-.01,1.09),(sgn*.34,-.045,.88),'UpperArm.'+side),
            'Hand.'+side:((sgn*.34,-.045,.88),(sgn*.35,-.06,.78),'Forearm.'+side),
            'Thigh.'+side:((sgn*.105,0,.91),(sgn*.105,.015,.53),'Pelvis'),
            'Shin.'+side:((sgn*.105,.015,.53),(sgn*.105,0,.145),'Thigh.'+side),
            'Foot.'+side:((sgn*.105,0,.145),(sgn*.105,-.17,.09),'Shin.'+side),
        })
    for name,(head,tail,parent) in skeleton.items():
        b=rig.data.edit_bones.new(name);b.head=head;b.tail=tail
        if parent:b.parent=rig.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    def skin(o,bone):
        bpy.ops.object.select_all(action='DESELECT');o.select_set(True)
        bpy.context.view_layer.objects.active=o
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        vg=o.vertex_groups.new(name=bone)
        vg.add(list(range(len(o.data.vertices))),1,'REPLACE')
        mod=o.modifiers.new('CustomerSkeleton','ARMATURE');mod.object=rig
        o.parent=rig
        return o
    def s(name,loc,scale,mat,bone,seg=16,rings=10):
        return skin(sphere(name,loc,scale,mat,seg,rings),bone)
    def b(name,loc,size,mat,bone,bevel=.015):
        return skin(box(name,loc,size,mat,bevel),bone)
    def cloth(name,sections,mat,bone_a,bone_b=None,split=0):
        # Connected tailored volume; soft joint weights avoid the segmented mannequin look.
        verts=[];faces=[];segments=16
        for x,y,z,rx,ry in sections:
            for i in range(segments):
                angle=i*math.tau/segments
                verts.append((x+rx*math.cos(angle),y+ry*math.sin(angle),z))
        faces.append(tuple(reversed(range(segments))))
        for row in range(len(sections)-1):
            for i in range(segments):
                j=(i+1)%segments
                faces.append((row*segments+i,row*segments+j,(row+1)*segments+j,(row+1)*segments+i))
        faces.append(tuple((len(sections)-1)*segments+i for i in range(segments)))
        faces=[tuple(reversed(face)) for face in faces]
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
        o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o)
        finish(o,name,mat)
        ga=o.vertex_groups.new(name=bone_a)
        gb=o.vertex_groups.new(name=bone_b) if bone_b else None
        for row,(_,_,z,_,_) in enumerate(sections):
            w=max(0,min(1,(z-split+.065)/.13)) if bone_b else 1
            ids=list(range(row*segments,(row+1)*segments))
            if w:ga.add(ids,w,'REPLACE')
            if gb and w<1:gb.add(ids,1-w,'REPLACE')
        mod=o.modifiers.new('CustomerSkeleton','ARMATURE');mod.object=rig;o.parent=rig
        return o
    if employee:
        s('FlashSuitTorso',(0,.014,1.17),(.216,.112,.261),'Flash suit red','Spine',20,12)
        # Raised shoulder yoke seams and a continuous waist belt define the tailored suit.
        for sx in (-1,1):
            stripe=box('SuitShoulderSeam',(sx*.145,-.092,1.365),(.09,.012,.018),'Flash gold',.008)
            stripe.rotation_euler.y=sx*-.25;skin(stripe,'Spine')
        cloth('FlashSuitLegs',[(0,.008,.997,.174,.108),(0,.008,.973,.174,.108)],'Flash suit red','Pelvis')
        b('FlashBelt',(0,-.108,.985),(.35,.018,.055),'Flash gold','Pelvis',.018)
        b('FlashBeltCore',(0,-.121,.985),(.13,.012,.058),'Flash suit shadow','Pelvis',.014)
        b('FlashBuckle',(0,-.13,.985),(.045,.014,.043),'Flash gold','Pelvis',.009)
        # Sculpted lightning silhouette, extruded as authored polygon geometry.
        def bolt(name, cx, cz, width, height, mat, bone, y):
            outline=[(-.08,.50),(.25,.50),(.07,.08),(.38,.08),(-.22,-.50),(-.05,-.02),(-.34,-.02)]
            points=[(cx+x*width,cz+z*height) for x,z in outline]
            depth=.009; verts=[(x,y-depth/2,z) for x,z in points]+[(x,y+depth/2,z) for x,z in points]
            n=len(points); faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
            faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
            mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
            obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj);finish(obj,name,mat);skin(obj,bone)
            return obj
        emblem=cylinder('FlashChestEmblem',(0,-.108,1.245),.079,.014,'Flash emblem white',32,rot=(math.pi/2,0,0));skin(emblem,'Spine')
        bolt('FlashChestLightning',0,1.245,.112,.126,'Flash gold','Spine',-.124)
    else:
        s('TailoredJacket',(0,.014,1.17),(.216,.112,.261),'Fabric navy','Spine',20,12)
    if not employee:
        b('CottonShirt',(0,-.096,1.2),(.13,.026,.30),'Paper ivory','Spine',.015)
    for sx in (-1,1):
        if not employee:
            lapel=box('JacketLapel',(sx*.095,-.107,1.26),(.060,.025,.21),'Fabric navy',.012)
            lapel.rotation_euler.y=sx*-.20;skin(lapel,'Spine')
            b('JacketPocket',(sx*.137,-.103,1.1),(.075,.015,.075),'Fabric navy','Spine',.008)
            b('PocketPiping',(sx*.137,-.114,1.135),(.071,.008,.005),'Champagne brushed metal','Spine',.001)
    if not employee:
        for z in (1.08,1.17):
            o=cylinder('JacketButton',(.048,-.126,z),.009,.006,'Champagne brushed metal',12,rot=(math.pi/2,0,0));skin(o,'Spine')
    s('TrousersSeat',(0,.008,.91),(.176,.104,.13),'Flash suit red' if employee else 'Fabric olive','Pelvis')
    cloth('LeatherBelt',[(0,.008,.997,.174,.108),(0,.008,.973,.174,.108)],'Hair espresso','Pelvis')
    b('BeltBuckle',(0,-.108,.985),(.043,.012,.031),'Champagne brushed metal','Pelvis',.006)
    s('Neck',(0,0,1.415),(.061,.060,.096),'Skin warm','Head')
    s('Face',(0,-.008,1.585),(.123,.102,.155),'Skin warm','Head',24,16)
    if employee:
        # Sculpted Flash mask: each annular surface has a real eye aperture.
        s('FlashCowlCrown',(0,.015,1.692),(.133,.11,.078),'Flash suit red','Head',24,14)
        for sx in (-1,1):
            s('FlashCowlTemple',(sx*.108,-.008,1.588),(.035,.085,.105),'Flash suit red','Head',16,10)
            bolt('FlashEarBolt',sx*.122,1.63,.085,.13,'Flash gold','Head',-.087)

        def mask_surface_y(x,z):
            # Follow the underlying face ellipsoid, then lift the sculpt slightly above it.
            q=(x/.123)**2+((z-1.585)/.155)**2
            return -.008-.102*math.sqrt(max(.08,1-q))-.006

        # Connected outer/inner loops form a raised cowl around each unobstructed eye.
        for side,cx in (('L',.045),('R',-.045)):
            count=20; verts=[]
            for rx,rz in ((.059,.047),(.0365,.0275)):
                for i in range(count):
                    a=2*math.pi*i/count
                    x=cx+rx*math.cos(a); z=1.611+rz*math.sin(a)
                    verts.append((x,mask_surface_y(x,z),z))
            faces=[(i,(i+1)%count,(i+1)%count+count,i+count) for i in range(count)]
            mesh=bpy.data.meshes.new('FlashEyeMaskLoop.'+side);mesh.from_pydata(verts,[],faces);mesh.update()
            obj=bpy.data.objects.new('FlashEyeMaskLoop.'+side,mesh);bpy.context.collection.objects.link(obj)
            finish(obj,'FlashEyeMaskLoop.'+side,'Flash suit red');skin(obj,'Head')

        # The sculpted brow and nose bridge join both eye surrounds into one cowl.
        def mask_strip(name, outline):
            verts=[(x,mask_surface_y(x,z),z) for x,z in outline]
            mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],[tuple(range(len(verts)))]);mesh.update()
            obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj)
            finish(obj,name,'Flash suit red');skin(obj,'Head')
        mask_strip('FlashMaskBrowBridge',[
            (-.095,1.640),(-.065,1.659),(-.023,1.651),(0,1.635),(.023,1.651),(.065,1.659),(.095,1.640),
            (.080,1.623),(.057,1.634),(.027,1.637),(0,1.619),(-.027,1.637),(-.057,1.634),(-.080,1.623)])
        # Cheek wings flare into the existing temple cowl while leaving the lower face exposed.
        mask_strip('FlashMaskCheekJoin.L',[(.096,1.614),(.111,1.604),(.119,1.577),(.104,1.565),(.080,1.584)])
        mask_strip('FlashMaskCheekJoin.R',[(-.096,1.614),(-.111,1.604),(-.119,1.577),(-.104,1.565),(-.080,1.584)])
    for side,sgn in (('L',1),('R',-1)):
        s('Ear.'+side,(sgn*.122,.001,1.583),(.028,.025,.045),'Skin warm','Head',12,8)
        s('EarInner.'+side,(sgn*.137,-.014,1.583),(.010,.010,.027),'Terracotta','Head',10,6)
        s('EyeWhite.'+side,(sgn*.045,-.102,1.611),(.027,.012,.018),'Eye white','Head',14,8)
        s('Iris.'+side,(sgn*.044,-.113,1.611),(.012,.004,.012),'Iris brown','Head',12,8)
        s('Pupil.'+side,(sgn*.044,-.1165,1.612),(.0055,.002,.007),'Screen black glass','Head',10,6)
        s('EyeGlint.'+side,(sgn*.041,-.118,1.615),(.0028,.001,.003),'Eye white','Head',8,6)
        brow=box('Eyebrow.'+side,(sgn*.044,-.105,1.642),(.054,.012,.009),'Hair espresso',.004)
        brow.rotation_euler.y=sgn*-.10;skin(brow,'Head')
        cloth(('FlashSuitSleeve.' if employee else 'TailoredSleeve.')+side,[(sgn*.17,0,1.34,.059,.071),(sgn*.21,0,1.32,.075,.078),
            (sgn*.245,0,1.26,.069,.075),(sgn*.28,-.005,1.18,.061,.068),
            (sgn*.30,-.01,1.09,.055,.061),(sgn*.323,-.028,1.00,.049,.056),
            (sgn*.338,-.04,.89,.042,.048)],'Flash suit red' if employee else 'Fabric navy','UpperArm.'+side,'Forearm.'+side,1.09)
        if employee:
            cuff=cylinder('FlashWristBand.'+side,(sgn*.338,-.04,.895),.048,.036,'Flash gold',20);cuff.rotation_euler.x=math.pi/2;skin(cuff,'Forearm.'+side)
            s('FlashGlove.'+side,(sgn*.348,-.047,.835),(.044,.03,.063),'Flash suit shadow','Hand.'+side,12,8)
        else:
            b('ShirtCuff.'+side,(sgn*.338,-.04,.889),(.085,.093,.027),'Paper ivory','Forearm.'+side,.01)
            s('Palm.'+side,(sgn*.348,-.047,.835),(.041,.027,.058),'Skin warm','Hand.'+side,12,8)
        s('Palm.'+side,(sgn*.348,-.047,.835),(.041,.027,.058),'Skin warm','Hand.'+side,12,8)
        for i in range(4):
            s(f'Finger_{side}_{i}',(sgn*(.32+i*.018),-.056,.79),(.009,.015,.032+(1-abs(i-1.5)/2)*.007),'Flash suit shadow' if employee else 'Skin warm','Hand.'+side,8,6)
        s('Thumb.'+side,(sgn*.312,-.073,.837),(.015,.02,.032),'Flash suit shadow' if employee else 'Skin warm','Hand.'+side,10,6)
        cloth(('FlashSuitLeg.' if employee else 'TailoredTrouser.')+side,[(sgn*.105,.008,.94,.079,.086),(sgn*.105,.008,.83,.079,.083),
            (sgn*.105,.01,.70,.071,.078),(sgn*.105,.015,.53,.063,.068),
            (sgn*.105,.015,.40,.060,.065),(sgn*.105,.005,.24,.055,.061),
            (sgn*.105,0,.16,.052,.058)],'Flash suit red' if employee else 'Fabric olive','Thigh.'+side,'Shin.'+side,.53)
        if employee:
            boot=sphere('FlashBoot.'+side,(sgn*.105,-.057,.105),(.076,.151,.071),'Flash suit shadow',16,10);skin(boot,'Foot.'+side)
            band=cylinder('FlashBootCuff.'+side,(sgn*.105,-.01,.181),.057,.035,'Flash gold',20);skin(band,'Shin.'+side)
        else:
            b('TrouserCuff.'+side,(sgn*.105,.0,.175),(.106,.118,.052),'Fabric olive','Shin.'+side,.012)
            s('SneakerUpper.'+side,(sgn*.105,-.057,.101),(.071,.145,.067),'Shoe chalk','Foot.'+side)
        sole=rounded_phone_part(('FlashBootSole.' if employee else 'SneakerSole.')+side,.049,.143,.272,.031,.047,'Flash gold' if employee else 'Paper ivory')
        sole.location.x=sgn*.105;sole.location.y=-.062;skin(sole,'Foot.'+side)
        if not employee:
            b('ShoeHeelTab.'+side,(sgn*.105,.063,.105),(.065,.02,.06),'Cobalt blue','Foot.'+side,.008)
            for i in range(3):
                b('ShoeLace.'+side,(sgn*.105,-.075+i*.023,.159),(.068,.007,.005),'Paper ivory','Foot.'+side,.002)
    s('NoseBridge',(0,-.105,1.59),(.020,.022,.038),'Skin warm','Head',12,8)
    s('NoseTip',(0,-.127,1.572),(.022,.018,.017),'Skin warm','Head',12,8)
    s('Smile',(0,-.108,1.536),(.027,.003,.002),'Hair espresso','Head',16,6)
    s('LowerLip',(0,-.106,1.530),(.023,.003,.003),'Terracotta','Head',12,6)
    if not employee:
        # Swept textured hairstyle: a fitted crown and deliberate broad locks.
        s('HairCrown',(0,.018,1.692),(.127,.104,.068),'Hair espresso','Head',20,10)
        for i in range(7):
            x=-.102+i*.033
            lock=sphere('SweptHairLock',(x,-.034,1.704+math.sin(i*.5)*.014),(.040,.085,.039),'Hair espresso',12,8)
            lock.rotation_euler.z=-.35;skin(lock,'Head')
        for sx in (-1,1):
            s('Sideburn',(sx*.109,.010,1.635),(.024,.066,.052),'Hair espresso','Head',12,8)
    # Four independent action clips, loop-safe first/last poses. Angles are local bone rotations.
    def clip(name,frames,pose_at):
        rig.animation_data_create()
        action=bpy.data.actions.new(name)
        rig.animation_data.action=action
        for f in frames:
            for p in rig.pose.bones:
                p.rotation_mode='XYZ';p.rotation_euler=(0,0,0);p.location=(0,0,0)
            pose_at(f)
            for p in rig.pose.bones:
                p.keyframe_insert('rotation_euler',frame=f,group=p.name)
                p.keyframe_insert('location',frame=f,group=p.name)
        track=rig.animation_data.nla_tracks.new();track.name=name
        track.strips.new(name,1,action)
        rig.animation_data.action=None
        track.mute=True
    def walk(f):
        t=(f-1)/32*math.tau
        for side,sgn in (('L',1),('R',-1)):
            rig.pose.bones['Thigh.'+side].rotation_euler.x=.42*math.sin(t)*sgn
            rig.pose.bones['Shin.'+side].rotation_euler.x=max(0,-math.sin(t)*sgn)*.55
            rig.pose.bones['UpperArm.'+side].rotation_euler.x=-.30*math.sin(t)*sgn
            rig.pose.bones['Forearm.'+side].rotation_euler.x=-.11
        rig.pose.bones['Pelvis'].location.y=.014*(1-math.cos(t*2))
    def idle(f):
        t=(f-1)/48*math.tau
        rig.pose.bones['Spine'].rotation_euler.x=.018*math.sin(t)
        rig.pose.bones['Head'].rotation_euler.z=.028*math.sin(t)
    def talk(f):
        t=(f-1)/48*math.tau
        rig.pose.bones['UpperArm.L'].rotation_euler.x=-.45-.10*math.sin(t)
        rig.pose.bones['Forearm.L'].rotation_euler.x=-.7-.16*math.sin(t)
        rig.pose.bones['Hand.L'].rotation_euler.z=.15*math.sin(t)
        rig.pose.bones['Head'].rotation_euler.x=.06*math.sin(t*2)
    def interact(f):
        t=math.sin((f-1)/48*math.pi)**2
        rig.pose.bones['Spine'].rotation_euler.x=.10*t
        rig.pose.bones['UpperArm.R'].rotation_euler.x=-.78*t
        rig.pose.bones['Forearm.R'].rotation_euler.x=-.5*t
        rig.pose.bones['Hand.R'].rotation_euler.z=.12*t
        rig.pose.bones['Head'].rotation_euler.x=.13*t
    clip('WALK',range(1,34,4),walk)
    clip('IDLE',range(1,50,8),idle)
    clip('TALK',range(1,50,8),talk)
    clip('INTERACT',range(1,50,8),interact)
    for track in rig.animation_data.nla_tracks:track.mute=False
    bpy.context.scene.frame_start=1;bpy.context.scene.frame_end=49
    bpy.context.scene.frame_set(1)
    camera((2.6,-4,2.2),(0,0,.88),2.12)
    light('Customer key',(2,-3,4),200,3,color=(.85,.92,1),target=(0,0,1))
    light('Customer rim',(-2,1,3),160,2,target=(0,0,1))
    export(asset_name)
    # Preview rest, plus one mid-gesture pose isolated to one animation track.
    for track in rig.animation_data.nla_tracks:track.mute=True
    for p in rig.pose.bones:p.rotation_euler=(0,0,0);p.location=(0,0,0)
    bpy.context.view_layer.update()
    render(asset_name,900,1100)
    talk(13)
    bpy.context.view_layer.update()
    render(asset_name+'_talk',900,1100)

def customer():
    character(False)

def employee():
    character(True)


if __name__ == '__main__':
    FONT = bpy.data.fonts.load(str(SOURCE/'typography/Inter.woff2'))
    palette()
    selected=[x for x in ARGS if x in ('phone','shop','customer','employee')]
    for name in selected or ('phone','shop','customer','employee'):
        globals()[name]()
    for name in ('phone','shop','customer','employee'):
        path=SOURCE/(name+'_stats.json')
        if path.exists():
            STATS[name]=json.loads(path.read_text(encoding='utf-8'))
    (SOURCE/'generation_stats.json').write_text(json.dumps(STATS,indent=2),encoding='utf-8')
    print('GENERATION_COMPLETE',bpy.app.version_string)
