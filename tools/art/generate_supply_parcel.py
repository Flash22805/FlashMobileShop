"""Generate and roundtrip-check the original FlashMobile spare-parts parcel.

Blender source coordinates are Z-up and dimensions are meters. The GLB is
exported Y-up for Godot. All geometry and label copy are project-authored.
"""
import bpy
import bmesh
import json
import math
import sys
from pathlib import Path

from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/source/supply_parcel.blend"
MODEL = ROOT / "assets/models/supply_parcel.glb"
STATS = ROOT / "assets/source/supply_parcel_stats.json"
PREVIEW = ROOT / "docs/previews/supply_parcel.png"
DOC = ROOT / "docs/SUPPLY_PARCEL.md"

REQUIRED_ROOTS = (
    "ParcelBase", "TapeSeal", "FlapFront", "FlapBack", "FlapLeft",
    "FlapRight", "FoamTray", "Receipt", "BatteryPack",
)
ROOT_PIVOTS = {
    "ParcelBase": (0.0, 0.0, 0.0),
    "TapeSeal": (0.0, 0.0, 0.085),
    "FlapFront": (0.0, -0.09, 0.085),
    "FlapBack": (0.0, 0.09, 0.085),
    "FlapLeft": (-0.12, 0.0, 0.085),
    "FlapRight": (0.12, 0.0, 0.085),
    "FoamTray": (0.0, 0.0, 0.007),
    "Receipt": (0.0, -0.049, 0.044),
    "BatteryPack": (0.0, 0.019, 0.030),
}
FLAP_OPEN = {
    "FlapFront": {"axis_blender": "X", "axis_index": 0, "degrees": -165.0,
                  "mapped_gltf_axis": "X", "mapped_gltf_degrees": -165.0},
    "FlapBack": {"axis_blender": "X", "axis_index": 0, "degrees": 165.0,
                 "mapped_gltf_axis": "X", "mapped_gltf_degrees": 165.0},
    "FlapLeft": {"axis_blender": "Y", "axis_index": 1, "degrees": 165.0,
                 "mapped_gltf_axis": "Z", "mapped_gltf_degrees": -165.0},
    "FlapRight": {"axis_blender": "Y", "axis_index": 1, "degrees": -165.0,
                  "mapped_gltf_axis": "Z", "mapped_gltf_degrees": 165.0},
}

MATS = {}
BUILDERS = {}
OUTER_FLAP_DEPTH = 0.0897
OUTER_FLAP_STACK_OFFSET = 0.0038
EXTERIOR_FACING_STANDOFF = 0.0007
OUTER_BOARD_THICKNESS = 0.0030
OUTER_FLAP_FACE_CENTER_Z = 0.0015
OUTER_FLAP_FACE_THICKNESS = 0.00038
TAPE_THICKNESS = 0.00055
TAPE_TOP_CLEARANCE = 0.00025
TAPE_LEG_CLEARANCE = 0.00020
TAPE_JOINT_OVERLAP = 0.00015
TAPE_EDGE_OVERLAP = 0.00015
TAPE_TOPSTRIPE_CENTER_Z = (
    OUTER_FLAP_STACK_OFFSET + OUTER_FLAP_FACE_CENTER_Z +
    OUTER_FLAP_FACE_THICKNESS / 2 + TAPE_TOP_CLEARANCE + TAPE_THICKNESS / 2
)
TAPE_TOPSTRIPE_LOWER_Z = TAPE_TOPSTRIPE_CENTER_Z - TAPE_THICKNESS / 2
TAPE_LEG_CENTER_Y = (
    0.09 + EXTERIOR_FACING_STANDOFF + TAPE_LEG_CLEARANCE + TAPE_THICKNESS / 2
)
TAPE_TOPSTRIPE_DEPTH = 2 * (
    0.09 + EXTERIOR_FACING_STANDOFF + TAPE_LEG_CLEARANCE +
    TAPE_THICKNESS + TAPE_EDGE_OVERLAP
)
TAPE_LEG_BOTTOM_Z = -0.060
TAPE_LEG_TOP_Z = TAPE_TOPSTRIPE_LOWER_Z + TAPE_JOINT_OVERLAP
TAPE_LEG_HEIGHT = TAPE_LEG_TOP_Z - TAPE_LEG_BOTTOM_Z
TAPE_LEG_CENTER_Z = (TAPE_LEG_BOTTOM_Z + TAPE_LEG_TOP_Z) / 2
TAPE_PULL_TAB_CENTER_Z = TAPE_TOPSTRIPE_CENTER_Z + 0.0018
ASSET_MATERIALS = (
    "Kraft Corrugated Board", "Kraft Paper Facing", "Inner Kraft Liner",
    "Exposed Corrugation", "Navy Service Ink", "Signal Orange Ink",
    "Clear PET Packing Tape", "Blue Charcoal EVA Foam", "Foam Pocket Shadow",
    "Receipt Paper", "Battery Foil Pouch", "Retail Sleeve Card",
)

# Self-authored 5-by-7 monoline lettering converted directly to mesh strokes.
# It keeps tiny parcel print crisp while avoiding dense font tessellation.
GLYPHS = {
    "A": [[(0, 0), (1, 6), (3, 6), (4, 0)], [(1, 3), (3, 3)]],
    "B": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)],
          [(3, 3), (4, 2), (4, 1), (3, 0), (0, 0)]],
    "C": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (4, 0)]],
    "D": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 1), (3, 0), (0, 0)]],
    "E": [[(4, 6), (0, 6), (0, 0), (4, 0)], [(0, 3), (3, 3)]],
    "F": [[(0, 0), (0, 6), (4, 6)], [(0, 3), (3, 3)]],
    "G": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (4, 0), (4, 3), (2, 3)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3), (4, 3)]],
    "I": [[(0, 6), (4, 6)], [(2, 6), (2, 0)], [(0, 0), (4, 0)]],
    "J": [[(4, 6), (4, 1), (3, 0), (0, 0), (0, 2)]],
    "K": [[(0, 0), (0, 6)], [(4, 6), (0, 3), (4, 0)]],
    "L": [[(0, 6), (0, 0), (4, 0)]],
    "M": [[(0, 0), (0, 6), (2, 3), (4, 6), (4, 0)]],
    "N": [[(0, 0), (0, 6), (4, 0), (4, 6)]],
    "O": [[(1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)]],
    "P": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)]],
    "Q": [[(1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)],
          [(2.6, 1.6), (4.4, -0.4)]],
    "R": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)],
          [(2, 3), (4, 0)]],
    "S": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 4), (1, 3), (3, 3), (4, 2), (4, 1),
           (3, 0), (1, 0), (0, 1)]],
    "T": [[(0, 6), (4, 6)], [(2, 6), (2, 0)]],
    "U": [[(0, 6), (0, 1), (1, 0), (3, 0), (4, 1), (4, 6)]],
    "V": [[(0, 6), (1, 0), (3, 0), (4, 6)]],
    "W": [[(0, 6), (0, 0), (2, 2), (4, 0), (4, 6)]],
    "X": [[(0, 6), (4, 0)], [(4, 6), (0, 0)]],
    "Y": [[(0, 6), (2, 3), (4, 6)], [(2, 3), (2, 0)]],
    "Z": [[(0, 6), (4, 6), (0, 0), (4, 0)]],
    "0": [[(1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)]],
    "1": [[(1, 5), (2, 6), (2, 0)], [(0, 0), (4, 0)]],
    "2": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (0, 0), (4, 0)]],
    "3": [[(0, 6), (4, 6), (4, 0), (0, 0)], [(1, 3), (3, 3)]],
    "4": [[(0, 6), (0, 3), (4, 3)], [(3, 6), (3, 0)]],
    "5": [[(4, 6), (0, 6), (0, 3), (3, 3), (4, 2), (4, 1), (3, 0), (0, 0)]],
    "6": [[(4, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)]],
    "7": [[(0, 6), (4, 6), (1, 0)]],
    "8": [[(1, 3), (0, 4), (0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (3, 3),
           (1, 3), (0, 2), (0, 1), (1, 0), (3, 0), (4, 1), (4, 2), (3, 3)]],
    "9": [[(4, 3), (1, 3), (0, 4), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (0, 0)]],
    "-": [[(0, 3), (3, 3)]],
    ":": [[(2, 4.5)], [(2, 0.5)]],
    ".": [[(2, 0.35)]],
    "/": [[(0, 0), (4, 6)]],
    "+": [[(0, 3), (4, 3)], [(2, 1), (2, 5)]],
    "•": [[(2, 3)]],
    "&": [[(4, 0), (1, 4), (1, 5), (2, 6), (3, 5), (0, 1), (1, 0), (4, 4)]],
}


def make_material(name, color, metallic=0.0, roughness=0.65, alpha=1.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, alpha)
    material.use_nodes = True
    principled = material.node_tree.nodes.get("Principled BSDF")
    principled.inputs["Base Color"].default_value = (*color, alpha)
    principled.inputs["Metallic"].default_value = metallic
    principled.inputs["Roughness"].default_value = roughness
    principled.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        material.surface_render_method = "DITHERED"
    MATS[name] = material
    return material


def setup_materials():
    make_material("Kraft Corrugated Board", (0.30, 0.17, 0.075), 0.0, 0.88)
    make_material("Kraft Paper Facing", (0.48, 0.32, 0.15), 0.0, 0.82)
    make_material("Inner Kraft Liner", (0.38, 0.24, 0.105), 0.0, 0.86)
    make_material("Exposed Corrugation", (0.14, 0.075, 0.030), 0.0, 0.91)
    make_material("Navy Service Ink", (0.003, 0.010, 0.026), 0.0, 0.60)
    make_material("Signal Orange Ink", (0.42, 0.052, 0.007), 0.0, 0.60)
    make_material("Clear PET Packing Tape", (0.44, 0.62, 0.68), 0.04, 0.20, 0.32)
    make_material("Blue Charcoal EVA Foam", (0.055, 0.084, 0.12), 0.0, 0.83)
    make_material("Foam Pocket Shadow", (0.015, 0.028, 0.045), 0.0, 0.88)
    make_material("Receipt Paper", (0.66, 0.61, 0.49), 0.0, 0.90)
    make_material("Battery Foil Pouch", (0.22, 0.30, 0.34), 0.72, 0.30)
    make_material("Retail Sleeve Card", (0.66, 0.59, 0.44), 0.0, 0.72)


class MeshBuilder:
    """Material-specific mesh accumulator for a single assembly root."""

    def __init__(self):
        self.vertices = []
        self.faces = []

    def add_raw(self, vertices, faces, transform=None):
        transform = transform or Matrix.Identity(4)
        base = len(self.vertices)
        for vertex in vertices:
            point = transform @ Vector(vertex)
            self.vertices.append((point.x, point.y, point.z))
        self.faces.extend(tuple(base + int(index) for index in face) for face in faces)

    def add_box(self, center, size, bevel=0.00025, rotation=(0.0, 0.0, 0.0)):
        sx, sy, sz = (float(value) for value in size)
        if min(sx, sy, sz) <= 0.0:
            raise ValueError("Box dimensions must be positive: " + repr(size))
        bm = bmesh.new()
        points = [
            (-sx / 2, -sy / 2, -sz / 2), (sx / 2, -sy / 2, -sz / 2),
            (sx / 2, sy / 2, -sz / 2), (-sx / 2, sy / 2, -sz / 2),
            (-sx / 2, -sy / 2, sz / 2), (sx / 2, -sy / 2, sz / 2),
            (sx / 2, sy / 2, sz / 2), (-sx / 2, sy / 2, sz / 2),
        ]
        verts = [bm.verts.new(point) for point in points]
        bm.faces.new((verts[0], verts[3], verts[2], verts[1]))
        bm.faces.new((verts[4], verts[5], verts[6], verts[7]))
        bm.faces.new((verts[0], verts[1], verts[5], verts[4]))
        bm.faces.new((verts[1], verts[2], verts[6], verts[5]))
        bm.faces.new((verts[2], verts[3], verts[7], verts[6]))
        bm.faces.new((verts[3], verts[0], verts[4], verts[7]))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        smallest = min(sx, sy, sz)
        width = min(float(bevel), smallest * 0.24)
        if smallest < 0.0018:
            width = 0.0
        if width > 1.0e-7:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=width,
                            segments=2 if smallest > 0.009 else 1,
                            profile=0.5, clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.verts.index_update()
        local_vertices = [tuple(vertex.co) for vertex in bm.verts]
        local_faces = [tuple(vertex.index for vertex in face.verts) for face in bm.faces]
        transform = Matrix.Translation(Vector(center)) @ Euler(rotation, "XYZ").to_matrix().to_4x4()
        self.add_raw(local_vertices, local_faces, transform)
        bm.free()

    def add_ring_wall(self, center_x, center_y, outer_size, inner_size, z_top, z_floor,
                      outer_radius=0.008, inner_radius=0.007, segments=5):
        outer = rounded_loop(center_x, center_y, z_top, outer_size[0], outer_size[1],
                             outer_radius, segments)
        inner_top = rounded_loop(center_x, center_y, z_top, inner_size[0], inner_size[1],
                                 inner_radius, segments)
        inner_bottom = rounded_loop(center_x, center_y, z_floor, inner_size[0] * 0.97,
                                    inner_size[1] * 0.97, inner_radius * 0.96, segments)
        count = len(outer)
        if len(inner_top) != count or len(inner_bottom) != count:
            raise ValueError("Ring outlines must have equal vertex counts")
        vertices = outer + inner_top + inner_bottom
        faces = []
        for index in range(count):
            nxt = (index + 1) % count
            faces.append((index, nxt, count + nxt, count + index))
            faces.append((count + index, count + nxt, 2 * count + nxt, 2 * count + index))
        self.add_raw(vertices, faces)


def rounded_loop(cx, cy, z, width, depth, radius, segments=5):
    radius = min(radius, width * 0.48, depth * 0.48)
    result = []
    corners = (
        (cx + width / 2 - radius, cy + depth / 2 - radius, 0.0),
        (cx - width / 2 + radius, cy + depth / 2 - radius, 90.0),
        (cx - width / 2 + radius, cy - depth / 2 + radius, 180.0),
        (cx + width / 2 - radius, cy - depth / 2 + radius, 270.0),
    )
    for x, y, base_angle in corners:
        for step in range(segments + 1):
            angle = math.radians(base_angle + 90.0 * step / segments)
            result.append((x + radius * math.cos(angle), y + radius * math.sin(angle), z))
    return result


def append_vector_text(accumulator, body, location, height, rotation=(0.0, 0.0, 0.0),
                       align_x="LEFT", line_spacing=1.45):
    unit = height / 6.0
    half_stroke = unit * 0.43
    vertices = []
    faces = []

    def add_quad(points):
        base = len(vertices)
        vertices.extend((x, y, z) for x, y, z in points)
        faces.append((base, base + 1, base + 2, base + 3))

    for line_index, original_line in enumerate(body.splitlines()):
        line = original_line.upper()
        width_units = sum(3 if character == " " else 6 for character in line)
        cursor = -width_units * unit / 2.0 if align_x == "CENTER" else 0.0
        baseline = -line_index * height * line_spacing
        for character in line:
            if character == " ":
                cursor += 3 * unit
                continue
            if character not in GLYPHS:
                raise ValueError("No authored stroke glyph for " + repr(character))
            junctions = set()
            for path in GLYPHS[character]:
                points = [(cursor + x * unit, baseline + y * unit) for x, y in path]
                for point in points:
                    junctions.add((round(point[0], 8), round(point[1], 8)))
                for start, end in zip(points, points[1:]):
                    dx = end[0] - start[0]
                    dy = end[1] - start[1]
                    length = math.hypot(dx, dy)
                    if length < 1.0e-9:
                        continue
                    px = -dy * half_stroke / length
                    py = dx * half_stroke / length
                    add_quad([
                        (start[0] - px, start[1] - py, 0.0),
                        (end[0] - px, end[1] - py, 0.0),
                        (end[0] + px, end[1] + py, 0.0),
                        (start[0] + px, start[1] + py, 0.0),
                    ])
            for x, y in junctions:
                width = half_stroke * 2.0
                add_quad([
                    (x - width / 2, y - width / 2, 0.000002),
                    (x + width / 2, y - width / 2, 0.000002),
                    (x + width / 2, y + width / 2, 0.000002),
                    (x - width / 2, y + width / 2, 0.000002),
                ])
            cursor += 6 * unit
    transform = Matrix.Translation(Vector(location)) @ Euler(rotation, "XYZ").to_matrix().to_4x4()
    accumulator.add_raw(vertices, faces, transform)


def reset_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1000
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.render.film_transparent = False
    MATS.clear()
    BUILDERS.clear()
    setup_materials()


def make_root(name, parent=None, translation=(0.0, 0.0, 0.0), role=""):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.012
    obj.location = translation
    if parent is not None:
        obj.parent = parent
        obj.matrix_parent_inverse = Matrix.Identity(4)
    obj["asset_role"] = role or name
    return obj


def builder(root, material_name):
    key = (root, material_name)
    if key not in BUILDERS:
        BUILDERS[key] = MeshBuilder()
    return BUILDERS[key]


def add_box(root, material_name, center, size, bevel=0.00025, rotation=(0.0, 0.0, 0.0)):
    builder(root, material_name).add_box(center, size, bevel, rotation)


def add_text(root, body, location, size, material_name="Navy Service Ink",
             rotation=(0.0, 0.0, 0.0), name=None, align_x="LEFT"):
    append_vector_text(builder(root, material_name), body, location, size, rotation, align_x)
    copies = list(root.get("authored_print_lines", []))
    copies.append(body)
    root["authored_print_lines"] = copies


def create_mesh_object(root, material_name, accumulator, object_name):
    if not accumulator.vertices or not accumulator.faces:
        raise ValueError("Cannot create empty print mesh: " + object_name)
    mesh = bpy.data.meshes.new(object_name + "Mesh")
    mesh.from_pydata(accumulator.vertices, [], accumulator.faces)
    mesh.validate(clean_customdata=True)
    mesh.update(calc_edges=True)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if bm.faces:
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    for polygon in mesh.polygons:
        polygon.use_smooth = False
    mesh.materials.append(MATS[material_name])
    obj = bpy.data.objects.new(object_name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.location = (0.0, 0.0, 0.0)
    return obj


def add_render_text(root, body, location, size, material_name, object_name, align_x="LEFT"):
    accumulator = MeshBuilder()
    append_vector_text(accumulator, body, location, size, align_x=align_x)
    return create_mesh_object(root, material_name, accumulator, object_name)


def finalize_builders():
    result = []
    for (root, material_name), accumulator in BUILDERS.items():
        if not accumulator.vertices or not accumulator.faces:
            continue
        obj = create_mesh_object(root, material_name, accumulator,
                                 root.name + "_" + material_name.replace(" ", ""))
        obj["material_group"] = material_name
        result.append(obj)
    return result


def add_shell(base):
    add_box(base, "Kraft Corrugated Board", (0.0, 0.0, 0.0031), (0.24, 0.18, 0.0062), 0.0014)
    wall_z = (0.006 + 0.085) / 2
    wall_h = 0.085 - 0.006
    add_box(base, "Kraft Corrugated Board", (0.0, -0.0873, wall_z), (0.238, 0.0054, wall_h), 0.0008)
    add_box(base, "Kraft Corrugated Board", (0.0, 0.0873, wall_z), (0.238, 0.0054, wall_h), 0.0008)
    add_box(base, "Kraft Corrugated Board", (-0.1173, 0.0, wall_z), (0.0054, 0.174, wall_h), 0.0008)
    add_box(base, "Kraft Corrugated Board", (0.1173, 0.0, wall_z), (0.0054, 0.174, wall_h), 0.0008)
    # The front liner continues around the wall; the rear liner is a single
    # sheet with the same 0.7 mm stand-off and no coincident outer surface.
    outer_y = 0.09 + EXTERIOR_FACING_STANDOFF / 2
    add_box(base, "Kraft Paper Facing", (0.0, outer_y, 0.0455),
            (0.234, EXTERIOR_FACING_STANDOFF, 0.076), 0.00025)
    add_box(base, "Kraft Paper Facing", (0.0, -outer_y, 0.0455),
            (0.236, EXTERIOR_FACING_STANDOFF, 0.076), 0.0)
    outer_x = 0.12 + EXTERIOR_FACING_STANDOFF / 2
    for x in (-outer_x, outer_x):
        add_box(base, "Kraft Paper Facing", (x, 0.0, 0.0455),
                (EXTERIOR_FACING_STANDOFF, 0.17, 0.076), 0.00025)
    for y in (-0.0847, 0.0847):
        add_box(base, "Inner Kraft Liner", (0.0, y, 0.0455), (0.231, 0.0010, 0.074), 0.00025)
    for x in (-0.1147, 0.1147):
        add_box(base, "Inner Kraft Liner", (x, 0.0, 0.0455), (0.0010, 0.166, 0.074), 0.00025)
    add_box(base, "Inner Kraft Liner", (0.0, 0.0, 0.0067), (0.228, 0.168, 0.0012), 0.00045)
    # Corrugation is visible on the open wall cuts; outer seam strips reinforce corners.
    for side_y in (-0.0873, 0.0873):
        for i in range(29):
            x = -0.112 + i * 0.008
            add_box(base, "Exposed Corrugation", (x, side_y, 0.0843), (0.0010, 0.0024, 0.0012), 0.0002)
    for side_x in (-0.1173, 0.1173):
        for i in range(19):
            y = -0.072 + i * 0.008
            add_box(base, "Exposed Corrugation", (side_x, y, 0.0843), (0.0024, 0.0010, 0.0012), 0.0002)
    for x in (-0.113, 0.113):
        add_box(base, "Kraft Paper Facing", (x, -0.09015, 0.045), (0.008, 0.00075, 0.058), 0.0014)
        add_box(base, "Kraft Paper Facing", (x, 0.09015, 0.045), (0.008, 0.00075, 0.058), 0.0014)
        add_box(base, "Signal Orange Ink", (x, -0.0906, 0.045), (0.0010, 0.00020, 0.050), 0.00012)
    for x in (-0.108, 0.108):
        add_box(base, "Inner Kraft Liner", (x, -0.087, 0.046), (0.010, 0.0010, 0.064), 0.0010)
    add_text(base, "FLASHMOBILE  •  PARTS", (-0.055, -0.09075, 0.045), 0.0031,
             rotation=(math.radians(90.0), 0.0, 0.0), name="FrontWallServicePrint")


def add_label_barcode(root, x_start, y_center, z, widths, height):
    current = x_start
    for index, width in enumerate(widths):
        if index % 2 == 0:
            add_box(root, "Navy Service Ink", (current + width / 2, y_center, z),
                    (width, height, 0.00012), 0.00002)
        current += width + 0.00038


def add_flap(root, name, center, size, hinge, score_center, score_size):
    add_box(root, "Kraft Corrugated Board", center, size, 0.00072)
    face_z = OUTER_FLAP_FACE_CENTER_Z if name in ("FlapFront", "FlapBack") else 0.0001
    face_size = (size[0] - 0.0020, size[1] - 0.0020, OUTER_FLAP_FACE_THICKNESS)
    face_material = "Kraft Paper Facing" if name in ("FlapFront", "FlapBack") else "Inner Kraft Liner"
    add_box(root, face_material, (center[0], center[1], face_z), face_size, 0.00030)
    add_box(root, "Inner Kraft Liner", (center[0], center[1], -0.00155),
            (size[0] - 0.0020, size[1] - 0.0020, 0.00030), 0.00028)
    add_box(root, "Exposed Corrugation", score_center, score_size, 0.00016)
    if hinge == "x":
        add_box(root, "Kraft Paper Facing", (center[0], center[1], 0.0019),
                (size[0] * 0.93, 0.0010, 0.00010), 0.00004)
    else:
        add_box(root, "Kraft Paper Facing", (center[0], center[1], 0.00052),
                (0.0010, size[1] * 0.93, 0.00010), 0.00004)


def add_flaps(base):
    roots = {}
    for name in ("FlapFront", "FlapBack", "FlapLeft", "FlapRight"):
        root = make_root(name, base, ROOT_PIVOTS[name], name + " hinge pivot")
        spec = FLAP_OPEN[name]
        root["interaction"] = "Rotate this root about its local " + spec["axis_blender"] + " hinge axis"
        root["open_angle_degrees_blender_z_up"] = spec["degrees"]
        root["closed_angle_degrees"] = 0.0
        roots[name] = root
    front, back, left, right = (roots[name] for name in ("FlapFront", "FlapBack", "FlapLeft", "FlapRight"))
    add_flap(front, "FlapFront", (0.0, OUTER_FLAP_DEPTH / 2, 0.0),
             (0.238, OUTER_FLAP_DEPTH, OUTER_BOARD_THICKNESS),
             "x", (0.0, 0.0042, -0.00005), (0.232, 0.0012, 0.00010))
    add_flap(back, "FlapBack", (0.0, -OUTER_FLAP_DEPTH / 2, 0.0),
             (0.238, OUTER_FLAP_DEPTH, OUTER_BOARD_THICKNESS),
             "x", (0.0, -0.0042, -0.00005), (0.232, 0.0012, 0.00010))
    add_flap(left, "FlapLeft", (0.064, 0.0, 0.0), (0.128, 0.174, OUTER_BOARD_THICKNESS),
             "y", (0.0042, 0.0, -0.00075), (0.0012, 0.168, 0.00010))
    add_flap(right, "FlapRight", (-0.064, 0.0, 0.0), (0.128, 0.174, OUTER_BOARD_THICKNESS),
             "y", (-0.0042, 0.0, -0.00075), (0.0012, 0.168, 0.00010))

    add_box(front, "Retail Sleeve Card", (-0.062, 0.048, 0.00215),
            (0.108, 0.064, 0.00062), 0.0018)
    add_box(front, "Signal Orange Ink", (-0.062, 0.0768, 0.00254),
            (0.101, 0.0015, 0.00012), 0.00015)
    add_text(front, "FLASHMOBILE", (-0.111, 0.0665, 0.00261), 0.0056, name="ParcelLabelBrand")
    add_text(front, "ASTRA ONE", (-0.111, 0.0555, 0.00261), 0.0046,
             name="ParcelLabelProduct")
    add_text(front, "SERVICE BATTERY", (-0.111, 0.0462, 0.00261), 0.00305, name="ParcelLabelType")
    add_text(front, "ORDER FM-24018", (-0.111, 0.0366, 0.00261), 0.00295, name="ParcelLabelOrder")
    add_label_barcode(front, -0.046, 0.055, 0.00262,
                      [0.00055, 0.0010, 0.00045, 0.0012, 0.00065, 0.0005, 0.00095,
                       0.00042, 0.0011, 0.00052, 0.00068, 0.00044, 0.0010, 0.00050,
                       0.00082, 0.00046, 0.00060], 0.020)
    add_text(front, "8350 2401 8", (-0.046, 0.039, 0.00262), 0.00195, name="BarcodeHumanReadable")
    add_text(back, "FLASHMOBILE  •  SERVICE PARTS", (-0.070, -0.042, 0.0019),
             0.0032, name="BackFlapPrint")
    add_box(back, "Signal Orange Ink", (0.067, -0.049, 0.0019),
            (0.026, 0.0040, 0.00014), 0.0004)
    add_text(left, "LIFT", (0.020, -0.006, 0.00055), 0.0026,
             rotation=(0.0, 0.0, math.radians(90.0)), name="LeftFlapFoldMark")
    add_text(right, "OPEN", (-0.055, -0.006, 0.00055), 0.0026,
             rotation=(0.0, 0.0, math.radians(-90.0)), name="RightFlapFoldMark")
    return roots


def add_tape(base):
    tape = make_root("TapeSeal", base, ROOT_PIVOTS["TapeSeal"],
                     "Separate removable clear packing tape with lift tab")
    tape["runtime_action"] = "Remove TapeSeal before opening the four lid roots"
    add_box(tape, "Clear PET Packing Tape", (0.0, 0.0, TAPE_TOPSTRIPE_CENTER_Z),
            (0.016, TAPE_TOPSTRIPE_DEPTH, TAPE_THICKNESS), 0.00016)
    for sign in (-1.0, 1.0):
        add_box(tape, "Clear PET Packing Tape",
                (0.0, sign * TAPE_LEG_CENTER_Y, TAPE_LEG_CENTER_Z),
                (0.016, TAPE_THICKNESS, TAPE_LEG_HEIGHT), 0.00016)
    add_box(tape, "Clear PET Packing Tape", (0.004, -0.0775, TAPE_PULL_TAB_CENTER_Z),
            (0.015, 0.012, 0.00062), 0.00055, (math.radians(28.0), 0.0, 0.0))
    return tape


def add_foam_tray(base):
    tray = make_root("FoamTray", base, ROOT_PIVOTS["FoamTray"],
                     "Independent three-slot ESD foam insert")
    tray["slot_count"] = 3
    z_offset = ROOT_PIVOTS["FoamTray"][2]
    local_z = lambda world_z: world_z - z_offset
    add_box(tray, "Blue Charcoal EVA Foam", (0.0, 0.0, local_z(0.018)),
            (0.214, 0.148, 0.022), 0.0032)
    for y in (-0.0665, 0.0665):
        add_box(tray, "Blue Charcoal EVA Foam", (0.0, y, local_z(0.0365)),
                (0.212, 0.015, 0.015), 0.0030)
    for x in (-0.0995, 0.0995):
        add_box(tray, "Blue Charcoal EVA Foam", (x, 0.0, local_z(0.0365)),
                (0.015, 0.118, 0.015), 0.0030)
    for x in (-0.0325, 0.0325):
        add_box(tray, "Blue Charcoal EVA Foam", (x, 0.019, local_z(0.0365)),
                (0.010, 0.112, 0.015), 0.0020)
    for index, x in enumerate((-0.065, 0.0, 0.065)):
        add_box(tray, "Foam Pocket Shadow", (x, 0.019, local_z(0.0302)),
                (0.046, 0.076, 0.0010), 0.0045)
        builder(tray, "Blue Charcoal EVA Foam").add_ring_wall(
            x, 0.019, (0.056, 0.087), (0.048, 0.078),
            local_z(0.044), local_z(0.0308), 0.009, 0.008, 5)
        if index != 1:
            add_box(tray, "Blue Charcoal EVA Foam", (x, -0.018, local_z(0.0318)),
                    (0.024, 0.003, 0.0012), 0.0012)
    add_text(tray, "ESD  •  SERVICE BATTERY INSERT", (-0.079, -0.063, local_z(0.039)),
             0.0025, material_name="Retail Sleeve Card", name="FoamTrayMoldedPrint")
    return tray


def add_receipt(base):
    receipt = make_root("Receipt", base, ROOT_PIVOTS["Receipt"], "Removable printed service receipt")
    receipt["runtime_action"] = "Lift or drag independently from the parcel insert"
    add_box(receipt, "Receipt Paper", (0.0, 0.0, 0.00028),
            (0.087, 0.044, 0.00055), 0.0010)
    add_box(receipt, "Retail Sleeve Card", (0.0392, 0.0184, 0.00064),
            (0.0060, 0.0060, 0.00016), 0.0003, (0.0, 0.0, math.radians(45.0)))
    add_box(receipt, "Kraft Paper Facing", (0.0, 0.013, 0.00067),
            (0.076, 0.00035, 0.00010), 0.00007)
    add_text(receipt,
             "FLASHMOBILE SERVICE\nASTRA ONE BATTERY\nOrder FM-24018\nItem: A1-BAT-SVC\nSerial: 24-018-03\nTest: sealed\nKeep dry  •  recycle",
             (-0.039, 0.015, 0.00075), 0.0030, name="ReceiptServicePrint")
    return receipt


def add_battery_pack(base):
    pack = make_root("BatteryPack", base, ROOT_PIVOTS["BatteryPack"],
                     "One removable sleeved ASTRA ONE service battery")
    pack["runtime_quantity_default"] = 1
    pack["runtime_quantity_range"] = "1..3; duplicate this root and offset each copy to a free foam slot"
    add_box(pack, "Retail Sleeve Card", (0.0, 0.0, 0.0010),
            (0.047, 0.076, 0.0020), 0.0015)
    for x in (-0.0222, 0.0222):
        add_box(pack, "Retail Sleeve Card", (x, 0.0, 0.0031),
                (0.0024, 0.071, 0.0042), 0.0008)
    add_box(pack, "Battery Foil Pouch", (0.0, 0.010, 0.0075),
            (0.041, 0.044, 0.010), 0.0032)
    for y in (-0.011, 0.032):
        add_box(pack, "Battery Foil Pouch", (0.0, y, 0.0127),
                (0.039, 0.0017, 0.00055), 0.00025)
    for x in (-0.0196, 0.0196):
        add_box(pack, "Battery Foil Pouch", (x, 0.010, 0.0127),
                (0.0016, 0.040, 0.00055), 0.00025)
    add_box(pack, "Battery Foil Pouch", (0.0, 0.0365, 0.0095),
            (0.014, 0.008, 0.0020), 0.0012)
    for x in (-0.0045, 0.0, 0.0045):
        add_box(pack, "Signal Orange Ink", (x, 0.0390, 0.0100),
                (0.0022, 0.0024, 0.0008), 0.0003)
    add_box(pack, "Retail Sleeve Card", (0.0, -0.0245, 0.0044),
            (0.045, 0.023, 0.0010), 0.0010)
    add_box(pack, "Signal Orange Ink", (0.0, -0.0136, 0.0050),
            (0.040, 0.0010, 0.00018), 0.00015)
    add_text(pack, "ASTRA ONE", (-0.020, -0.0220, 0.00502), 0.00325, name="BatterySleeveBrand")
    add_text(pack, "SERVICE BATTERY", (-0.020, -0.0290, 0.00502), 0.00215, name="BatterySleeveType")
    add_text(pack, "3.85 V", (-0.015, 0.005, 0.0130), 0.00255, name="BatteryCellPrint")
    add_text(pack, "LI-ION", (-0.015, -0.001, 0.0130), 0.00215, name="BatteryCellChemistry")
    return pack


def build_model():
    reset_scene()
    base = make_root("ParcelBase", None, ROOT_PIVOTS["ParcelBase"],
                     "Cardboard parcel shell, origin at bottom center")
    base["dimensions_m"] = [0.24, 0.18, 0.09]
    base["source_axes"] = "Blender X=width, Y=depth (front is -Y), Z=up"
    add_shell(base)
    add_flaps(base)
    add_tape(base)
    add_foam_tray(base)
    add_receipt(base)
    add_battery_pack(base)
    # The front and back outer panels meet at a narrow seam and sit above
    # the shorter left/right boards for a clean closed-lid layer stack.
    for (group_root, _material_name), accumulator in BUILDERS.items():
        if group_root.name in ("FlapFront", "FlapBack"):
            accumulator.vertices = [
                (x, y, z + OUTER_FLAP_STACK_OFFSET) for x, y, z in accumulator.vertices
            ]
    finalize_builders()
    roots = {obj.name: obj for obj in bpy.context.scene.objects if obj.name in REQUIRED_ROOTS}
    if set(roots) != set(REQUIRED_ROOTS):
        raise AssertionError("Missing named parcel roots: " + repr(set(REQUIRED_ROOTS) - set(roots)))
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and obj.parent is None:
            raise AssertionError("Unparented mesh in asset source: " + obj.name)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    export_model()
    print("SUPPLY_PARCEL_BUILD", bpy.app.version_string,
          json.dumps({"source": str(SOURCE), "glb_bytes": MODEL.stat().st_size,
                      "source_meshes": len([o for o in bpy.context.scene.objects if o.type == "MESH"])},
                     ensure_ascii=False))


def assembly_objects(base):
    objects = [base]
    for obj in bpy.context.scene.objects:
        parent = obj.parent
        while parent is not None:
            if parent == base:
                objects.append(obj)
                break
            parent = parent.parent
    return list(dict.fromkeys(objects))


def export_model():
    base = bpy.data.objects.get("ParcelBase")
    if base is None:
        raise AssertionError("ParcelBase root missing")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in assembly_objects(base):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = base
    bpy.ops.export_scene.gltf(
        filepath=str(MODEL), export_format="GLB", use_selection=True,
        export_apply=True, export_yup=True, export_cameras=False,
        export_lights=False, export_extras=True, export_texcoords=False,
        export_animations=False,
    )
    bpy.ops.object.select_all(action="DESELECT")


def duplicate_assembly(base, suffix):
    source_objects = assembly_objects(base)
    copies = {}
    collection = bpy.data.collections.new(suffix + "RenderOnly")
    bpy.context.scene.collection.children.link(collection)
    for obj in source_objects:
        duplicate = obj.copy()
        if obj.data is not None:
            duplicate.data = obj.data.copy()
        duplicate.name = suffix + "_" + obj.name
        collection.objects.link(duplicate)
        copies[obj] = duplicate
    for old, duplicate in copies.items():
        duplicate.parent = copies.get(old.parent)
        duplicate.matrix_parent_inverse = old.matrix_parent_inverse.copy()
        duplicate.matrix_basis = old.matrix_basis.copy()
    return collection, copies[base], copies


def aim_at(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_preview():
    scene = bpy.context.scene
    base = bpy.data.objects["ParcelBase"]
    original_objects = assembly_objects(base)
    old_hidden = {obj: obj.hide_render for obj in original_objects}
    closed_collection, closed, closed_map = duplicate_assembly(base, "Closed")
    open_collection, opened, open_map = duplicate_assembly(base, "Opened")
    closed.location.x = -0.185
    opened.location.x = 0.205
    for name, specification in FLAP_OPEN.items():
        flap = open_map[bpy.data.objects[name]]
        flap.rotation_euler[specification["axis_index"]] = math.radians(specification["degrees"])
    open_map[bpy.data.objects["TapeSeal"]].location.x += 1.2
    for obj in original_objects:
        obj.hide_render = True

    bpy.ops.mesh.primitive_plane_add(size=3.0, location=(0.0, 0.0, -0.0015))
    floor = bpy.context.object
    floor.name = "RENDER_ONLY_StudioFloor"
    floor.data.materials.append(make_material(
        "RENDER ONLY Neutral Slate", (0.14, 0.16, 0.19), 0.0, 0.82))
    world = bpy.data.worlds.new("Supply parcel neutral world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.24, 0.27, 0.31, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.42
    scene.world = world
    render_only = [floor]

    camera_data = bpy.data.cameras.new("SupplyParcelPreviewCameraData")
    camera = bpy.data.objects.new("RENDER_ONLY_SupplyParcelCamera", camera_data)
    scene.collection.objects.link(camera)
    camera.location = (0.045, -0.75, 1.05)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 0.98
    aim_at(camera, (0.045, 0.0, 0.025))
    scene.camera = camera
    render_only.append(camera)

    def area_light(name, location, energy, size, color, target=(0.02, 0.0, 0.03)):
        data = bpy.data.lights.new(name + "Data", "AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size
        data.color = color
        obj = bpy.data.objects.new("RENDER_ONLY_" + name, data)
        scene.collection.objects.link(obj)
        obj.location = location
        aim_at(obj, target)
        render_only.append(obj)

    area_light("WarmKey", (-0.35, -0.34, 0.52), 4.0, 0.50, (1.0, 0.80, 0.61))
    area_light("CoolFill", (0.44, -0.18, 0.42), 4.0, 0.48, (0.68, 0.81, 1.0))
    area_light("SoftRim", (0.05, 0.34, 0.48), 6.0, 0.42, (1.0, 0.91, 0.75))
    area_light("FrontFaceFill", (0.0, -0.42, 0.24), 45.0, 0.52,
               (1.0, 0.86, 0.68), target=(0.0, -0.085, 0.046))

    # Render-only caption anchors are not children of the exported model.
    sealed_anchor = make_root("RENDER_ONLY_SealedCaptionAnchor")
    unpacked_anchor = make_root("RENDER_ONLY_UnpackedCaptionAnchor")
    render_only.extend((sealed_anchor, unpacked_anchor))
    render_only.append(add_render_text(sealed_anchor, "SEALED", (-0.185, 0.19, 0.0004), 0.016,
                                      "Navy Service Ink", "RENDER_ONLY_SealedCaption", "CENTER"))
    render_only.append(add_render_text(unpacked_anchor, "UNPACKED", (0.205, -0.23, 0.0004), 0.016,
                                       "Navy Service Ink", "RENDER_ONLY_UnpackedCaption", "CENTER"))

    scene.render.filepath = str(PREVIEW)
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1000
    scene.render.resolution_percentage = 100
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    bpy.ops.render.render(write_still=True)

    for obj, hidden in old_hidden.items():
        obj.hide_render = hidden
    for obj in list(scene.objects):
        if obj.name.startswith("RENDER_ONLY_"):
            bpy.data.objects.remove(obj, do_unlink=True)
    for collection in (closed_collection, open_collection):
        for obj in list(collection.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(collection)
    scene.camera = None
    scene.world = None
    bpy.data.worlds.remove(world)


def local_bounds(root, mesh_objects):
    points = []
    inverse = root.matrix_world.inverted()
    for obj in mesh_objects:
        for corner in obj.bound_box:
            points.append(inverse @ (obj.matrix_world @ Vector(corner)))
    if not points:
        return None
    low = [min(point[i] for point in points) for i in range(3)]
    high = [max(point[i] for point in points) for i in range(3)]
    return {"min_m": [round(value, 7) for value in low],
            "max_m": [round(value, 7) for value in high],
            "size_m": [round(high[i] - low[i], 7) for i in range(3)]}


def finite_mesh_report(objects):
    mesh_count = 0
    source_triangles = 0
    for obj in objects:
        if obj.type != "MESH":
            continue
        mesh_count += 1
        for vertex in obj.data.vertices:
            if not all(math.isfinite(value) for value in vertex.co):
                raise AssertionError("Non-finite source coordinate: " + obj.name)
        for polygon in obj.data.polygons:
            source_triangles += max(0, len(polygon.vertices) - 2)
            if not all(math.isfinite(value) for value in polygon.normal):
                raise AssertionError("Non-finite source normal: " + obj.name)
    return mesh_count, source_triangles


def glb_validate():
    sys.path.insert(0, str(ROOT / "tools/art"))
    import validate_glb
    report = validate_glb.validate("supply_parcel", 18000)
    document, binary, byte_count = validate_glb.load(MODEL)
    nodes = document.get("nodes", [])
    names = [node.get("name", "") for node in nodes]
    for required in REQUIRED_ROOTS:
        if names.count(required) != 1:
            raise AssertionError("Expected one GLB node named " + required +
                                 ", found " + str(names.count(required)))
    if report["mesh_nodes"] > 50:
        raise AssertionError("GLB mesh-node limit exceeded: " + str(report["mesh_nodes"]))
    if len(document.get("materials", [])) > 12:
        raise AssertionError("GLB material limit exceeded")
    if any("uri" in resource for resource in document.get("buffers", [])):
        raise AssertionError("GLB has an external buffer URI")
    if any("uri" in resource for resource in document.get("images", [])):
        raise AssertionError("GLB has an external image URI")
    if document.get("images"):
        raise AssertionError("Supply parcel should not contain image textures")
    by_name = {node.get("name", ""): node for node in nodes}
    by_index = {index: node for index, node in enumerate(nodes)}
    if "mesh" in by_name["ParcelBase"]:
        raise AssertionError("ParcelBase must remain an empty assembly parent")
    for name in REQUIRED_ROOTS[1:]:
        node = by_name[name]
        if "mesh" in node:
            raise AssertionError(name + " must remain an independent transform root")
        if by_name["ParcelBase"].get("children", []).count(nodes.index(node)) != 1:
            raise AssertionError(name + " must be a direct ParcelBase child")
        children = [by_index[index] for index in node.get("children", [])]
        mesh_children = [child for child in children if "mesh" in child]
        if not mesh_children:
            raise AssertionError(name + " has no independent geometry child")
        if len(mesh_children) != len(children):
            raise AssertionError(name + " has a non-mesh child below its named part root")
    for mesh in document.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            normals = validate_glb.values(document, binary, primitive["attributes"]["NORMAL"])
            for normal in normals:
                length = math.sqrt(sum(component * component for component in normal))
                if not 0.985 <= length <= 1.015:
                    raise AssertionError("Non-unit GLB normal: " + repr(normal))
    if document.get("animations"):
        raise AssertionError("This parcel uses interactive local pivots, not baked animations")
    return report, document, byte_count


def roundtrip():
    if not SOURCE.exists():
        raise FileNotFoundError(SOURCE)
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
    MATS.clear()
    MATS.update({material.name: material for material in bpy.data.materials
                 if material.name in ASSET_MATERIALS})
    source_roots = {name: bpy.data.objects.get(name) for name in REQUIRED_ROOTS}
    if any(root is None or root.type != "EMPTY" for root in source_roots.values()):
        raise AssertionError("Retained source does not contain every exact named empty root")
    base = source_roots["ParcelBase"]
    source_meshes = assembly_objects(base)
    mesh_count, source_triangles = finite_mesh_report(source_meshes)
    if mesh_count > 50:
        raise AssertionError("Source mesh-object budget exceeded: " + str(mesh_count))
    if len({slot.material.name for obj in source_meshes if obj.type == "MESH"
            for slot in obj.material_slots}) > 12:
        raise AssertionError("Source material budget exceeded")
    source_group_report = {}
    for name, root in source_roots.items():
        if tuple(round(value, 6) for value in root.location) != \
                tuple(round(value, 6) for value in ROOT_PIVOTS[name]):
            raise AssertionError("Unexpected source pivot for " + name + ": " + repr(tuple(root.location)))
        if any(abs(value) > 1.0e-7 for value in root.rotation_euler):
            raise AssertionError("Default source root is not in the closed zero-angle pose: " + name)
        mesh_children = [obj for obj in bpy.context.scene.objects
                         if obj.parent == root and obj.type == "MESH"]
        if name != "ParcelBase" and not mesh_children:
            raise AssertionError("Named part has no direct mesh geometry: " + name)
        source_group_report[name] = {
            "pivot_blender_z_up_m": [round(value, 7) for value in root.location],
            "local_bounds_blender_z_up": local_bounds(root, mesh_children),
            "direct_mesh_children": len(mesh_children),
        }

    export_model()
    render_preview()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODEL))
    imported_roots = {obj.name: obj for obj in bpy.context.scene.objects if obj.name in REQUIRED_ROOTS}
    if set(imported_roots) != set(REQUIRED_ROOTS):
        raise AssertionError("GLB re-import lost required roots: " +
                             repr(set(REQUIRED_ROOTS) - set(imported_roots)))
    report, document, byte_count = glb_validate()
    imported_groups = {}
    for name, root in imported_roots.items():
        mesh_children = [obj for obj in bpy.context.scene.objects
                         if obj.parent == root and obj.type == "MESH"]
        children = [obj for obj in bpy.context.scene.objects if obj.parent == root]
        if name != "ParcelBase" and (not mesh_children or len(children) != len(mesh_children)):
            raise AssertionError("GLB re-import changed direct ownership for " + name)
        bounds = local_bounds(root, mesh_children)
        if name != "ParcelBase" and (bounds is None or any(value <= 0.0 for value in bounds["size_m"])):
            raise AssertionError("GLB re-import produced invalid group dimensions for " + name)
        expected = ROOT_PIVOTS[name]
        actual = tuple(float(value) for value in root.location)
        if any(abs(actual[i] - expected[i]) > 0.00015 for i in range(3)):
            raise AssertionError("GLB re-import changed the pivot for " + name + ": " + repr(actual))
        imported_groups[name] = {
            "pivot_imported_blender_z_up_m": [round(value, 7) for value in actual],
            "local_bounds_blender_z_up": bounds,
            "direct_mesh_children": len(mesh_children),
        }
    all_points = []
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            for vertex in obj.data.vertices:
                all_points.append(obj.matrix_world @ vertex.co)
    low = [min(point[i] for point in all_points) for i in range(3)]
    high = [max(point[i] for point in all_points) for i in range(3)]
    dimensions = [high[i] - low[i] for i in range(3)]
    if not (0.238 <= dimensions[0] <= 0.245 and
            0.180 <= dimensions[1] <= 0.190 and
            0.088 <= dimensions[2] <= 0.096):
        raise AssertionError("Closed parcel outside approximate target size: " + repr(dimensions))
    outer_lid_bottom_z = min(
        ROOT_PIVOTS[name][2] + OUTER_FLAP_STACK_OFFSET - OUTER_BOARD_THICKNESS / 2
        for name in ("FlapFront", "FlapBack"))
    inner_lid_top_z = max(
        ROOT_PIVOTS[name][2] + OUTER_BOARD_THICKNESS / 2
        for name in ("FlapLeft", "FlapRight"))
    outer_paper_top_z = max(
        ROOT_PIVOTS[name][2] + OUTER_FLAP_STACK_OFFSET + OUTER_FLAP_FACE_CENTER_Z +
        OUTER_FLAP_FACE_THICKNESS / 2
        for name in ("FlapFront", "FlapBack"))
    tape_top_clearance = (
        ROOT_PIVOTS["TapeSeal"][2] + TAPE_TOPSTRIPE_LOWER_Z - outer_paper_top_z
    )
    outer_paper_wall_y = 0.09 + EXTERIOR_FACING_STANDOFF
    tape_leg_clearance = TAPE_LEG_CENTER_Y - TAPE_THICKNESS / 2 - outer_paper_wall_y
    mechanical_clearances = {
        "outer_inner_board_vertical_gap_m": outer_lid_bottom_z - inner_lid_top_z,
        "tape_topstripe_above_outerpaper_m": tape_top_clearance,
        "tape_leg_outside_outerpaper_m": tape_leg_clearance,
        "tape_topstripe_leg_y_overlap_m": (
            TAPE_TOPSTRIPE_DEPTH / 2 - (TAPE_LEG_CENTER_Y + TAPE_THICKNESS / 2)
        ),
        "tape_topstripe_leg_z_overlap_m": TAPE_LEG_TOP_Z - TAPE_TOPSTRIPE_LOWER_Z,
    }
    if OUTER_FLAP_STACK_OFFSET < OUTER_BOARD_THICKNESS + OUTER_FLAP_FACE_THICKNESS:
        raise AssertionError("Outer flap stack offset does not clear the board and facing thickness")
    if any(value <= 0.0 for value in mechanical_clearances.values()):
        raise AssertionError("Parcel mechanical clearances must all be positive: " +
                             repr(mechanical_clearances))
    if tape_top_clearance + 1.0e-9 < TAPE_TOP_CLEARANCE:
        raise AssertionError("Tape top stripe is below its required paper clearance")
    if tape_leg_clearance + 1.0e-9 < TAPE_LEG_CLEARANCE:
        raise AssertionError("Tape side legs are too close to the outer paper facings")
    build_hash = bpy.app.build_hash
    if isinstance(build_hash, bytes):
        build_hash = build_hash.decode("ascii", errors="replace")
    stats = {
        "asset": "Original FlashMobile ASTRA ONE spare-parts delivery parcel",
        "blender_version": bpy.app.version_string,
        "blender_build_hash": str(build_hash),
        "units": "meters",
        "source_axes": "Blender Z-up; X is width, Y is depth, and the labeled front faces -Y",
        "glb_axes": "glTF Y-up; coordinates map from Blender as (x, y, z) to (x, z, -y)",
        "source_file": "assets/source/supply_parcel.blend",
        "glb_file": "assets/models/supply_parcel.glb",
        "preview_file": "docs/previews/supply_parcel.png",
        "source_mesh_objects": mesh_count,
        "source_triangle_count": source_triangles,
        "glb_bytes": byte_count,
        "glb_unique_meshes": report["unique_meshes"],
        "glb_mesh_nodes": report["mesh_nodes"],
        "glb_triangles_instances": report["triangles_instances"],
        "glb_material_count": len(document.get("materials", [])),
        "embedded_images": len(document.get("images", [])),
        "external_uris": sum("uri" in item for item in document.get("buffers", [])) +
                         sum("uri" in item for item in document.get("images", [])),
        "closed_glb_bounds_blender_z_up_m": {
            "min": [round(value, 7) for value in low],
            "max": [round(value, 7) for value in high],
            "size": [round(value, 7) for value in dimensions],
        },
        "approximate_cardboard_body_dimensions_m": [0.24, 0.18, 0.085],
        "closed_lid_seam_gap_m": round(
            abs(ROOT_PIVOTS["FlapBack"][1] - ROOT_PIVOTS["FlapFront"][1]) -
            2 * OUTER_FLAP_DEPTH, 7),
        "outer_flap_stack_offset_m": OUTER_FLAP_STACK_OFFSET,
        "exterior_facing_standoff_m": EXTERIOR_FACING_STANDOFF,
        "mechanical_clearances_m": {
            name: round(value, 7) for name, value in mechanical_clearances.items()
        },
        "limits": {"triangles_max": 18000, "mesh_nodes_max": 50, "materials_max": 12},
        "flap_interaction": FLAP_OPEN,
        "root_pivots_blender_z_up_m": ROOT_PIVOTS,
        "source_groups": source_group_report,
        "glb_groups": imported_groups,
        "validation": {
            "source_blend_reopened": True,
            "reexported_from_reopened_source": True,
            "glb_imported_into_fresh_blender_scene": True,
            "exact_independent_roots": list(REQUIRED_ROOTS),
            "finite_positions_and_normals": True,
            "unit_normals": True,
            "dimensions_and_pivots_roundtrip": True,
            "material_and_geometry_budgets": True,
            "mechanical_clearances_positive": all(
                value > 0.0 for value in mechanical_clearances.values()),
            "no_external_texture_or_buffer_uris": True,
            "render_only_objects_excluded": True,
            "godot_import": "Not run in this asset task; lead handoff check remains.",
        },
        "render": {
            "renderer": "Blender Cycles CPU",
            "resolution": [1600, 1000],
            "samples": 40,
            "states": ["sealed parcel", "opened parcel with four flaps rotated and seal removed"],
        },
        "provenance": (
            "All parcel, foam, sleeve, battery, receipt, barcode and monoline lettering geometry and copy "
            "are original project work. No third-party model, font, image, texture, paid provider or external "
            "GLB dependency was used. The existing Inter font and OFL-1.1 notice remain untouched for other assets."
        ),
        "reproduction": [
            ".tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_supply_parcel.py",
            ".tools/blender-4.5.16/blender-4.5.16-windows-x64/blender.exe -b -t 4 --python tools/art/generate_supply_parcel.py -- --roundtrip",
        ],
    }
    STATS.write_text(json.dumps(stats, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    write_docs(stats)
    print("SUPPLY_PARCEL_ROUNDTRIP_PASS", json.dumps({
        "source_mesh_objects": mesh_count,
        "source_triangle_count": source_triangles,
        "glb_mesh_nodes": report["mesh_nodes"],
        "glb_triangles_instances": report["triangles_instances"],
        "materials": len(document.get("materials", [])),
        "bytes": byte_count,
        "bounds_m": [round(value, 6) for value in dimensions],
    }, ensure_ascii=False))


def write_docs(stats):
    lines = [
        "# Supply parcel",
        "",
        "Original small FlashMobile spare-parts delivery parcel, authored for the Stage 3 inventory and delivery interaction. The closed assembly is about 240 × 180 × 90 mm; the retained GLB includes a kraft corrugated shell, scored hinged lid panels, removable clear PET seal, dark ESD foam insert, one sleeved ASTRA ONE battery pack and a loose printed service receipt.",
        "",
        "![Closed and opened supply parcel](previews/supply_parcel.png)",
        "",
        f"The closed front and back outer boards leave a {stats['closed_lid_seam_gap_m'] * 1000:.1f} mm center seam and sit {stats['outer_flap_stack_offset_m'] * 1000:.1f} mm above the inner left/right boards. Exterior paper facings stand {stats['exterior_facing_standoff_m'] * 1000:.1f} mm beyond the shell wall planes. Label, battery and receipt strokes use the original monoline glyph geometry with stronger contrast and weight.",
        "",
        "## Named interaction nodes",
        "",
        "| Exact root | Local pivot / purpose |",
        "| --- | --- |",
        "| ParcelBase | Bottom center of the parcel body; Blender source translation (0, 0, 0). |",
        "| TapeSeal | Center of the top seam, source translation (0, 0, 0.085 m). Remove this root before opening flaps. |",
        "| FlapFront | Front hinge at (0, -0.09, 0.085 m); printed label faces outward when closed. |",
        "| FlapBack | Rear hinge at (0, 0.09, 0.085 m). |",
        "| FlapLeft | Left hinge at (-0.12, 0, 0.085 m). |",
        "| FlapRight | Right hinge at (0.12, 0, 0.085 m). |",
        "| FoamTray | Insert bottom-center pivot at (0, 0, 0.007 m); three battery wells are spaced across X. |",
        "| Receipt | Slip center at (0, -0.049, 0.044 m); lift independently. |",
        "| BatteryPack | Pack bottom-center at (0, 0.019, 0.030 m); duplicate this root for order quantities 2 or 3. The model and its labels show one default pack and no fixed quantity. |",
        "",
        "All lid roots are children of ParcelBase and have a zero rotation in the exported closed pose. Values below rotate the flap about its own local hinge axis; no animation is baked into the GLB.",
        "",
        "| Flap | Blender local axis and open angle | Y-up glTF mapped axis and angle |",
        "| --- | --- | --- |",
    ]
    for name in ("FlapFront", "FlapBack", "FlapLeft", "FlapRight"):
        flap = stats["flap_interaction"][name]
        lines.append(f"| {name} | {flap['axis_blender']} {flap['degrees']:+.0f}° | "
                     f"{flap['mapped_gltf_axis']} {flap['mapped_gltf_degrees']:+.0f}° |")
    lines.extend([
        "",
        "Source axes are Blender Z-up: X is parcel width, Y is depth, and the labeled front is -Y. The GLB is exported Y-up with the right-handed coordinate map (x, y, z) → (x, z, -y). This keeps front and back X-axis hinges unchanged; source Y-axis hinges map to the opposite-sign GLB Z-axis. Root translations in the table are the authored Blender-meter coordinates before that Y-up conversion.",
        "",
        "The pack root is the runtime quantity unit: one instance is included by default, and the foam insert provides three matching slots. Receipt and pack transforms are independent of the flap roots. The four flap rotations are one-axis local rotations around their authored hinge origins. TapeSeal is a distinct root and should be removed before a flap rotates.",
        "",
        "## Measured asset cost and checks",
        "",
        f"- Blender {stats['blender_version']} build {stats['blender_build_hash']}; source mesh objects {stats['source_mesh_objects']:,}; source triangulated faces {stats['source_triangle_count']:,}.",
        f"- GLB {stats['glb_bytes']:,} bytes; {stats['glb_mesh_nodes']} mesh nodes; {stats['glb_triangles_instances']:,} triangle instances; {stats['glb_material_count']} shared PBR materials; embedded images {stats['embedded_images']}; external URIs {stats['external_uris']}.",
        "- Re-imported closed GLB bounds in Blender source axes: " +
        ", ".join(f"{value * 1000:.1f} mm" for value in stats["closed_glb_bounds_blender_z_up_m"]["size"]) + ".",
        "- Validation reopened the retained blend, re-exported the GLB from it, imported that GLB into a fresh Blender scene, checked exact named roots, direct mesh ownership, pivot translations, closed dimensions, finite positions, unit normals, embedded dependencies and triangle/material/node limits.",
        "- The single Blender Cycles preview shows the sealed asset and a second open copy with the four flaps at their documented angles and the removable tape taken away. Render-only staging meshes, floor, lights and camera are excluded from the GLB and retained blend.",
        "- Godot import and runtime interaction were not performed in this bounded asset task; the lead can verify the import and wire the root nodes into Stage 3.",
        "",
        "## Provenance and reproduction",
        "",
        stats["provenance"],
        "",
        "~~~powershell",
        *stats["reproduction"],
        "~~~",
        "",
        "Authored outputs: tools/art/generate_supply_parcel.py, assets/source/supply_parcel.blend, assets/source/supply_parcel_stats.json, assets/models/supply_parcel.glb, docs/previews/supply_parcel.png and docs/SUPPLY_PARCEL.md.",
    ])
    DOC.write_text("\n".join(lines) + "\n", encoding="utf-8")


if "--roundtrip" in sys.argv:
    roundtrip()
else:
    build_model()
