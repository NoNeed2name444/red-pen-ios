import json, math, os, sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from pathlib import Path
from mathutils import Vector


def material(
    name, hex_color, metallic=0.0, roughness=0.36, transmission=0.0, coat=0.12
):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    vals = [int(hex_color[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = [v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in vals]
    bsdf.inputs["Base Color"].default_value = (*linear, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Transmission Weight"].default_value = transmission
    return m


def assign(obj, mat):
    obj.data.materials.append(mat)
    return obj


def bevel(obj, width=0.04, segments=4):
    if width > 0:
        b = obj.modifiers.new("Rounded manufactured edges", "BEVEL")
        b.width = width
        b.segments = segments
    obj.modifiers.new("Weighted surface normals", "WEIGHTED_NORMAL")
    return obj


def block(location, dimensions, mat, radius=0.045, roll=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    ob = bpy.context.object
    ob.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.rotation_euler.z = roll
    return assign(bevel(ob, radius), mat)


def cylinder(location, radius, depth, mat, turn=(0, 0, 0), radius2=None):
    if radius2 is None:
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=64, radius=radius, depth=depth, location=location
        )
    else:
        bpy.ops.mesh.primitive_cone_add(
            vertices=64, radius1=radius, radius2=radius2, depth=depth, location=location
        )
    ob = bpy.context.object
    ob.rotation_euler = turn
    for face in ob.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return assign(bevel(ob, min(0.028, depth * 0.16, radius * 0.13)), mat)


def ring(location, radius, tube, mat, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=radius,
        minor_radius=tube,
        major_segments=64,
        minor_segments=16,
        location=location,
        rotation=turn,
    )
    ob = bpy.context.object
    for face in ob.data.polygons:
        face.use_smooth = True
    return assign(ob, mat)


def rod(start, end, radius, mat, radius2=None):
    a, b = Vector(start), Vector(end)
    ob = cylinder((a + b) * 0.5, radius, (b - a).length, mat, radius2=radius2)
    ob.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return ob


def wire(points, r, mat):
    curve = bpy.data.curves.new("Round bar", "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 16
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, xyz in zip(spline.points, points):
        p.co = (*xyz, 1)
    curve.bevel_depth = r
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    obj = bpy.data.objects.new("Formed metal", curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)


def local(pos, x, y, z, theta):
    return (
        pos[0] + x * math.cos(theta) - y * math.sin(theta),
        pos[1] + x * math.sin(theta) + y * math.cos(theta),
        z,
    )


def paper(pos, w, d, z, theta=0, text_offset=0):
    block((*pos, z), (w, d, 0.045), ivory, 0.016, theta)
    block(
        local(pos, -0.05 + text_offset, d * 0.29, z + 0.0235, theta),
        (w * 0.56, 0.054, 0.002),
        accent,
        0.005,
        theta,
    )
    for i in range(4):
        y = d * (0.13 - i * 0.125)
        block(
            local(pos, 0.035 + text_offset, y, z + 0.0235, theta),
            (w * (0.48 if i != 3 else 0.36), 0.025, 0.002),
            rule,
            0.003,
            theta,
        )


def book(pos, w, d, z, theta=0):
    block((*pos, z), (w, d, 0.20), ivory, 0.042, theta)
    for h in [-0.107, 0.108]:
        block((*pos, z + h), (w + 0.08, d + 0.10, 0.064), accent, 0.032, theta)
    block(
        local(pos, -w * 0.50, 0, z, theta),
        (0.085, d + 0.07, 0.225),
        shade,
        0.035,
        theta,
    )


def studio(editorial=False, view_direction=None):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("STETHO_SAMPLES", "80"))
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 3
    scene.cycles.use_animated_seed = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 8
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.render.resolution_percentage = 100
    scene.render.threads_mode = "FIXED"
    scene.render.threads = min(4, os.cpu_count() or 2)
    world = scene.world or bpy.data.worlds.new("Studio")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.42
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except TypeError:
        pass
    lights = [
        ("Key", (-3, -4, 7), 620, 5, (1, 0.94, 0.86)),
        ("Fill", (4, -3, 4.5), 250, 4, (0.87, 0.94, 1)),
        ("Edge", (2.5, 3.5, 6.0), 585, 3.3, (0.79, 0.89, 1)),
        ("Bounce", (-3, 2, 2.8), 120, 3, (1, 0.94, 0.85)),
    ]
    if editorial:
        lights = [
            ("Softbox", (-3.6, -4.4, 6), 745, 4.6, (1, .96, .91)),
            ("Fill", (4.4, -2.5, 5.2), 310, 5.8, (.94, .97, 1)),
            ("Edge strip", (2.7, 4.1, 4.6), 515, 2.4, (.90, .98, 1)),
            ("Bounce", (-3.5, 2.8, 2.8), 142, 4.8, (1, .96, .91)),
        ]
    for name, pos, power, size, color in lights:
        light = bpy.data.lights.new(name, "AREA")
        light.energy = power
        light.size = size
        light.color = color
        ob = bpy.data.objects.new(name, light)
        scene.collection.objects.link(ob)
        ob.location = pos
        ob.rotation_euler = (
            (Vector((0, 0, 0.55)) - ob.location).to_track_quat("-Z", "Y").to_euler()
        )
    default_view = (.38, -.69, .56) if editorial else (.35, -.64, .49)
    vec = Vector(view_direction or default_view).normalized()
    rotation = (-vec).to_track_quat("-Z", "Y")
    inverse = rotation.inverted()
    bpy.context.view_layer.update()
    points = [
        inverse @ (obj.matrix_world @ Vector(corner))
        for obj in scene.objects
        if obj.type in ("MESH", "CURVE")
        for corner in obj.bound_box
    ]
    xlo, xhi = min(p.x for p in points), max(p.x for p in points)
    ylo, yhi = min(p.y for p in points), max(p.y for p in points)
    aim = rotation @ Vector(
        (
            (xlo + xhi) * 0.5,
            (ylo + yhi) * 0.5 - 0.03,
            (max(p.z for p in points) + min(p.z for p in points)) * 0.5,
        )
    )
    cam = bpy.data.cameras.new("Miniature camera")
    cam.type = "ORTHO"
    cam.ortho_scale = max(xhi - xlo, yhi - ylo) * 1.155
    ob = bpy.data.objects.new("Miniature camera", cam)
    scene.collection.objects.link(ob)
    ob.location = aim + vec * 9
    ob.rotation_euler = rotation.to_euler()
    scene.camera = ob
    return scene


def group(name, builder, pivot=(0, 0, 0)):
    before = set(bpy.context.scene.objects)
    builder()
    children = set(bpy.context.scene.objects) - before
    parent = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(parent)
    parent.location = pivot
    for child in children:
        if child.parent is None:
            child.parent = parent
            child.location -= Vector(pivot)
    return parent


def ease(t):
    t = max(0, min(1, t))
    return t * t * t * (10 + t * (-15 + t * 6))


def draw_path(name, coords, width, mat):
    """A flat ink stroke. The tool tip and the end of the ribbon use one path."""
    points = [Vector(p) for p in coords]
    lengths = [(b - a).length for a, b in zip(points, points[1:])]
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)

    def trace(progress):
        distance = sum(lengths) * max(0, min(1, progress))
        path = [points[0]]
        for a, b, length in zip(points, points[1:], lengths):
            if distance <= 0.000001:
                break
            path.append(a.lerp(b, min(1, distance / length)))
            distance -= length
        obj.hide_render = len(path) < 2
        if not obj.hide_render:
            edges = []
            for i, point in enumerate(path):
                prior = path[max(0, i - 1)]
                following = path[min(len(path) - 1, i + 1)]
                tangent = (following - prior).normalized()
                side = Vector((-tangent.y, tangent.x, 0)) * width * 0.5
                edges.extend((point + side, point - side))
            mesh.clear_geometry()
            mesh.from_pydata(
                edges,
                [],
                [(i, i + 1, i + 3, i + 2) for i in range(0, len(edges) - 2, 2)],
            )
            mesh.update()
        return path[-1]

    trace(1)
    return trace


def circle_points(x, y, z, radius, start=0, end=360):
    return [
        (x + radius * math.cos(angle), y + radius * math.sin(angle), z)
        for angle in (math.radians(start + (end - start) * i / 48) for i in range(49))
    ]


def launch():
    block((0, 0, 0.12), (2.75, 1.95, 0.20), shade, 0.085)
    block((0, 0, 0.245), (2.69, 1.89, 0.07), accent, 0.035)
    book((-0.36, -0.08), 1.22, 1.08, 0.420, -0.13)
    # Align the bottom face of the rhythm strip with the top of the book cover.
    pos, angle, paper_z = (-0.37, -0.11), -0.13, 0.582
    block((*pos, paper_z), (1.02, 0.82, 0.044), ivory, 0.016, angle)
    surface = paper_z + 0.023
    for y, w in ((0.24, 0.50), (-0.22, 0.59)):
        block(
            local(pos, -0.065, y, surface, angle), (w, 0.024, 0.004), rule, 0.002, angle
        )
    trace = draw_path(
        "Printed rhythm strip",
        [
            local(pos, x, y, surface + 0.002, angle)
            for x, y in [
                (-0.40, -0.02),
                (-0.22, -0.02),
                (-0.16, 0.036),
                (-0.10, -0.075),
                (-0.025, 0.15),
                (0.055, -0.075),
                (0.11, -0.02),
                (0.37, -0.02),
            ]
        ],
        0.044,
        pigment,
    )
    foot = (0.82, 0.46)
    cylinder((*foot, 0.34), 0.29, 0.12, metal)
    ring((*foot, .395), .238, .020, shade)
    hinge = Vector((*foot, 1.24))
    rod((*foot, 0.38), hinge, 0.047, metal)
    axis = Vector((0.37, 0.15, 0.92)).normalized()
    mount = Vector((0.40, 0.38, 1.44))
    rim = mount - axis * 0.285

    def head():
        rod(hinge, mount, 0.046, metal)
        cylinder(hinge, 0.075, 0.11, shade, (math.pi / 2, 0, 0))
        rod(rim, mount, 0.35, accent, 0.136)
        ring(rim, 0.327, 0.023, metal, axis.to_track_quat("Z", "Y").to_euler())
        rod(rim - axis * 0.009, rim + axis * 0.01, 0.312, ivory)

    arm = group("Lamp arm on fixed swivel", head, hinge)

    def pose(frame):
        arrive = ease((frame - 2) / 19)
        contact = .032 * math.sin(math.pi * ease((frame - 17) / 8))
        arm.rotation_euler.z = -.63 * (1 - arrive) + contact
        trace(ease((frame - 10) / 15))

    return pose


SETUP_FRAMES_PER_STEP = 24


def setup():
    block((0, 0, 0.16), (2.52, 1.88, 0.22), shade, 0.10)
    for i in range(4):
        block((0, 0, 0.291 + i * 0.045), (2.40, 1.78, 0.055), ivory, 0.026)
    surface = 0.455
    block((.86, -.64, .458), (.36, .103, .010), rule, .004)
    tabs = [
        block(
            (1.19, 0.42 - i * 0.43, 0.32 + i * 0.036), (0.30, 0.28, 0.045), accent, 0.02
        )
        for i in range(3)
    ]
    for x in (-0.84, -0.28, 0.28, 0.84):
        ring((x, 0.79, 0.46), 0.13, 0.028, metal, (0, math.pi / 2, 0))
    checks = []
    for i in range(3):
        y = 0.36 - i * 0.37
        draw_path(
            "Printed checkbox", circle_points(-0.77, y, surface, 0.107), 0.020, rule
        )
        for x, dy, width in (
            (-0.07, 0.02, 0.91 - i * 0.07),
            (-0.26, -0.06, 0.53 - i * 0.07),
        ):
            block((x, y + dy, surface), (width, 0.029, 0.003), rule, 0.001)
        checks.append(
            draw_path(
                "Written check",
                [
                    (-0.835, y + 0.003, surface + 0.002),
                    (-0.786, y - 0.044, surface + 0.002),
                    (-0.708, y + 0.058, surface + 0.002),
                ],
                0.040,
                pigment,
            )
        )

    def pencil():
        rod((0, 0, 0), (0, 0, 0.045), 0.004, ink, 0.024)
        rod((0, 0, 0.043), (0, 0, 0.155), 0.024, metal, 0.060)
        rod((0, 0, 0.153), (0, 0, 1.08), 0.060, accent)
        rod((0, 0, 1.035), (0, 0, 1.12), 0.064, metal)
        rod((0, 0, 1.122), (0, 0, 1.15), 0.057, shade)
        ring((0, 0, 1.083), .064, .006, ivory)

    tool = group("Pencil at its nib", pencil)
    parked = Vector((0.88, -0.68, surface + 0.058))
    rest_axis, writing_axis = Vector((0.02, 1, 0)), Vector((0.74, 0.23, 0.64))

    def pose(frame):
        row = min(2, frame // SETUP_FRAMES_PER_STEP)
        u = frame / SETUP_FRAMES_PER_STEP - row
        extension = ease((u - .05) / .29) * (1 - ease((u - .74) / .24))
        progress = ease((u - .38) / .34)
        for i, check in enumerate(checks):
            tip = check(1 if i < row else progress if i == row else 0)
            if i == row:
                point = tip
            tabs[i].location.x = 1.11 + 0.13 * ease(
                (frame / SETUP_FRAMES_PER_STEP - i - 0.25) / 0.50
            )
        tool.location = parked.lerp(point, extension)
        tool.location.z += 0.31 * math.sin(math.pi * extension)
        tool.rotation_euler = (
            rest_axis.lerp(writing_axis, extension).to_track_quat("Z", "Y").to_euler()
        )

    return pose


def scanner():
    block((0, 0.12, 0.16), (2.44, 1.99, 0.30), shade, 0.11)
    block((0, -0.34, 0.32), (2.27, 1.08, 0.055), metal, 0.025)
    # Build a real opening between two cheeks and a raised housing.
    block((0, 0.50, 0.575), (2.34, 1.06, 0.52), ink, 0.075)
    for x in (-1.045, 1.045):
        block((x, 0.22, 0.49), (0.25, 0.91, 0.35), accent, 0.075)
    block((0, 0.415, 0.728), (2.36, 1.29, 0.40), accent, 0.13)
    block((0, 0.42, 0.925), (2.11, 1.04, 0.060), metal, 0.03)
    block((-0.70, 0.21, 0.965), (0.40, 0.12, 0.022), ivory, 0.015)
    for x in (0.65, 0.84):
        cylinder((x, 0.20, 0.963), 0.060, 0.022, shade)
        cylinder((x, 0.20, 0.978), 0.037, 0.020, ivory)
    for x in (-0.92, 0.92):
        block((x, -.38, .357), (.047, .915, .047), accent, .018)
    rod((-0.88, -0.09, 0.458), (0.88, -0.09, 0.458), 0.060, shade)

    feed = Vector((0, 0.64, 0.956))
    tilt = math.radians(62)
    along = Vector((0, math.cos(tilt), math.sin(tilt)))
    normal = Vector((0, -math.sin(tilt), math.cos(tilt)))
    rest = block(feed + along * 0.29 - normal * 0.055, (1.40, 0.62, 0.07), shade, 0.033)
    rest.rotation_euler.x = tilt

    # The input card travels through this slot and stays against the rear guide.
    def input_card():
        page = block(feed + along * 0.29, (1.20, 0.68, 0.030), ivory, 0.012)
        page.rotation_euler.x = tilt
        for h, w in ((0.55, 0.74), (0.455, 0.62)):
            line = block(
                feed + along * h + normal * 0.016, (w, 0.027, 0.004), rule, 0.001
            )
            line.rotation_euler.x = tilt

    incoming = group("Source card", input_card)
    block((0, 0.61, 0.971), (1.50, 0.133, 0.057), ink, 0.02)
    output = group("Output sheet", lambda: paper((0, -0.61), 1.66, 1.15, 0.371))

    def pose(frame):
        t = frame / 48
        travel = ease((t - .04) / .34) * (1 - ease((t - .74) / .24))
        incoming.location = -along * (0.19 * travel)
        output.location.y = 0.99 * (1 - travel)
        # All tintable ink lies on the exposed part of this sheet. Crop at the
        # outward face of the opening before projecting to the artwork plane.
        front = -0.61 - 1.15 / 2 + output.location.y
        rear = min(-0.265, front + 1.15)
        near, far = front + 0.092, rear - 0.057
        alpha = ease((far - near - 0.08) / 0.25)
        if alpha <= 0:
            return []
        reach = min(0.12, (far - near) * 0.25)
        lines = []
        for x, sign in ((-0.71, 1), (0.71, -1)):
            for y, direction in ((near, 1), (far, -1)):
                lines.append(
                    (
                        [(x + sign * 0.14, y), (x, y), (x, y + direction * reach)],
                        1.75,
                        alpha * 0.90,
                    )
                )
        y = far + (near - far) * ease((t - .32) / .32)
        sweep = alpha * (1 - ease((t - .67) / .18))
        # A bright scan edge and a translucent trail both remain registered on the paper.
        lines.append(([(-.655, y), (.655, y)], 2.05, sweep))
        lines.append(([(-.655, min(far, y + .03)), (.655, min(far, y + .03))], 3.1, sweep * .24))
        return [
            ([(x, y, 0.394) for x, y in points], width, opacity)
            for points, width, opacity in lines
        ]

    return pose


def results():
    block((0, 0.03, 0.13), (2.48, 1.92, 0.23), accent, 0.12)
    block((0, 0.04, 0.272), (2.28, 1.72, 0.054), shade, 0.025)
    # Each slip is supported by the previous slip; print is confined to the left column.
    sheets = []
    for i in range(3):
        z = 0.322 + i * 0.047
        sheets.append(
            group(
                "Answer slip",
                lambda i=i, z=z: paper(
                    (-0.07 + i * 0.03, 0.035 + i * 0.025),
                    1.94,
                    1.37,
                    z,
                    0.085 - i * 0.053,
                    -0.23,
                ),
            )
        )
    surface = z + 0.0225
    seat = Vector((0.54, -0.14, surface))

    def seal():
        cylinder((seat.x, seat.y, surface + .028), .344, .056, ink)
        cylinder((seat.x, seat.y, surface + .084), .352, .070, metal)
        cylinder((seat.x, seat.y, surface + .133), .248, .053, accent)
        rod(seat + Vector((0, 0, .149)), seat + Vector((0, 0, .31)), .112, shade, .082)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.201, location=seat + Vector((0, 0, .359)))
        knob = assign(bpy.context.object, shade)
        knob.scale.z = .56
        for face in knob.data.polygons:
            face.use_smooth = True

    stamp = group("Review seal at its contact face", seal, seat)
    impression = [
        draw_path(
            "Registration impression",
            circle_points(seat.x, seat.y, surface + 0.002, 0.306, start, start + 96),
            0.032,
            pigment,
        )
        for start in (10, 130, 250)
    ]

    def pose(frame):
        for i, sheet in enumerate(sheets):
            travel = 1 - ease((frame - i * 2) / 13)
            sheet.location.x = -i * .14 * travel
            sheet.location.y = i * .055 * travel
            sheet.rotation_euler.z = i * .037 * travel
        descent = 1 - ease((frame - 7) / 13)
        release = ease((frame - 23) / 8)
        stamp.location = seat + Vector((.10, .045, .54)) * descent
        stamp.location += Vector((.18 * release, .54 * release, .34 * math.sin(math.pi * release)))
        stamp.rotation_euler.y = -.29 * descent
        for trace in impression:
            trace(ease((frame - 20) / 7))

    return pose



colors = {
    "launch": "518D84",
    "setup": "659189",
    "generation": "737F94",
    "results": "B77D93",
}
counts = {
    "launch": 26,
    "setup": 3 * SETUP_FRAMES_PER_STEP + 1,
    "generation": 48,
    "results": 32,
}
builders = {
    "launch": launch, "setup": setup, "generation": scanner, "results": results,
}
if __name__ == "__main__":
    out = Path(sys.argv[sys.argv.index("--") + 1])
    out.mkdir(parents=True, exist_ok=True)
    scenes = sys.argv[sys.argv.index("--") + 2 :] or list(builders)
    for kind in scenes:
        builder = builders[kind]
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.object.delete(use_global=False)
        accent = material("Enamel", colors[kind], 0.22, 0.31)
        shade = material("Dark lacquer", "33454A", 0.22, 0.26)
        pigment = material(
            "Matte printed ink",
            "63263C" if kind == "results" else "194E43",
            0,
            0.85,
            coat=0,
        )
        ivory = material("Paper", "EEEDE0", 0, 0.54)
        rule = material("Printed guide", "7B9494", 0, 0.53)
        ink = material("Carbon", "22363B", 0.08, 0.37)
        metal = material("Satin aluminum", "B5C4C4", 0.73, 0.25)
        pose = builder()
        # Choose a fixed camera for the whole take, including the fully extended sheet.
        pose(
            24 if kind == "generation" else SETUP_FRAMES_PER_STEP if kind == "setup" else 0
        )
        scene = studio(editorial=True)
        if "STETHO_MOTION_THREADS" in os.environ:
            scene.render.threads = int(os.environ["STETHO_MOTION_THREADS"])
        scene.camera.data.ortho_scale *= 1.04 if kind == "launch" else 1.14
        folder = out / kind
        folder.mkdir(exist_ok=True)
        scan = []
        for f in range(counts[kind]):
            ink_lines = pose(f)
            bpy.context.view_layer.update()
            if kind == "generation":
                frame = []
                for points, width, alpha in ink_lines:
                    projected = [
                        world_to_camera_view(scene, scene.camera, Vector(p)) for p in points
                    ]
                    frame.append(
                        {
                            "points": [(p.x * 256, (1 - p.y) * 256) for p in projected],
                            "width": width,
                            "alpha": alpha,
                        }
                    )
                scan.append(frame)
            scene.render.filepath = str(folder / f"{f:02}.png")
            bpy.ops.render.render(write_still=True)
        if kind == "generation":
            (folder / "scan.json").write_text(json.dumps(scan))
