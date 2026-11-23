"""Original, reproducible close-repair tool assets for FlashMobile Shop.
Generate/render: .tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_repair_tools.py
Roundtrip: same command with -- --roundtrip. Blender source Z-up; exported GLB Y-up. All dimensions meters.
"""
import bpy, bmesh, json, math, sys
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[2]
MODEL=ROOT/'assets/models/repair_tools.glb'; SOURCE=ROOT/'assets/source/repair_tools.blend'
STATS=ROOT/'assets/source/repair_tools_stats.json'; PREVIEW=ROOT/'docs/previews/repair_tools.png'; DOC=ROOT/'docs/REPAIR_TOOLS.md'
GROUP_NAMES=('ToolPH000','ToolSpudger','ToolPlasticPick','ToolTweezers','ToolMeter')
LAYOUT={'ToolPH000':(-.150,.080,0),'ToolSpudger':(.015,.080,0),'ToolPlasticPick':(.175,.075,0),'ToolTweezers':(-.115,-.080,0),'ToolMeter':(.115,-.080,0)}
MATS={}; FONT=None

def material(name,color,metallic=0,roughness=.4,emission=0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Metallic'].default_value=metallic; p.inputs['Roughness'].default_value=roughness
    if emission: p.inputs['Emission Color'].default_value=(*color,1); p.inputs['Emission Strength'].default_value=emission
    MATS[name]=m; return m

def reset_scene():
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
    scene=bpy.context.scene; scene.unit_settings.system='METRIC'; scene.unit_settings.scale_length=1
    scene.render.engine='CYCLES'; scene.cycles.device='CPU'; scene.cycles.samples=24; scene.cycles.use_denoising=True
    scene.render.threads_mode='FIXED'; scene.render.threads=4; scene.render.image_settings.file_format='PNG'
    scene.render.resolution_x=1100; scene.render.resolution_y=1000; scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'; scene.render.film_transparent=False; scene.render.filepath=str(PREVIEW)
    world=bpy.data.worlds.new('Dark navy studio') if not bpy.data.worlds else bpy.data.worlds[0]; scene.world=world; world.use_nodes=True
    world.node_tree.nodes['Background'].inputs['Color'].default_value=(.008,.018,.040,1)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value=.08
    MATS.clear(); material('Satin stainless steel',(.48,.57,.63),.82,.24)
    material('Graphite polymer',(.035,.052,.073),.12,.31); material('Safety orange',(.96,.265,.038),.1,.29)
    material('Nylon olive',(.72,.76,.40),.02,.39); material('Opening-pick cobalt',(.018,.245,.77),.08,.27)
    material('Grip elastomer',(.018,.027,.035),0,.74); material('Lead red',(.82,.025,.026),.02,.4)
    material('LCD white',(.84,.94,1),0,.42,1.1); material('Workbench navy',(.00001,.00008,.0005),0,.90)
    MATS['Workbench navy'].node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value=0
    MATS['Workbench navy'].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.001,.004,.018,1)
    MATS['Workbench navy'].node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(.001,.004,.018,1)
    MATS['Workbench navy'].node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=.70
    return scene

def group(name,pivot=(0,0,0)):
    o=bpy.data.objects.new(name,None); bpy.context.scene.collection.objects.link(o)
    o.empty_display_type='PLAIN_AXES'; o.empty_display_size=.008; o.location=pivot
    o['asset_role']='independent repair tool assembly'; o['runtime_pivot']='local origin; reset root translation to (0, 0, 0)'
    return o

def mesh_object(name,verts,faces,mat_name,parent,smooth=True):
    """Create mesh vertices centered on their own object origin."""
    if not verts or not faces: raise ValueError(name+' empty geometry')
    lo=[min(v[i] for v in verts) for i in range(3)]; hi=[max(v[i] for v in verts) for i in range(3)]
    center=Vector(tuple((lo[i]+hi[i])*.5 for i in range(3)))
    me=bpy.data.meshes.new(name+'Mesh'); me.from_pydata([tuple(Vector(v)-center) for v in verts],[],faces)
    me.materials.append(MATS[mat_name]); me.update(calc_edges=True)
    bm=bmesh.new(); bm.from_mesh(me)
    if bm.faces: bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(me); bm.free(); me.update()
    for p in me.polygons:p.use_smooth=smooth
    o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); o.location=center; o.parent=parent
    return o

def ring_mesh_x(name,profile,sides,mat,parent):
    verts=[]; faces=[]
    for x,ry,rz in profile:
        for j in range(sides):
            a=math.tau*j/sides; verts.append((x,ry*math.cos(a),rz*math.sin(a)))
    for k in range(len(profile)-1):
        for j in range(sides):
            a=k*sides+j; b=k*sides+(j+1)%sides; faces.append((a,b,b+sides,a+sides))
    faces += [tuple(reversed(range(sides))),tuple((len(profile)-1)*sides+j for j in range(sides))]
    return mesh_object(name,verts,faces,mat,parent)

def knurled_grip(parent):
    verts=[]; faces=[]; x0,x1=-.025,.025; rings,sides=32,48
    for i in range(rings):
        t=i/(rings-1); x=x0+(x1-x0)*t; taper=min(1,.72+min(t,1-t)*3)
        for j in range(sides):
            a=2*math.pi*j/sides; relief=1+.055*math.cos(18*a+(x-x0)*math.tau/.0042)
            verts.append((x,.0071*taper*relief*math.cos(a),.0075*taper*relief*math.sin(a)))
    for i in range(rings-1):
        for j in range(sides):
            a=i*sides+j; b=i*sides+(j+1)%sides; faces.append((a,b,b+sides,a+sides))
    faces += [tuple(reversed(range(sides))),tuple((rings-1)*sides+j for j in range(sides))]
    return mesh_object('PH000_KnurledGrip',verts,faces,'Graphite polymer',parent)

def screwdriver(parent):
    # 98 mm overall; pivot is centered in the grip.
    knurled_grip(parent)
    ring_mesh_x('PH000_FrontFerrule',[(-.030,.0066,.0068),(-.028,.0074,.0076),(-.025,.0074,.0076),(-.023,.0064,.0066)],32,'Satin stainless steel',parent)
    ring_mesh_x('PH000_RearFerrule',[(.023,.0063,.0065),(.025,.0077,.0079),(.028,.0077,.0079),(.030,.0062,.0064)],32,'Satin stainless steel',parent)
    ring_mesh_x('PH000_RotaryCap',[(.024,.0059,.0060),(.029,.0080,.0082),(.032,.0080,.0082),(.035,.0072,.0074),(.0365,.0052,.0054)],32,'Graphite polymer',parent)
    ring_mesh_x('PH000_Shaft',[(-.057,.00032,.00032),(-.054,.00070,.00070),(-.030,.00072,.00072),(-.020,.00082,.00082),(.001,.00082,.00082)],16,'Satin stainless steel',parent)
    cross=[(-1,-3),(1,-3),(1,-1),(3,-1),(3,1),(1,1),(1,3),(-1,3),(-1,1),(-3,1),(-3,-1),(-1,-1)]
    verts=[]; faces=[]; stations=[(-.061,.00010,.000055),(-.059,.00050,.00010),(-.057,.00061,.00013),(-.055,.00065,.00016)]; n=len(cross)
    for x,arm,w in stations: verts += [(x,y*arm/3,z*w) for y,z in cross]
    for k in range(len(stations)-1):
        for j in range(n):
            a=k*n+j;b=k*n+(j+1)%n;faces.append((a,b,b+n,a+n))
    faces += [tuple(reversed(range(n))),tuple((len(stations)-1)*n+j for j in range(n))]
    mesh_object('PH000_ActualCrossBit',verts,faces,'Satin stainless steel',parent)
    ring_mesh_x('PH000_CapIndex',[(.026,.00805,.0082),(.0268,.00805,.0082)],32,'Safety orange',parent)

def sweep_variable(name,centers,widths,heights,sides,mat,parent,flatness=1):
    """Sweep an elliptical section along a path; widths/heights are half dimensions."""
    pts=[Vector(p) for p in centers]; verts=[]; faces=[]
    for i,p in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized(); up=Vector((0,0,1)); side=up.cross(tangent).normalized()
        for j in range(sides):
            a=math.tau*j/sides; ca,sa=math.cos(a),math.sin(a)
            yy=math.copysign(abs(ca)**(2/flatness),ca)*widths[i]
            zz=math.copysign(abs(sa)**(2/flatness),sa)*heights[i]
            verts.append(tuple(p+side*yy+up*zz))
    for i in range(len(pts)-1):
        for j in range(sides):
            a=i*sides+j;b=i*sides+(j+1)%sides;faces.append((a,b,b+sides,a+sides))
    faces += [tuple(reversed(range(sides))),tuple((len(pts)-1)*sides+j for j in range(sides))]
    return mesh_object(name,verts,faces,mat,parent)

def spudger(parent):
    stations=[(-.071,.00005,.00018),(-.069,.0011,.00028),(-.066,.0035,.00052),(-.062,.0044,.00066),
      (-.055,.0042,.00082),(-.045,.0033,.00105),(-.032,.00265,.00138),(-.020,.00305,.00185),
      (-.005,.0036,.00225),(.018,.00365,.00235),(.033,.00335,.00212),(.045,.00275,.00175),
      (.054,.00195,.00130),(.062,.00112,.00078),(.068,.00048,.00042),(.071,.00006,.00016)]
    sweep_variable('Spudger_BeveledDualTipBody',[(x,0,0) for x,_,_ in stations],[w for _,w,_ in stations],[h for _,_,h in stations],12,'Nylon olive',parent,1.65)
    # Five connected, raised grip flutes molded in elastomer.
    verts=[];faces=[]; sides=16
    for cx in (-.013,-.007,0,.007,.014):
        base=len(verts)
        for xoff,scale in ((-.00038,.89),(-.0002,1),(.0002,1),(.00038,.89)):
            for j in range(sides):
                a=math.tau*j/sides;verts.append((cx+xoff,.00372*scale*math.cos(a),.00245*scale*math.sin(a)))
        for k in range(3):
            for j in range(sides):
                a=base+k*sides+j;b=base+k*sides+(j+1)%sides;faces.append((a,b,b+sides,a+sides))
    mesh_object('Spudger_GripFlutes',verts,faces,'Grip elastomer',parent)

def rounded_rect(width,height,radius,cx=0,cy=0,steps=6):
    pts=[]
    corners=((cx+width/2-radius,cy+height/2-radius,0),(cx-width/2+radius,cy+height/2-radius,90),
      (cx-width/2+radius,cy-height/2+radius,180),(cx+width/2-radius,cy-height/2+radius,270))
    for x,y,start in corners:
        for i in range(steps+1):
            a=math.radians(start+90*i/steps);pts.append((x+radius*math.cos(a),y+radius*math.sin(a)))
    return pts

def centered_2d(points):
    x0=min(p[0] for p in points);x1=max(p[0] for p in points);y0=min(p[1] for p in points);y1=max(p[1] for p in points)
    cx=(x0+x1)*.5;cy=(y0+y1)*.5
    return [(x-cx,y-cy) for x,y in points]

def plate(name,outline,z0,z1,mat,parent,bevel=.00035,inset=.97):
    cx=sum(p[0] for p in outline)/len(outline);cy=sum(p[1] for p in outline)/len(outline)
    inner=[(cx+(x-cx)*inset,cy+(y-cy)*inset) for x,y in outline];n=len(outline);verts=[];faces=[]
    for z,loop in ((z0,outline),(z0+bevel,outline),(z1,inner)):verts += [(x,y,z) for x,y in loop]
    faces.append(tuple(reversed(range(n))))
    for ring in range(2):
        base=ring*n;top=(ring+1)*n
        for j in range(n):faces.append((base+j,base+(j+1)%n,top+(j+1)%n,top+j))
    faces.append(tuple(2*n+j for j in range(n)))
    return mesh_object(name,verts,faces,mat,parent)

def disk_z(name,cx,cy,z0,z1,radius,mat,parent,sides=32):
    verts=[];faces=[]
    for z,r in ((z0,radius),(z1,radius*.96)):
        for i in range(sides):
            a=math.tau*i/sides;verts.append((cx+r*math.cos(a),cy+r*math.sin(a),z))
    for i in range(sides):
        j=(i+1)%sides;faces.append((i,j,j+sides,i+sides))
    faces += [tuple(reversed(range(sides))),tuple(sides+i for i in range(sides))]
    return mesh_object(name,verts,faces,mat,parent)

def annulus_z(name,cx,cy,z0,z1,outer,inner,mat,parent,sides=32):
    verts=[];faces=[]
    for z,ro,ri in ((z0,outer,inner),(z1,outer*.96,inner*1.04)):
        for r in (ro,ri):
            for i in range(sides):
                a=math.tau*i/sides;verts.append((cx+r*math.cos(a),cy+r*math.sin(a),z))
    for i in range(sides):
        j=(i+1)%sides
        faces += [(i,j,2*sides+j,2*sides+i),(sides+j,sides+i,3*sides+i,3*sides+j),
                  (2*sides+i,2*sides+j,3*sides+j,3*sides+i),(j,i,sides+i,sides+j)]
    return mesh_object(name,verts,faces,mat,parent)

def rounded_triangle(points,corner=.0021,segments=5):
    out=[]
    for i,v0 in enumerate(points):
        v=Vector(v0);prev=Vector(points[(i-1)%len(points)]);nxt=Vector(points[(i+1)%len(points)])
        trim=min(corner,(prev-v).length*.22,(nxt-v).length*.22)
        a=v+(prev-v).normalized()*trim;b=v+(nxt-v).normalized()*trim
        for j in range(segments+1):
            t=j/segments; q=(1-t)**2*a+2*(1-t)*t*v+t*t*b;out.append((q.x,q.y))
    area=sum(out[i][0]*out[(i+1)%len(out)][1]-out[(i+1)%len(out)][0]*out[i][1] for i in range(len(out)))
    if area<0:out.reverse()
    return centered_2d(out)

def plastic_pick(parent):
    outline=rounded_triangle([(-.018,-.018),(.018,-.018),(0,.020)],.0025,6)
    plate('PlasticPick_ChamferedRoundedTriangle',outline,-.00065,.00065,'Opening-pick cobalt',parent,.00034,.95)
    verts=[];faces=[];sides=12
    for cx in (-.004,0,.004):
        base=len(verts)
        for z,r in ((.00054,.00115),(.00082,.00082)):
            for j in range(sides):
                a=math.tau*j/sides;verts.append((cx+r*math.cos(a),-.003+r*math.sin(a),z))
        for j in range(sides):faces.append((base+j,base+(j+1)%sides,base+sides+(j+1)%sides,base+sides+j))
        faces += [tuple(reversed([base+j for j in range(sides)])),tuple(base+sides+j for j in range(sides))]
    mesh_object('PlasticPick_GripBeads',verts,faces,'Opening-pick cobalt',parent)

def tool_tweezers(parent):
    # Closed spring bow at x=0; two independently selectable curved jaws.
    sweep_variable('Tweezers_SpringBow',[(.002,.0002,0),(.0005,.001,0),(0,0,0),(.0005,-.001,0),(.002,-.0002,0)],
                   [.00048]*5,[.00042]*5,10,'Satin stainless steel',parent)
    for sign,label in ((1,'UpperJaw'),(-1,'LowerJaw')):
        centers=[];widths=[];heights=[]
        for i in range(34):
            t=i/33;x=.001+.124*t;y=sign*(.00028+.00315*t**1.75);z=.00010*math.sin(t*math.pi)+.00022*t*t
            centers.append((x,y,z));widths.append(.00145*(1-.82*t)+.00010);heights.append(.00062*(1-.56*t)+.00012)
        sweep_variable('Tweezers_'+label,centers,widths,heights,10,'Satin stainless steel',parent)

def text_mesh(name,text,x,y,z,size,mat,parent):
    curve=bpy.data.curves.new(name+'Curve','FONT');curve.body=text;curve.font=FONT;curve.size=size
    curve.align_x='CENTER';curve.align_y='CENTER';curve.extrude=max(.000015,size*.008);curve.resolution_u=2
    obj=bpy.data.objects.new(name,curve);bpy.context.scene.collection.objects.link(obj);obj.location=(x,y,z);obj.data.materials.append(MATS[mat])
    bpy.context.view_layer.objects.active=obj;obj.select_set(True);bpy.ops.object.convert(target='MESH');obj=bpy.context.object
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS');obj.parent=parent;obj.select_set(False)
    for p in obj.data.polygons:p.use_smooth=False
    return obj

def radial_ticks(parent):
    verts=[];faces=[];cy=-.004
    for i in range(11):
        a=math.radians(145+i*23);r0=.0158;r1=.018;half=.00034
        x0=r0*math.cos(a);y0=cy+r0*math.sin(a);x1=r1*math.cos(a);y1=cy+r1*math.sin(a)
        dx=x1-x0;dy=y1-y0;ln=math.hypot(dx,dy);px=-dy/ln*half;py=dx/ln*half;base=len(verts)
        verts += [(x0-px,y0-py,.0082),(x0+px,y0+py,.0082),(x1+px,y1+py,.0082),(x1-px,y1-py,.0082)]
        faces.append((base,base+1,base+2,base+3))
    mesh_object('Meter_DialScaleTicks',verts,faces,'LCD white',parent,False)

def tube_path(name,centers,radius,mat,parent,sides=8):
    raw=[Vector(p) for p in centers];pts=[]
    for i in range(len(raw)-1):
        p0=raw[max(0,i-1)];p1=raw[i];p2=raw[i+1];p3=raw[min(len(raw)-1,i+2)]
        for j in range(3):
            t=j/3;t2=t*t;t3=t2*t
            pts.append(.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t2+(-p0+3*p1-3*p2+p3)*t3))
    pts.append(raw[-1]);verts=[];faces=[]
    for i,p in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized();up=Vector((0,0,1));side=up.cross(tangent).normalized()
        for j in range(sides):
            a=math.tau*j/sides;verts.append(tuple(p+side*(radius*math.cos(a))+up*(radius*math.sin(a))))
    for i in range(len(pts)-1):
        for j in range(sides):
            a=i*sides+j;b=i*sides+(j+1)%sides;faces.append((a,b,b+sides,a+sides))
    faces += [tuple(reversed(range(sides))),tuple((len(pts)-1)*sides+j for j in range(sides))]
    return mesh_object(name,verts,faces,mat,parent)
def tapered_probe(name,base,tip,handle_mat,parent):
    a=Vector(base);b=Vector(tip);d=(b-a).normalized();n=20;pts=[];widths=[];heights=[]
    for i in range(n):
        t=i/(n-1);pts.append(tuple(a.lerp(b,t)));scale=1-.48*t;widths.append(.00215*scale);heights.append(.002*scale)
    sweep_variable(name+'_Grip',pts,widths,heights,12,handle_mat,parent,1.2)
    start=b-d*.0005;end=b+d*.0088;pts=[];widths=[];heights=[]
    for i in range(9):
        t=i/8;pts.append(tuple(start.lerp(end,t)));r=.00082*(1-t)+.00007;widths.append(r);heights.append(r)
    sweep_variable(name+'_SteelTip',pts,widths,heights,10,'Satin stainless steel',parent)

def meter(parent):
    plate('Meter_ContouredCase',rounded_rect(.072,.108,.011,steps=8),-.007,.007,'Graphite polymer',parent,.0012,.975)
    plate('Meter_DisplayBezel',rounded_rect(.057,.034,.004,cy=.031,steps=5),.007,.008,'Satin stainless steel',parent,.00022,.97)
    plate('Meter_LCDGlass',rounded_rect(.050,.027,.003,cy=.031,steps=5),.008,.00855,'Graphite polymer',parent,.00012,.985)
    text_mesh('Meter_LCDVoltage','4.18 V',0,.033,.00867,.0105,'LCD white',parent)
    text_mesh('Meter_LCDMode','BAT  /  DC',0,.022,.00866,.00265,'LCD white',parent)
    cy=-.004
    disk_z('Meter_DialMetalRing',0,cy,.007,.0084,.0133,'Satin stainless steel',parent,40)
    disk_z('Meter_DialSelector',0,cy,.00825,.0103,.0108,'Graphite polymer',parent,40)
    annulus_z('Meter_DialSelectorRim',0,cy,.010,.0108,.0105,.0089,'Satin stainless steel',parent,40)
    radial_ticks(parent)
    a=math.radians(64);x1=.001;y1=cy+.001;x2=.0075*math.cos(a);y2=cy+.0075*math.sin(a)
    dx=x2-x1;dy=y2-y1;length=math.hypot(dx,dy);px=-dy/length*.00055;py=dx/length*.00055
    verts=[(x1-px,y1-py,.01085),(x1+px,y1+py,.01085),(x2+px*.28,y2+py*.28,.01085),(x2-px*.28,y2-py*.28,.01085)]
    mesh_object('Meter_DialPointer',verts,[(0,1,2,3)],'Safety orange',parent,False)
    text_mesh('Meter_DialMode','V  /  Ω',0,-.026,.0077,.0031,'LCD white',parent)
    annulus_z('Meter_PortRims',0,-.042,.007,.0083,.00455,.00245,'Satin stainless steel',parent,28)
    disk_z('Meter_COM_BlackSocket',-.014,-.042,.007,.008,.00245,'Grip elastomer',parent,24)
    disk_z('Meter_VRedSocket',.014,-.042,.007,.008,.00245,'Lead red',parent,24)
    tube_path('MeterLeadCable.Black',[(-.014,-.044,.0075),(-.020,-.052,.006),(-.033,-.055,.004),(-.044,-.060,.003),(-.044,-.068,.002)],.00105,'Grip elastomer',parent,10)
    tube_path('MeterLeadCable.Red',[(.014,-.044,.0075),(.020,-.052,.006),(.033,-.055,.004),(.044,-.060,.003),(.044,-.068,.002)],.00105,'Lead red',parent,10)
    tapered_probe('MeterProbe.Black',(-.044,-.068,.002),(-.051,-.083,.002),'Grip elastomer',parent)
    tapered_probe('MeterProbe.Red',(.044,-.068,.002),(.051,-.083,.002),'Lead red',parent)

def scene_light(name,loc,power,size,color,target=(0,0,0)):
    bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name=name
    o.data.energy=power;o.data.shape='DISK';o.data.size=size;o.data.color=color
    o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()

def setup_render():
    bpy.ops.mesh.primitive_plane_add(size=1.4,location=(0,0,-.013));floor=bpy.context.object;floor.name='RENDER_ONLY_NavyWorkbench';floor.data.materials.append(MATS['Workbench navy'])
    data=bpy.data.cameras.new('RepairToolsCameraData');cam=bpy.data.objects.new('RepairToolsCamera',data);bpy.context.scene.collection.objects.link(cam)
    cam.location=(0,-.057,.74);cam.rotation_euler=(Vector((0,-.012,0))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO';cam.data.ortho_scale=.44;bpy.context.scene.camera=cam
    scene_light('RepairTools_Key',(.05,-.10,.48),12,.34,(.78,.87,1))
    scene_light('RepairTools_Warm_Rim',(-.32,.14,.30),8,.28,(1,.69,.42))
    scene_light('RepairTools_Fill',(.34,.20,.34),6,.25,(.55,.73,1))

def build():
    reset_scene()
    global FONT
    FONT=bpy.data.fonts.load(str(ROOT/'assets/source/typography/Inter.woff2'))
    roots={n:group(n) for n in GROUP_NAMES}
    screwdriver(roots['ToolPH000']);spudger(roots['ToolSpudger']);plastic_pick(roots['ToolPlasticPick'])
    tool_tweezers(roots['ToolTweezers']);meter(roots['ToolMeter']);setup_render()
    # Useful beauty layout in source; these are staged root transforms only.
    for n,loc in LAYOUT.items():roots[n].location=loc
    bpy.ops.object.select_all(action='DESELECT')
    for root in roots.values():root.select_set(True)
    for o in bpy.context.scene.objects:
        if o.type=='MESH' and o.parent in roots.values():o.select_set(True)
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    staged={n:roots[n].location.copy() for n in GROUP_NAMES}
    for root in roots.values():root.location=(0,0,0)
    bpy.ops.object.select_all(action='DESELECT')
    for root in roots.values():root.select_set(True)
    for o in bpy.context.scene.objects:
        if o.type=='MESH' and o.parent in roots.values():o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(MODEL),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,
       export_cameras=False,export_lights=False,export_extras=True,export_texcoords=False,export_animations=False)
    for n,loc in staged.items():roots[n].location=loc
    print('REPAIR_TOOLS_GENERATED',bpy.app.version_string,MODEL.stat().st_size)

def glb_validate():
    sys.path.insert(0,str(ROOT/'tools/art'));import validate_glb
    report=validate_glb.validate('repair_tools',12000);doc,binary,_=validate_glb.load(MODEL)
    nodes=doc.get('nodes',[]);names={n.get('name') for n in nodes}
    assert set(GROUP_NAMES)<=names,(GROUP_NAMES,names)
    roots=[n for n in nodes if n.get('name') in GROUP_NAMES]
    assert len(nodes)==report['mesh_nodes']+len(GROUP_NAMES),(len(nodes),report)
    assert not any('RENDER_ONLY' in str(n.get('name','')) for n in nodes),'Render-only geometry must stay out of GLB'
    assert all('mesh' not in n for n in roots),'Tool root must be a parent group'
    assert all(not any(abs(v)>1e-7 for v in n.get('translation',[0,0,0])) for n in roots),'GLB pivots must be zero'
    assert report['mesh_nodes']<=60 and report['materials']<=9 and report['triangles_instances']<=12000,report
    by_index={i:n for i,n in enumerate(nodes)}
    for n in roots:
        children=[by_index[c] for c in n.get('children',[])]
        assert children and all('mesh' in c for c in children),(n.get('name'),children)
    meter_node=next(n for n in nodes if n.get('name')=='ToolMeter')
    child_names=[by_index[c].get('name','') for c in meter_node.get('children',[])]
    for lead in ('MeterLeadCable.Red','MeterLeadCable.Black','MeterProbe.Red','MeterProbe.Black'):
        assert any(lead in n for n in child_names),(lead,child_names)
    assert all('uri' not in b for b in doc.get('buffers',[])) and all('uri' not in i for i in doc.get('images',[]))
    for mesh in doc.get('meshes',[]):
        for p in mesh.get('primitives',[]):
            positions=validate_glb.values(doc,binary,p['attributes']['POSITION'])
            normals=validate_glb.values(doc,binary,p['attributes']['NORMAL'])
            assert all(math.isfinite(v) for row in positions+normals for v in row)
            assert all(.85<math.sqrt(sum(v*v for v in row))<1.15 for row in normals),'Non-unit generated normal'
    return report,doc

def local_bounds(root,meshes):
    points=[];inv=root.matrix_world.inverted()
    for obj in meshes:
        for v in obj.bound_box:points.append(inv@(obj.matrix_world@Vector(v)))
    if not points:raise AssertionError(root.name+' has no geometry')
    lo=[min(p[i] for p in points) for i in range(3)];hi=[max(p[i] for p in points) for i in range(3)]
    return {'min_m':[round(v,6) for v in lo],'max_m':[round(v,6) for v in hi],
            'size_m':[round(hi[i]-lo[i],6) for i in range(3)]}

def roundtrip():
    assert SOURCE.exists() and MODEL.exists();bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
    # Render the retained beauty scene after reopening it.
    bpy.context.scene.render.filepath=str(PREVIEW);bpy.ops.render.render(write_still=True)
    src_roots={n:bpy.data.objects.get(n) for n in GROUP_NAMES}
    assert all(o and o.type=='EMPTY' for o in src_roots.values()),src_roots
    source_report={};source_mesh_count=0;source_triangles=0
    for name,root in src_roots.items():
        children=[o for o in bpy.context.scene.objects if o.parent==root];meshes=[o for o in children if o.type=='MESH']
        assert meshes,(name,len(children));source_mesh_count+=len(meshes)
        for obj in meshes:
            assert all(math.isfinite(c) for v in obj.data.vertices for c in v.co)
            source_triangles+=sum(max(0,len(p.vertices)-2) for p in obj.data.polygons)
        source_report[name]={'layout_translation_blender_m':[round(v,6) for v in root.location],
          'pivot':'grip center' if name in ('ToolPH000','ToolSpudger','ToolTweezers') else 'geometric/body center',
          'bounds_local_blender_z_up':local_bounds(root,meshes),'mesh_children':len(meshes)}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODEL))
    roots={o.name:o for o in bpy.context.scene.objects if o.name in GROUP_NAMES}
    assert set(roots)==set(GROUP_NAMES),set(roots);glb_report={}
    for name,root in roots.items():
        children=[o for o in bpy.context.scene.objects if o.parent==root];meshes=[o for o in children if o.type=='MESH']
        assert meshes and len(meshes)==len(children),(name,len(meshes),len(children))
        assert all(abs(v)<1e-6 for v in root.location),(name,tuple(root.location))
        bounds=local_bounds(root,meshes);dims=bounds['size_m'];assert all(v>0 for v in dims) and max(dims)<.18,(name,dims)
        src=source_report[name]['bounds_local_blender_z_up']['size_m']
        # Importer preserves meter dimensions; tolerance allows float serialization.
        assert all(abs(src[i]-dims[i])<.00015 for i in range(3)),(name,src,dims)
        glb_report[name]={'root_translation_imported_blender_m':[round(v,7) for v in root.location],
          'bounds_local_blender_z_up':bounds,'mesh_children':len(meshes),'child_names':sorted(o.name for o in meshes)}
    exported_names={o.name for o in bpy.context.scene.objects}
    for required in ('PH000_ActualCrossBit','PH000_KnurledGrip','Spudger_BeveledDualTipBody',
      'PlasticPick_ChamferedRoundedTriangle','Tweezers_UpperJaw','Tweezers_LowerJaw','Meter_LCDVoltage',
      'Meter_DialPointer','MeterLeadCable.Red','MeterLeadCable.Black'):
        assert any(required in n for n in exported_names),required
    report,doc=glb_validate()
    stats={'asset':'original close-repair tool set','blender_version':bpy.app.version_string,'units':'meters',
      'source_axes':'Blender Z-up; tools lie in XY with +Z top surface',
      'glb_axes':'glTF Y-up; tools lie in XZ with +Y top surface',
      'source_file':'assets/source/repair_tools.blend','glb_file':'assets/models/repair_tools.glb',
      'preview_file':'docs/previews/repair_tools.png','source_mesh_objects':source_mesh_count,
      'source_triangle_count':source_triangles,'glb_bytes':MODEL.stat().st_size,'render_only_geometry_exported':False,
      'glb_mesh_nodes':report['mesh_nodes'],'glb_unique_meshes':report['unique_meshes'],
      'glb_triangles_instances':report['triangles_instances'],'glb_material_count':report['materials'],
      'embedded_images':len(doc.get('images',[])),
      'external_uris':sum('uri' in b for b in doc.get('buffers',[]))+sum('uri' in i for i in doc.get('images',[])),
      'limits':{'triangles_max':12000,'mesh_nodes_max':60,'materials_max':9},
      'validator':'tools/art/validate_glb.py universal geometry/accessor/normal/embedded checks plus exact tool groups, pivots, bounds and ownership',
      'roundtrip':'retained blend reopened; GLB imported into fresh empty Blender scene; five exact roots, zero GLB pivots and dimensions checked',
      'source_groups':source_report,'glb_groups':glb_report,
      'reproduction':['.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_repair_tools.py',
       '.tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_repair_tools.py -- --roundtrip'],
      'third_party_provenance':'Original geometry. Inter is the existing licensed project font; see assets/source/typography/OFL-1.1.txt and NOTICE.txt. No bitmap/external textures.'}
    STATS.write_text(json.dumps(stats,indent=2,ensure_ascii=False)+'\n',encoding='utf-8');write_docs(stats)
    print('REPAIR_TOOLS_ROUNDTRIP_PASS',json.dumps({k:stats[k] for k in ('source_mesh_objects','source_triangle_count','glb_mesh_nodes','glb_triangles_instances','glb_material_count','glb_bytes')},ensure_ascii=False))

def write_docs(s):
    lines=['# Repair tool set','',
      'Original close-view repair tools for the Stage 2 battery workflow. Geometry is in meters. The retained Blender scene is Z-up; the exported GLB is Y-up, so tools lie in local XZ with +Y as top face.','',
      '![Repair tools beauty sheet](previews/repair_tools.png)','','## Tool groups and pivots','','| GLB root | Contents | Local origin |','|---|---|---|',
      '| `ToolPH000` | Knurled micro-driver, rotary end cap, narrow steel shaft and formed PH000 cross bit | Grip center |',
      '| `ToolSpudger` | Molded nylon body, thin broad pry paddle, fluted grip and narrow pointed end | Grip center |',
      '| `ToolPlasticPick` | Chamfered rounded cobalt triangle with three molded grip beads | Geometric center |',
      '| `ToolTweezers` | Spring bow and two separate curved, tapered jaws with an open gap | Closed spring bow |',
      '| `ToolMeter` | Contoured meter, `4.18 V` LCD, selector, sockets, separate leads and pointed probes | Meter body center |',
      '',
      'The source `.blend` lays the groups out for the render. Blender-meter root translations are: '+'; '.join(f'`{n}` `{tuple(round(v,3) for v in s["source_groups"][n]["layout_translation_blender_m"])}`' for n in GROUP_NAMES)+'. These are staging offsets only. The GLB roots are normalized to `(0, 0, 0)` for runtime. Mesh children are centered on their own origins and placed relative to the tool root. Meter cable and probe meshes are direct children of `ToolMeter`.','',
      '## Measured cost and validation','',
      f'- Blender {s["blender_version"]}; {s["source_mesh_objects"]} source mesh objects; {s["source_triangle_count"]:,} source triangles.',
      f'- GLB: {s["glb_mesh_nodes"]} mesh nodes, {s["glb_triangles_instances"]:,} triangle instances, {s["glb_material_count"]} materials, {s["glb_bytes"]:,} bytes; embedded images: {s["embedded_images"]}; external URIs: {s["external_uris"]}.',
      '- Budgets: at most 12,000 triangles, 60 mesh nodes and 9 materials.',
      '- QA reopened the retained blend and imported the GLB into a fresh Blender scene. It checked exact root names, zero GLB pivots, child ownership, finite geometry/normals, dimensions, embedded data and exclusion of the render-only workbench.',
      '- Beauty render: Cycles CPU, 4 threads, 24 samples, 1100 × 1000. This is Blender asset validation; no Godot import or gameplay/device test was run here.','',
      '## Provenance and reproduction','',
      'Original tool geometry. Inter is the existing licensed project font; see `assets/source/typography/OFL-1.1.txt` and `NOTICE.txt`. Text is converted to mesh; there are no bitmap textures or external dependencies.','',
      '```powershell',*s['reproduction'],'```','',
      'Generated files: `tools/art/generate_repair_tools.py`, `assets/source/repair_tools.blend`, `assets/source/repair_tools_stats.json`, `assets/models/repair_tools.glb`, `docs/previews/repair_tools.png`.']
    DOC.write_text('\n'.join(lines)+'\n',encoding='utf-8')

if '--roundtrip' in sys.argv:roundtrip()
else:build()







