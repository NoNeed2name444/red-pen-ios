"""Render the supplementary Stethoscore miniatures with the motion studio lighting."""
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Motion"))
sys.path.insert(1, str(Path(__file__).resolve().parent))
from render import block, cylinder, material, ring, rod, studio, wire


def contact_surface(scene):
    """Cast each prop's own shadow on the plane that supports it."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    lowest = float('inf')
    for obj in scene.objects:
        if obj.type not in {'MESH', 'CURVE'}:
            continue
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        row = evaluated.matrix_world[2]
        for vertex in mesh.vertices:
            x, y, z = vertex.co
            lowest = min(lowest, row[0] * x + row[1] * y + row[2] * z + row[3])
        evaluated.to_mesh_clear()
    bpy.ops.mesh.primitive_plane_add(size=32, location=(0, 0, lowest - .001))
    floor = bpy.context.object
    floor.name = 'Transparent studio floor'
    floor.is_shadow_catcher = True
    floor.data.materials.append(material('Neutral studio floor', 'C2C2C2', roughness=.86, coat=0))


def sheet(x, y, z, width, depth, paper, ink):
    block((x, y, z), (width, depth, 0.065), paper, 0.026)
    for j, length in enumerate((0.67, 0.55, 0.63)):
        block((x - width * 0.1, y + depth * (0.28 - 0.17 * j), z + 0.034),
              (width * length, 0.045, 0.008), ink, 0.004)


def inbox(accent, paper, ink):
    block((0, 0, 0.14), (2.35, 1.7, 0.22), accent, 0.12)
    block((0, 0.72, 0.39), (2.26, 0.17, 0.58), accent, 0.07)
    for x in (-1.045, 1.045):
        block((x, 0.025, 0.34), (0.20, 1.42, 0.47), accent, 0.065)
    sheet(-0.17, -0.08, 0.29, 1.42, 1.12, paper, ink)
    sheet(0.14, 0.02, 0.36, 1.42, 1.12, paper, ink)


def sliders(accent, paper, ink):
    block((0, 0, 0.19), (2.1, 1.6, 0.34), accent, 0.15)
    for x, y in [(-0.55, 0.25), (0, -0.27), (0.55, 0.12)]:
        block((x, 0, 0.363), (0.12, 1.12, 0.028), ink, 0.023)
        cylinder((x, y, 0.42), 0.175, 0.14, paper)


def review(accent, paper, ink):
    block((0, 0, 0.12), (1.91, 1.67, 0.2), accent, 0.12)
    sheet(0, 0, 0.26, 1.63, 1.42, paper, ink)
    center = Vector((0.35, -0.19, 0.50))
    tilt = (0.22, -0.20, 0)
    ring(center, 0.46, 0.085, accent, tilt)
    rod(center + Vector((0.25, -0.34, -0.09)),
        center + Vector((0.62, -0.84, -0.23)), 0.105, ink)


def edit(accent, paper, ink):
    sheet(0, 0, 0.19, 1.89, 1.63, paper, ink)
    tip = Vector((-0.67, -0.63, 0.23))
    axis = Vector((0.73, 0.62, 0.29)).normalized()
    rod(tip, tip + axis * 0.12, 0.014, ink, 0.05)
    rod(tip + axis * 0.12, tip + axis * 0.35, 0.05, paper, 0.125)
    rod(tip + axis * 0.35, tip + axis * 1.97, 0.125, accent)
    rod(tip + axis * 1.97, tip + axis * 2.12, 0.125, ink)


def exam_paper(accent, paper, ink):
    rounded_card(.046, -.033, .065, accent, 1.54, 1.92, -.091, thickness=.043)
    for i in range(5):
        rounded_card(.012 - i * .021, .035 + i * .004, .089 + i * .013, paper, 1.487, 1.86, thickness=.014)
    block((-.07, .66, .152), (1.335, .332, .006), accent, .003)
    printed('MOCK EXAM', (-.07, .666, .159), .154, ink)
    for y in (.278, -.055, -.387, -.698):
        block((-.26, y + .063, .151), (.887, .022, .005), ink, .003)
        for x in (-.554, -.237, .075, .385):
            ring((x, y - .066, .151), .028, .008, accent)
            block((x + .074, y - .066, .152), (.073, .016, .004), ink, .002)


def exam_result(accent, paper, ink):
    block((0, 0, 0.15), (1.97, 1.67, 0.25), ink, 0.12)
    for x, height in [(-0.57, 0.37), (0, 0.66), (0.57, 0.94)]:
        block((x, 0.15, 0.275 + height / 2), (0.37, 0.59, height), accent, 0.065)
    ring((0.20, -0.47, 0.325), 0.27, 0.052, paper)
    wire([(0.05, -0.48, 0.345), (0.16, -0.58, 0.345), (0.35, -0.36, 0.345)], 0.041, paper)


def exam_break(accent, paper, ink):
    cylinder((0, 0, 0.10), 0.81, 0.17, ink)
    cylinder((0, 0, 0.27), 0.57, 0.22, paper)
    cylinder((0, 0, 0.58), 0.59, 0.60, accent, radius2=0.66)
    cylinder((0, 0, 0.889), 0.537, 0.035, ink)
    ring((0, 0, 0.905), 0.610, 0.050, accent)
    ring((0.67, 0, 0.62), 0.31, 0.093, accent, (1.5708, 0, 0))


arguments = sys.argv[sys.argv.index("--") + 1:]
output = Path(arguments[0])
output.mkdir(parents=True, exist_ok=True)
objects = {
    "importTray": (inbox, "5F887B"),
    "generationSettings": (sliders, "7286A1"),
    "draftReview": (review, "6185A7"),
    "editSet": (edit, "A87A59"),
    "mockPaper": (exam_paper, "8C78AB"),
    "examResults": (exam_result, "927CAD"),
    "examBreak": (exam_break, "9479A5"),
}
from miniatures import OBJECTS, printed, rounded_card
from collection import OBJECTS as COLLECTION

objects.update(OBJECTS)
objects.update(COLLECTION)

# Keep the face of each prop legible at the size used in the app. The top-down
# views preserve printed marks and controls, while anatomy and instruments
# need more of their front or profile visible.
view_directions = {
    'top': (.33, -.48, .78),
    'front': (.31, -.83, .46),
    'profile': (.52, -.65, .53),
}
artwork_views = {
    'top': 'account accuracy audioRecord calculator cardQA clipboard3d cloze convertSet customSession devicePair draftReview editSet '
           'folder generationSettings home imageOcclusion importTray lens mcq mockPaper questionTwins report ruleBook '
           'scanPreview settings sources syllabus tutor'.split(),
    'front': 'anatomy3d anki brain3d cases clinicalScore dna3d exam examTarget explainBack heart3d labValues library narrate '
             'pacing privacy reminders spokenPatient trophy3d'.split(),
    'profile': 'capsule3d commute microscope3d osce support syringe3d ward'.split(),
}
views = {name: view_directions[view] for view, names in artwork_views.items() for name in names}
inspect_back = os.getenv('STETHO_ART_VIEW') == 'back'
for name in arguments[1:] or objects:
    build, color = objects[name]
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    build(material("Satin housing", color, .06, .46, coat=.07),
          material("Ivory paper and fittings", "F3EEE5", .015, .61, coat=.02),
          material("Graphite polymer", "34484C", .04, .48, coat=.04))
    direction = (-.44, .78, .48) if inspect_back else views.get(name, (.34, -.71, .61))
    scene = studio(editorial=True, view_direction=direction)
    if not inspect_back:
        contact_surface(scene)
    scene.cycles.max_bounces = 6
    scene.cycles.adaptive_threshold = .045
    scene.render.threads = int(os.getenv("STETHO_ART_THREADS", "2"))
    if name == "pacing":
        scene.cycles.max_bounces = 8
        scene.cycles.transmission_bounces = 6
        scene.cycles.film_transparent_glass = True
    scene.render.resolution_x = scene.render.resolution_y = int(os.getenv("STETHO_ART_SIZE", "384"))
    scene.cycles.samples = int(os.getenv("STETHO_ART_SAMPLES", "72"))
    scene.render.filepath = str(output / f"{name}.png")
    bpy.ops.render.render(write_still=True)
