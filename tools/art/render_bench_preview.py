"""Reopen the retained shop source and render an unobstructed service detail."""
import bpy
from pathlib import Path
from mathutils import Vector

root=Path(__file__).resolve().parents[2]
bpy.ops.wm.open_mainfile(filepath=str(root/'assets/source/shop.blend'))
cam=bpy.context.scene.camera
cam.location=(.5,-2.8,4.5)
cam.rotation_euler=(Vector((1.7,3.1,1.2))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.ortho_scale=4.7
scene=bpy.context.scene
scene.render.resolution_x=1200
scene.render.resolution_y=1000
scene.render.filepath=str(root/'docs/previews/repair_bench.png')
bpy.ops.render.render(write_still=True)
