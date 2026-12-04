"""Feature miniatures built from measurable parts, with the original studio lighting."""

import math
from mathutils import Vector
import bpy

from render import bevel, block, cylinder, local, material, ring, rod, wire


def tube(points, radius, material):
    curve = bpy.data.curves.new("Bent tube", 'CURVE')
    curve.dimensions = '3D'
    curve.resolution_u = 24
    curve.bevel_depth = radius
    curve.bevel_resolution = 5
    curve.use_fill_caps = True
    spline = curve.splines.new('BEZIER')
    spline.bezier_points.add(len(points) - 1)
    for point, xyz in zip(spline.bezier_points, points):
        point.co = xyz
        point.handle_left_type = point.handle_right_type = 'AUTO'
    obj = bpy.data.objects.new("Bent tube", curve)
    bpy.context.collection.objects.link(obj)
    curve.materials.append(material)


def lathe(profile, material, at=(0, 0, 0)):
    """Closed radial cross-section. Surface normals point outward around the rim."""
    segments = 80
    vertices = []
    for radius, height in profile:
        for i in range(segments):
            angle = 2 * math.pi * i / segments
            vertices.append((at[0] + radius * math.cos(angle), at[1] + radius * math.sin(angle), at[2] + height))
    faces = []
    for j in range(len(profile)):
        above = (j + 1) % len(profile)
        for i in range(segments):
            next_i = (i + 1) % segments
            faces.append((j*segments+i, j*segments+next_i, above*segments+next_i, above*segments+i))
    mesh = bpy.data.meshes.new("Turned profile")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh.materials.append(material)
    obj = bpy.data.objects.new("Turned profile", mesh)
    bpy.context.collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = True
    return obj


def sign(points, depth, material):
    length = len(points)
    vertices = [Vector(p) + Vector((0, 0, z)) for z in (0, depth) for p in points]
    faces = [tuple(reversed(range(length))), tuple(range(length, length*2))]
    for i in range(length):
        j = (i+1) % length
        faces.append((i, j, length+j, length+i))
    mesh = bpy.data.meshes.new("Cut profile")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Cut profile", mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(material)
    return bevel(obj, min(depth*0.42, 0.04), 5)


def rounded_card(x, y, z, material, w=1.70, h=1.10, roll=0, thickness=.075):
    return block((x, y, z), (w, h, thickness), material, min(.035, thickness*.43), roll)


def rules(x, y, z, ink, w=0.78, rows=3):
    for i in range(rows):
        block((x, y - i*0.16, z), (w*(1 if i % 2 == 0 else 0.68), 0.043, 0.012), ink, 0.004)


def printed(label, location, size, pigment, rotation=0):
    text = bpy.data.curves.new(label, 'FONT')
    text.body = label
    text.size = size
    text.align_x = 'CENTER'
    text.align_y = 'CENTER'
    text.materials.append(pigment)
    mark = bpy.data.objects.new(label, text)
    bpy.context.collection.objects.link(mark)
    mark.location = location
    mark.rotation_euler.z = rotation


def check(x, y, z, ink, size=0.22):
    wire([(x-size, y, z), (x-size*0.26, y-size*0.58, z), (x+size, y+size*0.72, z)], 0.047, ink)


def badge(accent, paper, ink):
    block((0, 0, .12), (1.9, 1.5, .20), accent, .095)
    for j, y in enumerate([.42, 0, -.42]):
        block((0, y, .265), (1.48, .32, .11), paper if j==1 else ink, .048)
        cylinder((-.47, y, .332), .09, .028, accent if j==1 else paper)
        block((.20,y,.326), (.58,.057,.02), accent if j==1 else paper, .009)
    check(-.47,0,.356,paper,.062)


def deck_box(accent, paper, ink):
    block((0, 0, .08), (1.86, 1.16, .12), accent, .044)
    for x in (-.877, .877):
        block((x, 0, .29), (.106, 1.09, .32), accent, .026)
    block((0, .53, .33), (1.72, .105, .39), accent, .024)
    block((0, -.53, .23), (1.72, .102, .20), accent, .027)
    for index in range(9):
        y = -.303 + index * .087
        card = block((0, y, .55), (1.55, .019, .92), paper, .008)
        card.rotation_euler.x = -.10
    for x, index in ((-.47, 2), (.31, 6)):
        block((x, -.303 + index * .087 + .046, 1.013), (.38, .018, .135), accent, .012)
    for x, z, width in ((-.10, .776, 1.08), (-.24, .661, .82), (-.16, .55, .97)):
        block((x, -.316 + (z - .55) * .10, z), (width, .010, .019), ink, .004)
    block((0, -.585, .224), (.57, .012, .110), paper, .014)


def cuff(accent, paper, ink):
    fabric = material("Woven cuff fabric", "667B65", roughness=.78, coat=0)
    tree = fabric.node_tree
    grain = tree.nodes.new('ShaderNodeTexNoise')
    grain.inputs['Scale'].default_value = 137
    grain.inputs['Detail'].default_value = 2
    relief = tree.nodes.new('ShaderNodeBump')
    relief.inputs['Distance'].default_value = .020
    relief.inputs['Strength'].default_value = .21
    tree.links.new(grain.outputs['Fac'], relief.inputs['Height'])
    tree.links.new(relief.outputs['Normal'], tree.nodes.get('Principled BSDF').inputs['Normal'])
    cuff_center = (-.52, .25, .475)
    roll = lathe([(.37,-.35),(.43,-.33),(.445,-.27),(.445,.26),(.427,.33),
                  (.368,.35),(.356,.29),(.356,-.28)], fabric)
    roll.rotation_euler.x = math.pi / 2
    roll.location = cuff_center
    for y in (-.084, .584):
        ring((-.52,y,.475),.388,.022,ink,(math.pi/2,0,0))
    block((-.49,.47,.875),(.57,.37,.041),accent,.017)
    block((-.49,.40,.899),(.36,.053,.013),paper,.008)
    # Separate hoses lead from the cuff bladder to the gauge and squeeze bulb.
    tube([(-.14,.31,.39),(.09,.20,.24),(.22,-.04,.16),(.57,-.16,.14),(.76,-.12,.185)],.044,ink)
    tube([(-.14,.26,.36),(.07,.05,.26),(.02,-.44,.13),(-.09,-.60,.135),(-.26,-.61,.185)],.043,ink)
    bulb = lathe([(.01,-.35),(.13,-.30),(.196,-.19),(.203,-.035),(.16,.12),(.092,.22),(.055,.29)],ink)
    bulb.rotation_euler.y = math.pi / 2
    bulb.location = (-.60,-.61,.21)
    rod((-.34,-.61,.209),(-.235,-.61,.209),.057,accent)
    cylinder((.76,.30,.165),.426,.29,ink)
    cylinder((.76,.30,.323),.376,.042,paper)
    ring((.76,.30,.344),.383,.016,accent)
    for i in range(12):
        angle = i * math.tau / 12
        x,y = .76 + .30 * math.cos(angle), .30 + .30 * math.sin(angle)
        block((x,y,.351),(.056,.019,.012),ink,.004,angle)
    rod((.76,.30,.371),(.61,.49,.371),.024,ink)
    cylinder((.76,.30,.372),.045,.033,accent)


def case_monitor(accent, paper, ink):
    block((0, .10, .15),(2.18,1.22,.24),accent,.14)
    block((0,.25,.69),(1.86,.70,1.12),accent,.11)
    block((0,-.111,.75),(1.55,.057,.76),ink,.023)
    trace = [(-.65, .68), (-.51, .68), (-.45, .71), (-.40, .75), (-.36, .75),
             (-.30, .68), (-.20, .68), (-.15, .64), (-.10, .99), (-.048, .55),
             (.015, .68), (.14, .68), (.24, .76), (.31, .80), (.38, .76),
             (.49, .68), (.64, .68)]
    wire([(x, -.151, z) for x, z in trace], .018, paper)
    for x in (.58,.72):
        cylinder((x,-.116,.34),.048,.048,paper,(math.pi/2,0,0))
    for index in range(7):
        block((-.66+index*.118,.603,.854),(.045,.012,.156),ink,.005)
    block((.49,.603,.430),(.53,.016,.229),ink,.031)
    for x in (.37,.56):
        cylinder((x,.616,.437),.055,.012,paper,(math.pi/2,0,0))


def verified_stamp(accent, paper, ink):
    rounded_card(-.12,.04,.10,paper,1.96,1.47,thickness=.024)
    rules(-.43,.48,.116,ink,w=.63,rows=4)
    ring((-.41,-.36,.119),.192,.013,accent)
    wire([(-.497,-.364,.12),(-.443,-.414,.12),(-.335,-.31,.12)],.019,accent)
    cylinder((.471,.13,.155),.243,.087,ink)
    cylinder((.471,.13,.222),.248,.058,accent)
    handle = material('Turned stamp handle', '8F7359', roughness=.39, coat=.07)
    lathe([(.051,.237),(.117,.239),(.123,.279),(.082,.340),(.079,.411),
           (.143,.499),(.155,.571),(.122,.624),(.028,.648)],handle,(.471,.13,0))


def first_aid(accent, paper, ink):
    block((0,0,.44),(1.94,1.18,.81),accent,.13)
    block((0,-.59,.44),(1.71,.045,.038),ink,.011)
    block((0,.59,.44),(1.71,.032,.032),ink,.009)
    for side in (-1,1):
        block((side*.969,0,.44),(.024,.94,.028),ink,.007)
        block((side*.51,.599,.44),(.24,.043,.192),ink,.026)
        rod((side*.51-.088,.629,.44),(side*.51+.088,.629,.44),.028,paper)
    block((0,-.61,.55),(.31,.065,.19),ink,.025)
    block((0,-.634,.30),(.23,.025,.09),paper,.006)
    for x in [-.38,.38]:
        block((x,0,.97),(.18,.28,.29),ink,.045)
    block((0,0,1.10),(.93,.28,.18),ink,.072)
    block((-.56,-.615,.62),(.13,.028,.35),paper,.011)
    block((-.56,-.623,.62),(.35,.018,.13),paper,.007)


def clinical_tiles(accent, paper, ink):
    block((0,0,.158),(2.2,1.36,.27),ink,.11)
    for j,x in enumerate([-.51,.51]):
        block((x,0,.55),(.83,.25,.83),accent if j else paper,.072)
        block((x,0,.31),(.82,.58,.12),accent,.036)
        cylinder((x,-.145,.68),.128,.024,paper if j else accent,(math.pi/2,0,0))
        block((x,-.151,.432),(.45,.043,.049),paper if j else ink,.011)


def open_cup(accent, paper, ink):
    ceramic = material('Glazed porcelain saucer', 'E8E3DB', roughness=.23, coat=.25)
    coffee = material('Coffee surface', '43291D', roughness=.14, coat=.06)
    lathe([(.045,.07),(.71,.07),(.77,.10),(.76,.155),(.68,.20),(.49,.197),(.045,.155)],ceramic)
    lathe([(.025,.166),(.35,.166),(.43,.22),(.496,.35),(.564,.70),(.554,.75),
           (.49,.748),(.46,.518),(.422,.344),(.341,.246),(.025,.23)],accent)
    cylinder((0,0,.47),.441,.016,coffee)
    tube([(.50,0,.59),(.75,0,.63),(.85,0,.50),(.76,0,.34),(.45,0,.32)],.075,accent)


def render_loupe(accent, paper, ink):
    rounded_card(-.15,.08,.09,paper,2.0,1.58)
    rules(-.45,.47,.136,ink,w=.70,rows=4)
    ring((.33,-.13,.225),.412,.079,accent)
    cylinder((.33,-.13,.224),.338,.026,paper)
    rod((.59,-.41,.22),(.94,-.79,.22),.103,ink)
    rod((.65,-.48,.219),(.75,-.58,.219),.108,accent)
    check(.33,-.13,.251,accent,.14)


def rule_book(accent, paper, ink):
    rounded_card(0,0,.115,accent,1.47,1.92)
    block((0,0,.229),(1.38,1.80,.18),paper,.04)
    rounded_card(0,0,.351,accent,1.49,1.96)
    block((-.67,0,.224),(.17,1.94,.27),ink,.042)
    block((.46,0,.395),(.083,1.89,.026),ink,.010)
    block((-.16,.32,.401),(.67,.34,.053),paper,.028)
    rules(-.16,.36,.438,ink,.36,2)
    block((-.17,-.999,.285),(.20,.33,.028),paper,.008)


def twins(accent, paper, ink):
    for x,y,col in [(-.54,.10,accent),(.54,-.10,ink)]:
        rounded_card(x,y,.15,col,1.05,1.27)
        cylinder((x,y+.18,.236),.163,.123,paper)
        block((x,y-.29,.202),(.58,.075,.04),paper,.012)
    for x in [-.24,0,.24]:
        block((x,0,.109),(.21,.15,.10),paper,.04)


def syllabus(accent, paper, ink):
    for i in range(3):
        x=(i-1)*.65
        panel=block((x,0,.205),(.72,1.40,.12),accent if i==1 else paper,.032)
        panel.rotation_euler.y=0 if i==1 else (.20 if i==0 else -.20)
    wire([(-.89,-.38,.299),(-.54,-.24,.263),(-.30,.14,.271),
          (.08,-.12,.276),(.43,.42,.274),(.86,.39,.296)],.036,ink)
    for x,y in [(-.85,-.36),(-.31,.14),(.43,.42),(.85,.40)]:
        cylinder((x,y,.312),.078,.076,ink)


def target_stand(accent, paper, ink):
    wood = material('Satin beech easel', '9C7957', roughness=.59, coat=.02)
    for x in (-.60, .60):
        rod((x, -.09, .052), (x * .45, .18, 1.59), .045, wood)
    rod((0, .71, .052), (0, .18, 1.61), .044, wood)
    block((0, .047, .38), (1.04, .24, .081), wood, .018)
    turn = (math.pi / 2, 0, 0)
    cylinder((0, .076, 1.045), .68, .151, wood, turn)
    rings = ((.638, paper), (.517, accent), (.393, paper), (.263, ink), (.132, accent))
    for index, (radius, shade) in enumerate(rings):
        cylinder((0, -.0015 - index * .0022, 1.045), radius, .007, shade, turn)


def hourglass(accent, paper, ink):
    for z in (.10, 1.48):
        cylinder((0, 0, z), .62, .17, ink)
        ring((0, 0, z - .055 if z > 1 else z + .055), .55, .031, accent)
    outer = [(.34, .18), (.43, .24), (.42, .38), (.32, .52), (.16, .66), (.068, .76),
             (.069, .84), (.18, .95), (.34, 1.10), (.42, 1.23), (.43, 1.34), (.34, 1.40)]
    inner = [(r - .016, z) for r, z in reversed(outer)]
    glass = material("Thin blown glass", "D9E6E9", roughness=.18, coat=.23)
    tree = glass.node_tree
    nodes = tree.nodes
    transparent = nodes.new('ShaderNodeBsdfTransparent')
    angle = nodes.new('ShaderNodeFresnel')
    angle.inputs['IOR'].default_value = 1.16
    mix = nodes.new('ShaderNodeMixShader')
    tree.links.new(angle.outputs['Fac'], mix.inputs[0])
    tree.links.new(transparent.outputs['BSDF'], mix.inputs[1])
    tree.links.new(nodes.get('Principled BSDF').outputs['BSDF'], mix.inputs[2])
    tree.links.new(mix.outputs['Shader'], nodes.get('Material Output').inputs['Surface'])
    lathe(outer + inner, glass)
    sand = material("Fine violet sand", "C9B8D8", roughness=.72, coat=0)
    lathe([(.001, .207), (.367, .207), (.367, .261), (.26, .31), (.13, .375), (.001, .455)], sand)
    lathe([(.001, .827), (.051, .864), (.12, .95), (.235, 1.05), (.001, 1.05)], sand)
    rod((0, 0, .425), (0, 0, .86), .018, paper)
    for angle in (.65, 2.75, 4.85):
        x, y = .52 * math.cos(angle), .52 * math.sin(angle)
        rod((x, y, .17), (x, y, 1.40), .036, ink)


def session_box(accent, paper, ink):
    rounded_card(-.18, .04, .10, accent, 1.57, 1.85, thickness=.063)
    block((-.18, .04, .182), (1.46, 1.73, .106), paper, .025)
    for x in (-.65, -.18, .29):
        ring((x, .862, .243), .095, .016, ink, (0, math.pi / 2, 0))
    printed('SESSION', (-.18, .50, .238), .147, ink)
    for y, color in ((.23, accent), (-.08, ink), (-.39, accent)):
        block((.594, y, .206), (.355, .21, .032), color, .015)
        ring((-.64, y, .239), .058, .010, accent)
        block((-.10, y, .238), (.73, .028, .006), ink, .003)
    wire([(-.67, .232, .245), (-.642, .205, .245), (-.601, .259, .245)], .016, accent)


def symptoms(accent, paper, ink):
    block((0,0,.14),(2.14,1.34,.26),ink,.12)
    for x,y,z in [(-.66,-.16,.42),(0,.12,.50),(.66,-.09,.39)]:
        block((x,y,z),(.54,.85,2*(z-.26)),accent,.059)
        wire([(x-.17,y,2*z-.242),(x-.07,y,2*z-.242),(x,y+.18,2*z-.242),
              (x+.07,y-.15,2*z-.242),(x+.17,y-.15,2*z-.242)],.022,paper)


def calculator(accent, paper, ink):
    block((0, 0, .248), (1.40, 1.91, .43), accent, .117)
    block((0, .625, .474), (1.14, .388, .075), ink, .035)
    lcd = material('Calculator LCD polarizer', 'B9C8A6', roughness=.38, coat=.10)
    block((0, .626, .514), (.996, .278, .012), lcd, .006)
    segments = (
        (0, .092, .094, .021), (.060, .052, .020, .070), (.060, -.052, .020, .070),
        (0, -.092, .094, .021), (-.060, -.052, .020, .070), (-.060, .052, .020, .070), (0, 0, .094, .021),
    )
    display = ((-.360, (1, 2)), (-.173, (0, 1, 6, 4, 3)), (.014, (0, 1, 6, 2, 3)), (.321, (5, 6, 1, 2)))
    for x, active in display:
        for segment in active:
            dx, dy, width, height = segments[segment]
            block((x + dx, .627 + dy, .521), (width, height, .003), ink, .001)
    cylinder((.180, .536, .522), .014, .004, ink)
    keypad = (('7', '8', '9', '÷'), ('4', '5', '6', '×'), ('1', '2', '3', '−'), ('0', '.', '=', '+'))
    for row, keys in enumerate(keypad):
        for column, key in enumerate(keys):
            x = (column - 1.5) * .268
            y = .238 - .274 * row
            cap = ink if column == 3 else paper
            block((x, y, .52), (.210, .198, .10), cap, .031)
            printed(key, (x, y, .572), .128, paper if column == 3 else ink)


def dial(accent, paper, ink):
    block((0,.08,.137),(1.61,1.04,.23),ink,.094)
    block((0,.12,.40),(.46,.42,.49),accent,.059)
    cylinder((0,0,.95),.64,.32,accent,(math.pi/2,0,0))
    cylinder((0,-.172,.95),.537,.055,paper,(math.pi/2,0,0))
    for k in range(9):
        angle = math.radians(206-k*29)
        x,z=.445*math.cos(angle),.95+.445*math.sin(angle)
        rod((x,-.207,z),(.38*math.cos(angle),-.207,.95+.38*math.sin(angle)),.026,ink)
    rod((0,-.211,.95),(.25,-.211,1.19),.039,accent)
    cylinder((0,-.218,.95),.084,.037,ink,(math.pi/2,0,0))


def vials(accent, paper, ink):
    block((0,0,.16),(2.16,1.14,.28),ink,.086)
    for x in (-.86,.86):
        block((x,0,.50),(.15,.62,.48),accent,.039)
    block((0,0,.64),(1.99,.55,.16),accent,.05)
    for i,x in enumerate([-.65,-.21,.22,.65]):
        top = 1.08 + .098 * i
        lathe([(.002, .246), (.073, .269), (.126, .315), (.142, .382),
               (.142, top), (.125, top), (.125, .395), (.076, .308), (.002, .289)], paper, (x, 0, 0))
        cap = accent if i % 2 == 0 else ink
        cylinder((x, 0, top), .166, .142, cap)
        ring((x, 0, top - .046), .163, .011, cap)
        ring((x, 0, .722), .155, .023, ink)


def balance(accent, paper, ink):
    cylinder((0,0,.127),.60,.22,ink)
    rod((0,0,.20),(0,0,1.24),.09,accent)
    rod((-.82,0,1.1),(.82,0,1.1),.064,accent)
    cylinder((0,0,1.13),.109,.21,ink)
    for x in [-.76,.76]:
        cylinder((x,0,.39),.40,.112,paper)
        for angle in (0,math.tau/3,2*math.tau/3):
            rod((x,0,1.10),(x+.315*math.cos(angle),.315*math.sin(angle),.434),.021,ink)


def disease_book(accent, paper, ink):
    block((0,0,.18),(1.49,1.93,.30),paper,.04)
    for z in [.052,.347]:
        rounded_card(0,0,z,accent,1.54,1.99)
    block((-.72,0,.196),(.16,1.99,.33),ink,.062)
    block((0,.21,.406),(.81,.38,.055),paper,.026)
    wire([(-.30,.21,.443),(-.17,.21,.443),(-.06,.32,.443),(.03,.10,.443),
          (.13,.21,.443),(.29,.21,.443)],.033,ink)


def recorder(accent, paper, ink):
    # A pocket dictation recorder has built-in microphones rather than external capsules.
    shell = material('Molded recorder back', '34343C', roughness=.52, coat=.05)
    metal = material('Anodized recorder face', '8D829E', metallic=.38, roughness=.40, coat=.04)
    lcd = material('Recorder LCD polarizer', 'BDC9A9', roughness=.37, coat=.06)
    marker = material('Record key', '9F343F', roughness=.42, coat=.04)
    block((0, 0, .106), (.90, 2.10, .185), shell, .052)
    block((0, 0, .205), (.883, 2.082, .103), metal, .039)

    def perforated_panel(y, width, height, ports, radius):
        block((0, y, .257), (width, height, .019), shell, .008)
        grille = block((0, y, .275), (width, height, .026), ink, .010)
        cutters = bpy.data.collections.new('Grille apertures')
        bpy.context.scene.collection.children.link(cutters)
        for port_x, port_y in ports:
            bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=radius, depth=.034,
                                                location=(port_x, port_y, .277))
            cutter = bpy.context.object
            for collection in list(cutter.users_collection):
                collection.objects.unlink(cutter)
            cutters.objects.link(cutter)
        cut = grille.modifiers.new('Open grille perforations', 'BOOLEAN')
        cut.operation = 'DIFFERENCE'
        cut.operand_type = 'COLLECTION'
        cut.collection = cutters
        bpy.context.view_layer.objects.active = grille
        bpy.ops.object.modifier_apply(modifier=cut.name)
        for cutter in list(cutters.objects):
            bpy.data.objects.remove(cutter, do_unlink=True)
        bpy.data.collections.remove(cutters)

    # Recess the left and right microphones behind one protective grille.
    microphones = [(center + step, .878 + row)
                   for center in (-.228, .228)
                   for row in (-.039, .039) for step in (-.073, 0, .073)]
    perforated_panel(.873, .78, .226, microphones, .024)
    for x, channel in ((-.229, 'L'), (.229, 'R')):
        printed(channel, (x, .764, .265), .046, paper)

    block((0, .468, .258), (.744, .476, .024), shell, .033)
    block((0, .468, .273), (.662, .38, .011), lcd, .019)
    printed('00:12', (0, .503, .281), .148, ink)
    for y, width in ((.388, .36), (.344, .255)):
        block((-.223 + width / 2, y, .281), (width, .019, .002), ink, .002)

    block((0, -.180, .255), (.727, .630, .028), shell, .068)
    cylinder((-.093, -.179, .280), .199, .044, metal)
    cylinder((-.093, -.179, .305), .090, .025, shell)
    sign([(-.115, -.218, .321), (-.058, -.179, .321), (-.115, -.14, .321)], .003, paper)
    for dy in (-.143, .143):
        block((-.093, -.179 + dy, .307), (.052, .010, .003), paper, .002)
    cylinder((.213, -.069, .282), .070, .041, marker)
    block((.213, -.286, .281), (.128, .092, .037), metal, .018)
    block((.213, -.286, .303), (.036, .036, .003), paper, .003)

    # Recessed lower playback speaker and edge controls.
    speaker = [(x, y) for y in (-.732, -.682, -.632)
               for x in (-.15, -.10, -.05, 0, .05, .10, .15)]
    perforated_panel(-.682, .445, .195, speaker, .016)
    block((0, -1.049, .126), (.134, .014, .052), ink, .011)
    block((.448, .216, .144), (.024, .207, .058), shell, .009)


def headphones(accent, paper, ink):
    headband = [(.755*math.cos(angle), 0, .66+.755*math.sin(angle))
                for angle in (math.pi*i/14 for i in range(15))]
    tube(headband,.095,accent)
    tube([(x, y, z-.055) for x,y,z in headband[3:-3]],.086,ink)
    cushion = material("Matte leather ear cushions", "39484B", roughness=.72, coat=0)
    for side in (-1,1):
        x = side * .69
        tube([(side*.755,0,.67),(side*.812,0,.57),(side*.83,0,.45)], .071, ink)
        for outline, finish in (([(.001,.16),(.21,.16),(.25,.12),(.27,.037),(.263,-.066),
                                  (.206,-.066),(.181,.106),(.001,.106)], accent),
                                ([(.246,-.043),(.27,-.088),(.263,-.158),(.216,-.199),(.158,-.187),
                                  (.143,-.143),(.172,-.066)], cushion)):
            cup = lathe(outline[::-1], finish)
            cup.rotation_euler.y = side * math.pi / 2
            cup.scale.x = 1.26
            cup.location = (x,0,.36)
        pad = rod((x-side*.089,0,.36),(x-side*.137,0,.36),.148,ink)
        pad.scale.y = 1.17


def voice_note(accent, paper, ink):
    block((-.42, .08, .264), (.91, .73, .466), accent, .115)
    block((-.42, -.293, .27), (.748, .034, .326), ink, .054)
    for row in range(3):
        for column in range(7):
            cylinder((-.66 + column * .080, -.313, .175 + row * .093), .017, .010, paper, (math.pi / 2, 0, 0))
    cylinder((-.42, .09, .511), .093, .042, paper)
    block((.55, .12, .073), (.925, .34, .102), accent, .028)
    prompt = block((.55, .182, .463), (.96, .05, .72), paper, .022)
    prompt.rotation_euler.x = .16
    bubble = block((.55, .148, .541), (.72, .023, .352), accent, .010)
    bubble.rotation_euler.x = .16
    tail = sign([(-.206, -.127, 0), (-.065, -.139, 0), (-.179, -.243, 0)], .012, accent)
    tail.location = (.55, .137, .541)
    tail.rotation_euler.x = math.pi / 2 + .16
    for x in (.38, .55, .72):
        cylinder((x, .125, .536), .039, .015, paper, (math.pi / 2 - .16, 0, 0))


def portrait(accent, paper, ink):
    block((0,0,.13),(1.77,1.26,.22),ink,.085)
    block((-.24,.045,.46),(.91,.56,.47),accent,.20)
    tone = material('Matte skin tone', 'C79978', roughness=.58, coat=.02)
    cylinder((-.25,.013,.762),.118,.27,tone)
    ring((-.25,0,.699),.142,.025,paper)
    head = lathe([(.002,.842),(.093,.850),(.154,.887),(.196,.963),(.211,1.119),
                  (.188,1.237),(.141,1.295),(.068,1.318),(.002,1.324)],tone)
    head.scale.y = .93
    head.location.x = -.25
    for location, scale in (((-.19,-.181,1.067),(.049,.064,.078)),
                            ((-.449,.020,1.027),(.045,.050,.064)),
                            ((-.051,.020,1.027),(.045,.050,.064))):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12,radius=1,location=location)
        detail = bpy.context.object
        detail.scale = scale
        detail.data.materials.append(tone)
        for face in detail.data.polygons:
            face.use_smooth = True
    cylinder((.51,-.24,.288),.27,.10,accent)
    rod((.51,-.24,.28),(.50,-.24,.83),.041,ink)
    rod((.50,-.24,.80),(.38,-.24,1.05),.095,ink)
    for size in (.87,.97):
        rod((.38+(1-size)*.48,-.337,size),(.49+(1-size)*.48,-.337,size),.018,paper)


def support(accent, paper, ink):
    headphones(accent,paper,ink)
    tube([(.76,-.19,.31),(.69,-.51,.27),(.36,-.62,.21),(.04,-.64,.21)],.058,ink)
    rod((-.10,-.64,.21),(.15,-.64,.21),.10,paper)


def privacy_lock(accent, paper, ink):
    nickel = material('Brushed nickel shackle', 'A8B4B5', metallic=.69, roughness=.32, coat=0)
    tube([(-.40,0,.70),(-.40,0,1.04),(0,0,1.29),(.40,0,1.04),(.40,0,.70)],.092,nickel)
    block((0,0,.45),(1.27,.63,.82),accent,.13)
    cylinder((0,-.314,.450),.178,.027,nickel,(math.pi/2,0,0))
    cylinder((0,-.331,.473),.046,.008,ink,(math.pi/2,0,0))
    block((0,-.332,.435),(.034,.010,.09),ink,.008)


def pair(accent, paper, ink):
    glass = material('Device display glass', 'B4D2CC', roughness=.29, coat=.20)
    devices = (((-.765, .17), .70, 1.41, -.18), ((.56, -.27), 1.38, 1.02, .14))
    for center, width, height, angle in devices:
        block((*center, .102), (width, height, .132), accent, .054, angle)
        block((*center, .170), (width - .024, height - .022, .022), ink, .038, angle)
        block((*center, .183), (width - .101, height - .103, .009), glass, .034, angle)
        block(local(center, 0, height / 2 - .096, .19, angle), (.162, .025, .010), ink, .009, angle)
        block(local(center, 0, -height / 2 + .105, .19, angle), (.188, .015, .010), ink, .006, angle)
        for x in (-.068, .068):
            ring(local(center, x, .05, .197, angle), .106, .013, ink)
        printed('PAIR', local(center, 0, -.217, .189, angle), .107, ink, angle)
        block(local(center, 0, -height / 2 - .001, .106, angle), (.142, .021, .040), ink, .011, angle)
        for side in (-1, 1):
            block(local(center, side * width / 2, .18, .108, angle), (.017, .11, .025), ink, .007, angle)


def folder(accent, paper, ink):
    sign([(-.96, -.74, .052), (.96, -.74, .052), (.96, .66, .052), (.16, .66, .052),
          (.064, .83, .052), (-.75, .83, .052), (-.85, .66, .052), (-.96, .66, .052)], .026, accent)
    for i in range(6):
        rounded_card(-.053 + i * .016, .015 + i * .024, .081 + i * .013, paper, 1.66, 1.18, .012 * i, thickness=.014)
    for y, length in ((.583, .72), (.506, .57)):
        block((-.305, y, .156), (length, .024, .004), ink, .003)
    cover = sign([(-.96, 0, 0), (.96, 0, 0), (.96, .929, 0), (.032, 1.015, 0), (-.96, 1.015, 0)], .031, accent)
    cover.location = (0, -.74, .088)
    cover.rotation_euler.x = .261
    rod((-.94, -.740, .077), (.94, -.740, .077), .018, accent)


def backup(accent,paper,ink):
    block((0,0,.23),(1.94,1.54,.42),accent,.13)
    block((0,-.770,.27),(.56,.025,.141),paper,.045)
    block((0,-.785,.27),(.432,.016,.085),ink,.035)
    block((0,-.793,.274),(.279,.009,.016),paper,.006)
    cylinder((-.61,-.46,.439),.038,.01,paper)
    for index in range(9):
        block((-.56+index*.14,.19,.443),(.036,.59,.012),ink,.005)


def transfer(accent,paper,ink):
    for x,y,col in [(-.58,.15,ink),(.58,-.15,accent)]:
        rounded_card(x,y,.145,col,1.06,1.23)
        rounded_card(x,y,.216,paper,.80,.99)
    sign([(-.54,-.10,.28),(.17,-.10,.28),(.17,-.27,.28),(.55,.03,.28),
          (.17,.34,.28),(.17,.16,.28),(-.54,.16,.28)],.116,accent)


def occlusion(accent,paper,ink):
    rounded_card(0,0,.16,paper,1.97,1.55)
    rounded_card(0,.12,.221,accent,1.62,1.07)
    for x,y,w in [(-.36,.34,.56),(.37,-.07,.56),(-.31,-.22,.45)]:
        block((x,y,.307),(w,.21,.096),ink,.034)
    cylinder((.43,.45,.269),.123,.024,paper)
    wire([(-.70,-.35,.27),(-.30,.19,.27),(.03,-.16,.27),(.23,.13,.27),(.69,-.30,.27)],.025,paper)


def cloze(accent, paper, ink):
    rounded_card(.092, -.073, .056, accent, 1.97, 1.23, -.087, thickness=.023)
    rounded_card(0, .051, .080, paper, 1.96, 1.22, .041, thickness=.022)
    printed('The heart has', (0, .316, .093), .163, ink)
    printed('chambers.', (0, -.259, .093), .166, ink)
    wire([(-.354, .110, .097), (-.411, .110, .097), (-.411, -.093, .097), (-.354, -.093, .097)], .017, accent)
    wire([(.354, .110, .097), (.411, .110, .097), (.411, -.093, .097), (.354, -.093, .097)], .017, accent)
    block((0, -.054, .094), (.552, .033, .006), ink, .003)


def question_card(accent,paper,ink):
    rounded_card(-.42,.18,.138,accent,1.23,1.12,-.10)
    rounded_card(.39,-.16,.218,paper,1.18,1.11,.10)
    cylinder((-.49,.25,.205),.195,.067,paper)
    cylinder((.45,-.12,.281),.244,.056,accent)
    check(.45,-.12,.320,paper,.151)


def scan_preview(accent,paper,ink):
    rounded_card(0,0,.144,paper,1.95,1.53)
    rules(0,.35,.197,ink,.76,4)
    for x in [-.70,.70]:
        for y in [-.52,.52]:
            dx,dy=math.copysign(.21,x),math.copysign(.17,y)
            wire([(x-dx,y,.242),(x,y,.242),(x,y-dy,.242)],.035,accent)


def report(accent,paper,ink):
    rounded_card(0,0,.124,paper,1.77,1.48)
    rules(-.22,.39,.183,ink,.77,3)
    cylinder((.53,-.23,.28),.37,.23,accent)
    block((.53,-.20,.407),(.10,.28,.028),paper,.012)
    cylinder((.53,-.41,.409),.059,.023,paper)


OBJECTS = {
    # Replacements for old miniatures that shared silhouettes or had awkward joins.
    "mcq": (badge, "A86883"),
    "anki": (deck_box, "507C9B"),
    "cases": (case_monitor, "B17A54"),
    "osce": (cuff, "708660"),
    "accuracy": (verified_stamp, "4E8678"),
    "ward": (first_aid, "A86E55"),
    "reasoning": (clinical_tiles, "957044"),
    "examBreak": (open_cup, "8A70A5"),
    "draftReview": (render_loupe, "63849F"),
    # Dedicated pieces for features that previously reused their parent mode's art.
    "ruleBook": (rule_book, "578D82"),
    "questionTwins": (twins, "AD7290"),
    "syllabus": (syllabus, "648F86"),
    "examTarget": (target_stand, "8B79AE"),
    "pacing": (hourglass, "8A78A9"),
    "customSession": (session_box, "9179A6"),
    "symptomBlocks": (symptoms, "AE815A"),
    "calculator": (calculator, "688CA3"),
    "clinicalScore": (dial, "A88150"),
    "labValues": (vials, "658977"),
    "duel": (balance, "B0925E"),
    "diseaseScript": (disease_book, "A67F59"),
    "audioRecord": (recorder, "8675A1"),
    "commute": (headphones, "7E75A6"),
    "explainBack": (voice_note, "8E77A7"),
    "spokenPatient": (portrait, "788F6C"),
    "support": (support, "628C87"),
    "privacy": (privacy_lock, "548478"),
    "devicePair": (pair, "59847F"),
    "folder": (folder, "669487"),
    "backup": (backup, "658D84"),
    "convertSet": (transfer, "6D8D9F"),
    "imageOcclusion": (occlusion, "7B9FB9"),
    "cloze": (cloze, "648DAA"),
    "cardQA": (question_card, "698DA3"),
    "scanPreview": (scan_preview, "639D90"),
    "report": (report, "9A7154"),
}
