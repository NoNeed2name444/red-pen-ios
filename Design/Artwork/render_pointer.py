"""Render the live guide pointer as a seamless, transparent 3D loop."""
import math
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True

import bpy

root = Path(__file__).resolve().parent
sys.path[:0] = [str(root.parent / "Motion"), str(root)]
from render import block, material, studio
from miniatures import sign

output = Path(sys.argv[sys.argv.index("--") + 1])
output.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
base = material("Jade rubber collar", "24534D", .12, .39)
enamel = material("Satin jade enamel", "77C4AC", .25, .32)
accent = material("Opal inlay", "F1F5E7", .17, .31)
outline = [(0, -1.01), (.68, -.06), (.35, -.06), (.35, .80), (.26, .89),
           (-.26, .89), (-.35, .80), (-.35, -.06), (-.68, -.06)]
shell = sign([(x, y, -0.14) for x, y in outline], 0.25, base)
face = sign([(x * 0.88, y * 0.90 + 0.012, 0.080) for x, y in outline], 0.13, enamel)
inlay = block((0, 0.43, 0.215), (0.08, 0.45, 0.025), accent, 0.012)
rig = bpy.data.objects.new("Pointer pivot", None)
bpy.context.collection.objects.link(rig)
for part in (shell, face, inlay):
    part.parent = rig

scene = studio(editorial=True)
scene.camera.location = (0, 0, 8)
scene.camera.rotation_euler = (0, 0, 0)
scene.camera.data.ortho_scale = 2.65
scene.render.resolution_x = scene.render.resolution_y = 144
scene.render.threads = 2
scene.cycles.samples = int(os.environ.get("STETHO_POINTER_SAMPLES", "40"))
for frame in range(32):
    phase = math.tau * frame / 32
    pulse = .5 - .5 * math.cos(phase)
    # The shaft rolls and rises around its nose so the tip continues to indicate the target.
    rig.rotation_euler = (.18 + .13 * pulse, .16 * math.sin(phase), .032 * math.sin(phase))
    rig.location.y = .028 * pulse
    scene.render.filepath = str(output / f"{frame:02}.png")
    bpy.ops.render.render(write_still=True)
