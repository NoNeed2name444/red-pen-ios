"""Dedicated forms for the studio collection, including the attributed HRA meshes."""
import math
import os
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

from miniatures import check, lathe, rounded_card, rules, sign, tube
from render import block, cylinder, material, ring, rod, wire


def sphere(at, proportions, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=1, location=at)
    part = bpy.context.object
    part.scale = proportions
    part.data.materials.append(mat)
    for face in part.data.polygons:
        face.use_smooth = True
    return part


def desk(accent, paper, ink):
    block((0, 0, .14), (2.4, 1.64, .22), ink, .11)
    rounded_card(-.48, -.04, .284, accent, 1.18, 1.23, -.13)
    rounded_card(-.46, -.02, .349, paper, 1.04, 1.10, -.13)
    rules(-.51, .25, .395, ink, .56)
    for index, height in enumerate((.19, .32, .51)):
        block((.29 + .24 * index, .18, .25 + height / 2), (.17, .65, height), accent, .045)
    ring((.58, -.39, .31), .24, .04, paper)


def library(accent, paper, ink):
    block((0, .08, .13), (2.4, 1.41, .22), ink, .10)
    for i, (width, height) in enumerate(((.38, 1.31), (.43, 1.13), (.32, 1.43), (.46, 1.20))):
        x = -.69 + i * .45
        z = .245 + height / 2
        cover = accent if i % 2 == 0 else ink
        block((x, .14, z), (width - .054, .81, height - .049), paper, .019)
        for offset in (-(width-.03)/2, (width-.03)/2):
            block((x+offset, .12, z), (.038, .94, height), cover, .012)
        block((x, -.327, z), (width, .109, height), cover, .037)
        block((x, -.384, z + height*.22), (width*.63, .014, .13), paper, .009)
        for mark in (-1, 0, 1):
            block((x, -.386, z - height*.27 + mark*.036), (width*.58, .012, .012), paper, .004)


def sources(accent, paper, ink):
    for i in range(3):
        x, y, z = -.15 + i * .16, .10 - i * .052, .063 + i * .027
        rounded_card(x, y, z, (accent, ink, paper)[i], 1.48, 1.66, (i - 1) * .1, thickness=.028)
    rules(.03, .39, .134, ink, .84, 4)
    block((.52, -.41, .15), (.30, .37, .043), accent, .017)
    check(.52, -.41, .175, paper, .085)


def progress(accent, paper, ink):
    block((0, 0, .14), (2.23, 1.6, .23), ink, .10)
    rounded_card(0, 0, .282, paper, 2.03, 1.41)
    for i, value in enumerate((.26, .45, .66, .94)):
        x = -.66 + .44 * i
        block((x, .1, .32 + value / 2), (.27, .77, value), accent, .042)
        block((x, -.46, .326), (.22, .032, .012), ink, .004)


def lens(accent, paper, ink):
    rounded_card(-.23, .10, .12, paper, 1.62, 1.51, -.10)
    rules(-.42, .47, .165, ink, .63, 4)
    center = Vector((.17, .21, .42))
    ring(center, .53, .065, accent)
    ring(center + Vector((0, 0, .023)), .46, .023, ink)
    glass = material("Optical lens", "C7E5D8", 0, .16, .82, .14)
    cylinder(center, .46, .041, glass)
    rod((.49, -.16, .40), (.70, -.37, .33), .067, ink)
    rod((.63, -.30, .35), (1.01, -.71, .19), .118, accent)


def exam(accent, paper, ink):
    felt = material('Woven mortarboard cloth', '494258', roughness=.81, coat=0)
    piping = material('Tassel cord and fringe', 'CBB38A', roughness=.58, coat=.04)
    lathe([(.48, .063), (.53, .072), (.547, .125), (.59, .315), (.608, .389), (.495, .391), (.471, .134)], felt)
    ring((0, 0, .083), .513, .019, felt)
    sign([(-1.01, 0, .376), (0, -1.01, .376), (1.01, 0, .376), (0, 1.01, .376)], .067, felt)
    cylinder((0, 0, .448), .060, .023, felt)
    tube([(0, 0, .466), (.26, -.24, .461), (.455, -.415, .457), (.577, -.488, .430),
          (.602, -.511, .334), (.605, -.514, .274)], .018, piping)
    rod((.605, -.514, .280), (.606, -.515, .211), .043, piping)
    for i in range(9):
        angle = i * math.tau / 9
        x, y = math.cos(angle), math.sin(angle)
        rod((.605 + x * .020, -.514 + y * .020, .237),
            (.618 + x * .048, -.529 + y * .046, .064 + x * .013), .010, piping)


def clock(accent, paper, ink):
    block((0, .08, .12), (1.48, 1.28, .22), ink, .12)
    cylinder((0, 0, .28), .74, .30, accent)
    cylinder((0, 0, .445), .63, .046, paper)
    ring((0, 0, .467), .653, .022, ink)
    for i in range(12):
        angle = i * math.tau / 12
        block((.522 * math.cos(angle), .522 * math.sin(angle), .479), (.076, .026, .017), ink, .005, angle)
    rod((0, 0, .506), (-.21, .28, .506), .034, ink)
    rod((0, 0, .528), (.39, .16, .528), .023, accent)
    cylinder((0, 0, .532), .069, .040, ink)
    rod((0, .66, .34), (0, .87, .34), .076, ink)
    rod((0, .81, .34), (0, .95, .34), .116, accent)
    rod((.43, .58, .34), (.51, .68, .34), .062, ink)
    rod((.48, .64, .34), (.57, .74, .34), .087, accent)


def tutor(accent, paper, ink):
    for x, y, z, shade, angle in ((-.44, .22, .17, accent, -.13), (.35, -.26, .32, paper, .13)):
        rounded_card(x, y, z, shade, 1.39, 1.01, angle)
        sign([(x - .39, y - .36, z - .027), (x - .11, y - .57, z - .027),
              (x - .04, y - .38, z - .027)], .05, shade)
        for dot in range(3):
            cylinder((x + .20 * (dot - 1), y, z + .052), .048, .035, paper if shade == accent else ink)


def settings(accent, paper, ink):
    block((0, 0, .17), (2.07, 1.50, .30), accent, .11)
    for x, depth in ((-.50, .39), (.42, .50)):
        cylinder((x, .04, .353), depth, .05, ink)
        cylinder((x, .04, .438), depth * .83, .15, paper)
        for i in range(24):
            a = i * math.tau / 24
            block((x + depth * .80 * math.cos(a), .04 + depth * .80 * math.sin(a), .447),
                  (.068, .028, .085), paper, .007, a)
        block((x + depth * .25, .12, .523), (.16, .033, .021), ink, .006, .61)


def account(accent, paper, ink):
    rounded_card(0, 0, .122, accent, 1.98, 1.248, thickness=.035)
    rounded_card(0, 0, .142, paper, 1.90, 1.166, thickness=.009)
    block((-.503,.02,.148),(.574,.750,.009),accent,.004)
    cylinder((-.503,.146,.158),.103,.011,paper)
    sphere((-.503,-.103,.158),(.174,.117,.008),paper)
    rules(.349,.258,.154,ink,.655,3)
    block((.287,-.31,.148),(.36,.033,.008),accent,.003)


def reminders(accent, paper, ink):
    previous = set(bpy.context.scene.objects)
    lathe([(.60, .27), (.70, .28), (.72, .32), (.63, .40), (.53, .55),
           (.47, .79), (.41, .94), (.31, 1.04), (.16, 1.10), (.083, 1.11),
           (.083, 1.01), (.24, .99), (.37, .87), (.42, .73), (.47, .51), (.60, .33)], accent)
    ring((0, 0, .30), .683, .026, paper)
    rod((0, 0, .69), (0, 0, .17), .045, ink)
    sphere((0, 0, .153), (.147, .147, .145), paper)
    cylinder((0, 0, 1.106), .093, .069, ink)
    ring((0, 0, 1.17), .135, .045, ink, (math.pi / 2, 0, 0))
    bpy.context.view_layer.update()
    pivot = Matrix.Translation((0, 0, .58))
    tilt = pivot @ Matrix.Rotation(-.47, 4, 'X') @ pivot.inverted()
    for part in set(bpy.context.scene.objects) - previous:
        part.matrix_world = tilt @ part.matrix_world


def microphone(accent, paper, ink):
    steel = material('Woven microphone grille', 'A4A9AE', metallic=.54, roughness=.43, coat=.04)
    cylinder((0, 0, .107), .61, .164, ink)
    cylinder((0, 0, .35), .092, .39, accent)
    tube([(-.41, 0, .945), (-.39, 0, .64), (0, 0, .55), (.39, 0, .64), (.41, 0, .945)], .048, accent)
    for x in (-1, 1):
        rod((x*.282, 0, .94), (x*.432, 0, .94), .082, ink)
    cylinder((0, 0, .82), .285, .264, accent)
    lathe([(.018,.93),(.267,.93),(.294,.99),(.294,1.31),(.278,1.42),(.236,1.50),
           (.151,1.55),(.002,1.59)], steel)
    for i in range(12):
        ring((0, 0, .992+i*.03), .294, .0075, ink)
    for i in range(30):
        angle = i * math.tau / 30
        x, y = math.cos(angle), math.sin(angle)
        tube([(.287*x,.287*y,.983),(.295*x,.295*y,1.31),(.271*x,.271*y,1.43),
              (.221*x,.221*y,1.51),(.12*x,.12*y,1.56)], .005, ink)


def capsule(accent, paper, ink):
    # Two rounded shells share a fitted, flush seam around the centerline.
    radius = .345
    for direction, shade in ((1, accent), (-1, paper)):
        curve = [(radius * math.cos(theta * math.pi / 32), .48 + radius * math.sin(theta * math.pi / 32))
                 for theta in range(17)]
        outer = [(.001, .001), (radius - .021, .001), (radius, .031), *curve, (.001, .825)]
        profile = [(max(.001, r), z * direction) for r, z in outer]
        shell = lathe(profile if direction == 1 else profile[::-1], shade)
        axis = Vector((.86, -.51, 0)).normalized()
        shell.rotation_euler = axis.to_track_quat('Z', 'Y').to_euler()
        shell.location.z = radius + .01


def clipboard(accent, paper, ink):
    block((0, 0, .15), (1.67, 2.17, .24), accent, .09)
    rounded_card(0, -.08, .297, paper, 1.43, 1.82)
    block((0, .88, .358), (.78, .34, .11), ink, .038)
    rod((-.24, 1.02, .409), (.24, 1.02, .409), .036, paper)
    for row in range(3):
        y = .45 - .50 * row
        ring((-.44, y, .348), .102, .018, accent)
        check(-.44, y, .352, ink, .077)
        rules(.17, y, .345, ink, .62, 2)


def dna(accent, paper, ink):
    cylinder((0, 0, .106), .70, .20, ink)
    cylinder((0, 0, .24), .57, .07, accent)
    for offset, mat in ((0, accent), (math.pi, paper)):
        tube([(.37 * math.cos(i * .285 + offset), .37 * math.sin(i * .285 + offset), .29 + .069 * i)
              for i in range(24)], .076, mat)
    for i in range(1, 24, 2):
        x,y,z = .37 * math.cos(i * .285), .37 * math.sin(i * .285), .29 + .069 * i
        rod((-x, -y, z), (x, y, z), .033, ink)


def microscope(accent, paper, ink):
    block((0, 0, .14), (1.42, 1.43, .24), accent, .12)
    block((0, -.10, .25), (1.17, 1.13, .12), ink, .07)
    block((0, .38, .85), (.51, .42, 1.24), paper, .095)
    block((0, .17, 1.40), (.51, .68, .24), paper, .070)
    cylinder((0, -.23, .38), .175, .17, ink)
    cylinder((0, -.23, .474), .123, .035, paper)
    block((0, -.10, .65), (1.05, .84, .14), ink, .058)
    rounded_card(0, -.23, .739, paper, .53, .23)
    block((0, -.23, .786), (.18, .112, .016), accent, .006)
    for x in (-.34, .34):
        block((x, -.23, .765), (.18, .04, .048), paper, .013)
    for x, outer in ((.28, .37), (-.28, -.37)):
        rod((x, .25, .87), (outer, .25, .87), .188, ink)
        rod((outer, .25, .87), (outer * 1.16, .25, .87), .109, paper)

    # Each objective is seated in the same rotating nosepiece. The long
    # objective shares a vertical axis with the slide and the illuminator.
    cylinder((0, -.21, 1.29), .242, .095, ink)
    for x, y, end in ((0, -.22, .883), (-.17, -.27, 1.025), (.16, -.38, 1.09)):
        rod((x, y, 1.26), (x, y, end + .059), .071, paper)
        rod((x, y, end + .080), (x, y, end), .065, accent)
    block((0, -.14, 1.52), (.56, .45, .29), paper, .083)
    block((0, -.30, 1.665), (.62, .36, .22), ink, .064)
    for x in (-.173, .173):
        rod((x, -.28, 1.66), (x, -.49, 1.86), .110, ink)
        rod((x, -.47, 1.842), (x, -.55, 1.92), .128, ink)
        # The front piece is a raised rubber rim. The glass sits behind it.
        direction = Vector((0, -.08, .078)).normalized()
        pupil = Vector((x, -.55, 1.92))
        rotation = direction.to_track_quat('Z', 'Y').to_euler()
        ring(pupil, .104, .024, ink, rotation)
        rod(pupil - direction*.032, pupil - direction*.021, .086, accent)


def flame(accent, paper, ink):
    cylinder((0, 0, .11), .64, .17, ink)
    ring((0, 0, .193), .53, .034, accent)
    wax = material("Warm candle wax", "E9C6A8", roughness=.61, coat=.08)
    lathe([(.001,.19),(.43,.19),(.485,.23),(.484,.59),(.443,.635),(.30,.60),(.001,.59)], wax)
    rod((0, 0, .58), (-.055, 0, .75), .042, ink)
    profile = [(.018, .71), (.121, .81), (.214, .98), (.250, 1.11), (.205, 1.30),
               (.158, 1.44), (.098, 1.57), (.05, 1.69), (.025, 1.79), (.002, 1.85)]
    finish = material("Flame enamel", "E99053", roughness=.39)
    tree = finish.node_tree
    texture = tree.nodes.new('ShaderNodeTexCoord')
    height = tree.nodes.new('ShaderNodeSeparateXYZ')
    gradient = tree.nodes.new('ShaderNodeValToRGB')
    gradient.color_ramp.elements[0].color = (.60, .13, .1, 1)
    gradient.color_ramp.elements[1].color = (1.0, .79, .34, 1)
    gradient.color_ramp.elements.new(.44).color = (1.0, .58, .15, 1)
    tree.links.new(texture.outputs['Generated'], height.inputs['Vector'])
    tree.links.new(height.outputs['Z'], gradient.inputs['Fac'])
    shader = tree.nodes.get('Principled BSDF')
    tree.links.new(gradient.outputs['Color'], shader.inputs['Base Color'])
    tree.links.new(gradient.outputs['Color'], shader.inputs['Emission Color'])
    shader.inputs['Emission Strength'].default_value = .24
    shell = lathe(profile, finish)
    for vertex in shell.data.vertices:
        t = (vertex.co.z - .71) / 1.14
        vertex.co.x += -.055 - .11 * math.sin(math.pi * t) + .17 * t**2
        vertex.co.y *= .81


def syringe(accent, paper, ink):
    a, b, c = Vector((-.74, -.39, .24)), Vector((.63, .34, .34)), Vector((.96, .51, .365))
    axis = (b-a).normalized()
    barrel = material('Translucent polypropylene', 'E7F2EF', roughness=.26, transmission=.48, coat=.13)
    steel = material('Brushed stainless needle', 'A9B7BB', metallic=.68, roughness=.34)
    length = (b-a).length
    shell = lathe([(.218,0),(.228,.035),(.224,length-.045),(.189,length),
                   (.179,length-.034),(.201,length-.067),(.201,.035),(.205,0)], barrel)
    shell.rotation_euler = axis.to_track_quat('Z', 'Y').to_euler()
    shell.location = a
    rod(a-axis*.49, a+axis*.22, .080, ink)
    rod(a+axis*.18, a+axis*.27, .195, ink)
    thumb_rest = rod(a-axis*.53, a-axis*.46, .206, accent)
    thumb_rest.scale.y = .65
    flange = rod(a-axis*.055, a+axis*.045, .316, accent)
    flange.scale.y = .70
    rod(b, c, .104, accent, .050)
    rod(c, c+axis*.38, .015, steel)
    for i in range(9):
        p = a + axis * (.24 + i * .12) + Vector((0, 0, .222))
        tick = 1.0 if i % 2 == 0 else .63
        rod(p, p + Vector((-.043, .082, -.014)) * tick, .012, ink)


def trophy(accent, paper, ink):
    block((0, 0, .13), (1.62, 1.32, .23), ink, .085)
    cylinder((0, 0, .30), .54, .16, accent)
    cylinder((0, 0, .51), .15, .29, accent)
    lathe([(.032, .61), (.25, .61), (.31, .68), (.42, .91), (.53, 1.17),
           (.53, 1.21), (.47, 1.21), (.46, 1.13), (.36, .92), (.24, .75), (.032, .73)], accent)
    ring((0, 0, 1.20), .515, .027, paper)
    for signum in (-1, 1):
        tube([(signum*.43,0,1.05),(signum*.76,0,1.10),(signum*.70,0,.87),(signum*.38,0,.73)], .064, accent)


def anatomy(names, kind):
    def build(accent, paper, ink):
        directory = Path(os.environ["STETHO_HRA_MODELS"])
        meshes = []
        for name in names:
            before = set(bpy.context.scene.objects)
            bpy.ops.import_scene.gltf(filepath=str(directory / (name + ".glb")))
            imported = set(bpy.context.scene.objects) - before
            for item in imported:
                if item.type != "MESH":
                    continue
                label = item.name.lower()
                distal_vessels = ("descending_aorta", "brachiocephalic", "common_carotid",
                                   "subclavian", "inferior_vena_cava")
                if (name == "heart" and any(vessel in label for vessel in distal_vessels)) or (
                    name == "brain" and "optic_chiasm" in label
                ):
                    bpy.data.objects.remove(item, do_unlink=True)
                    continue
                meshes.append((item, name))
        if not meshes:
            raise ValueError("HRA reference files contained no matching anatomy.")
        bpy.context.view_layer.update()
        points = [item.matrix_world @ Vector(corner) for item, _ in meshes for corner in item.bound_box]
        low = Vector(tuple(min(point[i] for point in points) for i in range(3)))
        high = Vector(tuple(max(point[i] for point in points) for i in range(3)))
        scale = 2.15 / max(high - low)
        center = (low + high) / 2
        transform = Matrix.Translation((0, 0, .25 - (low.z - center.z) * scale)) @ Matrix.Scale(scale, 4) @ Matrix.Translation(-center)
        base = material("Glazed medical sample pedestal", "637F76", .22, .31)
        if kind == "Lungs":
            cylinder((0, 0, .136), .83, .24, base)
        else:
            cylinder((0, 0, .131), .75, .24, base)
        tint = {
            "heart": "AE6170", "brain": "C68B83", "lung": "BA858C",
            "trachea": "DFD0B2", "main-bronchus": "D2BD9F", "larynx": "DBC8A6",
            "heart-vessel": "853F55", "heart-vein": "7A6583", "hindbrain": "AA716E",
        }
        finishes = {}
        for item, name in meshes:
            pose = item.matrix_world.copy()
            item.parent = None
            item.matrix_world = transform @ pose
            item.data.materials.clear()
            label = item.name.lower()
            finish = name
            if name == "heart":
                if "vein" in label or "cava" in label or "sinus" in label:
                    finish = "heart-vein"
                elif any(vessel in label for vessel in ("artery", "branch", "aorta", "pulmonary_trunk")):
                    finish = "heart-vessel"
            elif name == "brain" and any(region in label for region in ("cerebell", "pons", "medulla")):
                finish = "hindbrain"
            if finish not in finishes:
                finishes[finish] = material(f"{kind} {finish} resin", tint[finish], .04, .50, coat=.13)
            item.data.materials.append(finishes[finish])
            for face in item.data.polygons:
                face.use_smooth = True
    return build


OBJECTS = {
    "home": (desk, "5D9083"), "library": (library, "6B9290"), "sources": (sources, "77948E"),
    "progress": (progress, "609284"), "lens": (lens, "508C83"), "exam": (exam, "8A769D"),
    "focus": (clock, "648B82"), "tutor": (tutor, "827394"), "settings": (settings, "778C88"),
    "account": (account, "709488"), "reminders": (reminders, "8E799B"),
    "narrate": (microphone, "927FAA"), "capsule3d": (capsule, "6C9691"),
    "clipboard3d": (clipboard, "78946C"), "dna3d": (dna, "729D9F"),
    "microscope3d": (microscope, "6D9692"), "streakFlame3d": (flame, "DB8663"),
    "syringe3d": (syringe, "77A096"), "trophy3d": (trophy, "BE9B59"),
    "heart3d": (anatomy(("heart",), "Heart"), "6C9691"),
    "brain3d": (anatomy(("brain",), "Brain"), "6C9691"),
    "anatomy3d": (anatomy(("lung", "trachea", "main-bronchus", "larynx"), "Lungs"), "6C9691"),
}
