import SceneKit
import SwiftUI
import UIKit
import simd

enum MiniatureSequence: String {
    case launch, setup, generation, results

    static let setupFramesPerStep = 24

    var loops: Bool { self == .generation }

    var frames: Int {
        switch self {
        case .launch: 26
        case .setup: 3 * Self.setupFramesPerStep + 1
        case .generation: 48
        case .results: 32
        }
    }

    var fps: Double { self == .setup ? 24 : self == .generation ? 24 : 30 }
}

enum CardiacRhythmKind: String, CaseIterable, Identifiable {
    case sinus, afib, stemi, vtach

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sinus: "Sinus"
        case .afib: "AFib"
        case .stemi: "STEMI"
        case .vtach: "VTach"
        }
    }

    var clinicalNote: String {
        switch self {
        case .sinus: "Regular P before every narrow QRS · normal ST"
        case .afib: "Absent P waves · irregularly irregular R–R intervals"
        case .stemi: "Coved ST-segment elevation merging into hyperacute T"
        case .vtach: "Wide-complex monomorphic ventricular tachycardia"
        }
    }

    func amplitude(at u: Double) -> Double {
        let phase = u - floor(u)
        func gauss(_ center: Double, _ width: Double, _ height: Double) -> Double {
            let d = (phase - center) / width
            return height * exp(-0.5 * d * d)
        }
        switch self {
        case .sinus:
            return gauss(0.18, 0.032, 0.22)
                - gauss(0.30, 0.012, 0.20)
                + gauss(0.335, 0.014, 1.0)
                - gauss(0.37, 0.014, 0.30)
                + gauss(0.58, 0.055, 0.34)
        case .afib:
            let fibrillatory = 0.08 * sin(phase * .pi * 22) + 0.05 * cos(phase * .pi * 34)
            return fibrillatory
                - gauss(0.27, 0.011, 0.16)
                + gauss(0.30, 0.013, 0.92)
                - gauss(0.33, 0.013, 0.24)
                + gauss(0.53, 0.05, 0.26)
        case .stemi:
            let stPlateau = phase > 0.35 && phase < 0.64
                ? 0.46 * sin(((phase - 0.35) / 0.29) * .pi) : 0
            return gauss(0.17, 0.03, 0.20)
                - gauss(0.29, 0.012, 0.22)
                + gauss(0.325, 0.015, 0.98)
                + stPlateau
                + gauss(0.56, 0.06, 0.42)
        case .vtach:
            return 0.78 * sin(phase * .pi * 4) + 0.26 * sin(phase * .pi * 8 - 0.5)
        }
    }
}

/// Live SceneKit stethoscope with a cached mesh, studio lighting, and native-rate interaction.
struct StudyStethoscope3DView: View {
    var interactive = false
    var cinematicProgress: CGFloat? = nil
    @Environment(\.studyTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragTilt: CGSize = .zero
    @State private var startReference = Date.now

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    private func pose(at elapsed: Double) -> (pitch: Double, yaw: Double, roll: Double, beat: Double) {
        if let cinematicProgress {
            let p = Double(max(0, min(1, cinematicProgress)))
            let ease = p * p * p * (10 + p * (-15 + p * 6))
            let pitch = -0.38 + (-0.08 - (-0.38)) * ease
            let yaw = 0.64 + (0.12 - 0.64) * ease
            let roll = -0.16 + (-0.02 - (-0.16)) * ease
            return (pitch, yaw, roll, 0.0)
        }
        // Organic dual-harmonic instrument sway + physiological ~68 BPM Lub-Dub (S1-S2) micro-impulse
        let cycle = (elapsed * 1.13).truncatingRemainder(dividingBy: 1.0)
        let s1 = exp(-pow((cycle - 0.14) / 0.042, 2.0))
        let s2 = 0.62 * exp(-pow((cycle - 0.36) / 0.048, 2.0))
        let beat = reduceMotion ? 0.0 : (s1 + s2)

        let breathePitch = reduceMotion ? 0.0 : (0.024 * sin(elapsed * 1.15) + 0.011 * sin(elapsed * 2.13 + 0.8) + 0.012 * beat)
        let breatheYaw = reduceMotion ? 0.0 : (0.044 * cos(elapsed * 0.88) + 0.016 * sin(elapsed * 1.54))
        let breatheRoll = reduceMotion ? 0.0 : (0.018 * sin(elapsed * 0.72 + 1.1))
        let pitch = -0.08 + breathePitch + Double(dragTilt.height)
        let yaw = 0.12 + breatheYaw + Double(dragTilt.width)
        let roll = -0.02 + breatheRoll - Double(dragTilt.width) * 0.14
        return (pitch, yaw, roll, beat)
    }

    var body: some View {
        let dark = scheme == .dark
        let paused = reduceMotion || phase != .active || Self.uiTestQuiescent || cinematicProgress != nil
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                // Soft theme-coherent ambient halo so the 3D stethoscope integrates naturally on every Light & Dark background
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                theme.wash.opacity(dark ? 0.52 : 0.68),
                                theme.wash.opacity(dark ? 0.16 : 0.22),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: side * 0.08,
                            endRadius: side * 0.50
                        )
                    )
                    .frame(width: side, height: side)
                    .overlay {
                        Circle()
                            .strokeBorder(theme.rim.opacity(dark ? 0.22 : 0.28), lineWidth: max(0.8, side * 0.007))
                            .frame(width: side * 0.88, height: side * 0.88)
                    }

                TimelineView(.animation(minimumInterval: 1.0 / 120.0, paused: paused)) { timeline in
                    let elapsed = paused ? 0.42 : timeline.date.timeIntervalSince(startReference)
                    let current = pose(at: elapsed)
                    let beatScale = paused ? 1.0 : (1.0 + 0.016 * current.beat)
                    StethoscopeSceneKitView(
                        pitch: current.pitch,
                        yaw: current.yaw,
                        roll: current.roll,
                        darkMode: dark
                    )
                    .shadow(
                        color: dark ? Color.black.opacity(0.42) : Color(red: 0.34, green: 0.44, blue: 0.42).opacity(0.28),
                        radius: side * 0.032, x: side * 0.016, y: side * 0.026
                    )
                    .scaleEffect(beatScale)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    dragTilt = CGSize(
                        width: max(-0.65, min(0.65, value.translation.width / 110)),
                        height: max(-0.55, min(0.55, value.translation.height / 110))
                    )
                }
                .onEnded { _ in
                    withAnimation(reduceMotion ? nil : .spring(response: 0.39, dampingFraction: 0.79)) {
                        dragTilt = .zero
                    }
                },
            including: interactive ? .all : .none
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(interactive ? "Rotatable 3D stethoscope" : "Stethoscore 3D emblem")
    }
}

private enum StethoscopeMeshData {
    enum Mat: Int, CaseIterable {
        case tube = 1, chrome, brushed, rim, eartip, diaphragm, bore
    }

    struct Vec3 {
        var x: Double
        var y: Double
        var z: Double
        init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
        static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
        static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
        static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
        func dot(_ b: Vec3) -> Double { x * b.x + y * b.y + z * b.z }
        func cross(_ b: Vec3) -> Vec3 { Vec3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
        var normalized: Vec3 {
            let l = max(1e-9, (x * x + y * y + z * z).squareRoot())
            return Vec3(x / l, y / l, z / l)
        }

    }

    struct Vertex {
        let pos: Vec3
        let nrm: Vec3
        let mat: Mat
    }

    struct Mesh {
        let vertices: [Vertex]
        let triangles: [UInt32]
    }

    static let shared: Mesh = buildMesh()

    private static func catmullRom(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ p3: Vec3, _ t: Double) -> Vec3 {
        let t2 = t * t, t3 = t2 * t
        func c(_ a: Double, _ b: Double, _ d: Double, _ e: Double) -> Double {
            0.5 * ((2 * b) + (-a + d) * t + (2 * a - 5 * b + 4 * d - e) * t2 + (-a + 3 * b - 3 * d + e) * t3)
        }
        return Vec3(c(p0.x, p1.x, p2.x, p3.x), c(p0.y, p1.y, p2.y, p3.y), c(p0.z, p1.z, p2.z, p3.z))
    }

    private static func sampleSpline(_ ctrl: [Vec3], perSeg: Int) -> [Vec3] {
        var pts: [Vec3] = []
        let ext = [ctrl[0]] + ctrl + [ctrl[ctrl.count - 1]]
        for i in 0..<(ctrl.count - 1) {
            for s in 0..<perSeg {
                pts.append(catmullRom(ext[i], ext[i + 1], ext[i + 2], ext[i + 3], Double(s) / Double(perSeg)))
            }
        }
        pts.append(ctrl[ctrl.count - 1])
        return pts
    }

    private static func buildMesh() -> Mesh {
        var verts: [Vertex] = []
        var indices: [UInt32] = []

        func addTube(_ points: [Vec3], radii: [Double], mat: Mat, radialSegs: Int, capEnd: Bool = false) {
            let m = points.count
            var tangents: [Vec3] = []
            for i in 0..<m {
                tangents.append((points[min(m - 1, i + 1)] - points[max(0, i - 1)]).normalized)
            }
            let up = abs(tangents[0].z) < 0.9 ? Vec3(0, 0, 1) : Vec3(1, 0, 0)
            var nVec = up.cross(tangents[0]).normalized
            var ringStarts: [UInt32] = []

            for i in 0..<m {
                let t = tangents[i]
                let proj = nVec - t * nVec.dot(t)
                nVec = proj.dot(proj) < 1e-8 ? Vec3(0, 1, 0).cross(t).normalized : proj.normalized
                let bVec = t.cross(nVec).normalized
                ringStarts.append(UInt32(verts.count))
                let r = radii[i]
                for j in 0..<radialSegs {
                    let ang = 2.0 * .pi * Double(j) / Double(radialSegs)
                    let nrm = (nVec * cos(ang) + bVec * sin(ang)).normalized
                    let pos = points[i] + nrm * r
                    verts.append(Vertex(pos: pos, nrm: nrm, mat: mat))
                }
            }

            for i in 0..<(m - 1) {
                let r0 = ringStarts[i], r1 = ringStarts[i + 1]
                for j in 0..<radialSegs {
                    let jn = UInt32((j + 1) % radialSegs)
                    let ju = UInt32(j)
                    let v00 = r0 + ju, v01 = r0 + jn
                    let v10 = r1 + ju, v11 = r1 + jn
                    indices.append(contentsOf: [v00, v01, v11, v00, v11, v10])
                }
            }

            if capEnd {
                let cIdx = UInt32(verts.count)
                let nc = tangents[m - 1]
                verts.append(Vertex(pos: points[m - 1], nrm: nc, mat: mat))
                let rl = ringStarts[m - 1]
                for j in 0..<radialSegs {
                    let jn = UInt32((j + 1) % radialSegs)
                    let p1 = UInt32(verts.count)
                    verts.append(Vertex(pos: verts[Int(rl + UInt32(j))].pos, nrm: nc, mat: mat))
                    let p2 = UInt32(verts.count)
                    verts.append(Vertex(pos: verts[Int(rl + jn)].pos, nrm: nc, mat: mat))
                    indices.append(contentsOf: [cIdx, p1, p2])
                }
            }
        }

        func addLathe(center: Vec3, uAxis: Vec3, vAxis: Vec3, wAxis: Vec3,
                      profile: [(Double, Double, Mat)], radialSegs: Int) {
            let k = profile.count
            var pNorms: [(Double, Double)] = []
            for i in 0..<k {
                let (r0, h0, _) = profile[max(0, i - 1)]
                let (r1, h1, _) = profile[min(k - 1, i + 1)]
                let dr = r1 - r0, dh = h1 - h0
                let ln = max(1e-9, hypot(dh, dr))
                pNorms.append((dh / ln, -dr / ln))
            }
            var ringStarts: [UInt32] = []
            for i in 0..<k {
                let (r, h, mat) = profile[i]
                let (nr, nh) = pNorms[i]
                ringStarts.append(UInt32(verts.count))
                for j in 0..<radialSegs {
                    let ang = 2.0 * .pi * Double(j) / Double(radialSegs)
                    let rdir = uAxis * cos(ang) + vAxis * sin(ang)
                    let pos = center + rdir * r + wAxis * h
                    let nrm = (rdir * nr + wAxis * nh).normalized
                    verts.append(Vertex(pos: pos, nrm: nrm, mat: mat))
                }
            }
            for i in 0..<(k - 1) {
                let r0 = ringStarts[i], r1 = ringStarts[i + 1]
                for j in 0..<radialSegs {
                    let ju = UInt32(j), jn = UInt32((j + 1) % radialSegs)
                    indices.append(contentsOf: [r0 + ju, r0 + jn, r1 + jn, r0 + ju, r1 + jn, r1 + ju])
                }
            }
        }

        // The headset spring sits inside the flexible fork. The longer hose hangs in one loose loop.
        let junction = Vec3(-0.43, 0.014, 0.0)
        let mainPoints = sampleSpline([
            junction, Vec3(-0.43, -0.14, 0.0), Vec3(-0.44, -0.34, -0.035),
            Vec3(-0.34, -0.55, -0.048), Vec3(-0.11, -0.691, -0.032),
            Vec3(0.17, -0.678, 0.006), Vec3(0.41, -0.51, 0.047),
            Vec3(0.53, -0.25, 0.052), Vec3(0.536, -0.125, 0.052),
            Vec3(0.514, -0.045, 0.050)
        ], perSeg: 15)
        let hoseRadii = mainPoints.indices.map { index in
            let remaining = Double(mainPoints.count - 1 - index)
            return 0.049 + 0.004 * max(0, 1 - remaining / 15)
        }
        addTube(mainPoints, radii: hoseRadii, mat: .tube, radialSegs: 28, capEnd: true)

        func mirrored(_ point: Vec3) -> Vec3 {
            Vec3(2 * junction.x - point.x, point.y, point.z)
        }

        let leftFork = [
            Vec3(-0.430, -0.032, 0), junction, Vec3(-0.447, 0.065, 0.001),
            Vec3(-0.524, 0.116, 0.002), Vec3(-0.596, 0.167, 0.005), Vec3(-0.626, 0.231, 0.012),
            Vec3(-0.643, 0.326, 0.026)
        ]
        for arm in [leftFork, leftFork.map(mirrored)] {
            let points = sampleSpline(arm, perSeg: 12)
            let radii = points.map { point in
                let flare = 0.006 * sin(.pi * max(0, min(1, (point.y + 0.03) / 0.335)))
                let taper = 0.013 * max(0, min(1, point.y / 0.326))
                return 0.050 + flare - taper
            }
            addTube(points, radii: radii, mat: .tube, radialSegs: 28, capEnd: true)
        }

        let leftBinaural = [
            Vec3(-0.639, 0.298, 0.022), Vec3(-0.658, 0.423, 0.041),
            Vec3(-0.670, 0.557, 0.054), Vec3(-0.645, 0.654, 0.065),
            Vec3(-0.585, 0.721, 0.077), Vec3(-0.557, 0.729, 0.090)
        ]
        let binaurals = [leftBinaural, leftBinaural.map(mirrored)]
        for arm in binaurals {
            let points = sampleSpline(arm, perSeg: 12)
            addTube(points, radii: Array(repeating: 0.024, count: points.count), mat: .chrome, radialSegs: 24)
        }

        func addEartip(base: Vec3, dir: Vec3) {
            let w = dir.normalized
            let u = Vec3(0, 0, 1).cross(w).normalized
            let v = w.cross(u).normalized
            let profile: [(Double, Double, Mat)] = [
                (0.026, -0.017, .eartip), (0.036, 0.000, .eartip), (0.046, 0.020, .eartip),
                (0.054, 0.042, .eartip), (0.055, 0.065, .eartip), (0.049, 0.084, .eartip),
                (0.035, 0.099, .eartip), (0.022, 0.101, .eartip), (0.015, 0.096, .bore),
                (0.013, 0.075, .bore), (0.001, 0.074, .bore)
            ]
            addLathe(center: base, uAxis: u, vAxis: v, wAxis: w, profile: profile, radialSegs: 32)
        }
        for arm in binaurals {
            let tip = arm[arm.count - 1]
            addEartip(base: tip, dir: tip - arm[arm.count - 2])
        }

        // The stem runs into the waist of the dual-head chestpiece, between its two diaphragms.
        addTube(
            [Vec3(0.522, -0.068, 0.051), Vec3(0.491, 0.020, 0.046), Vec3(0.446, 0.177, 0.035)],
            radii: [0.034, 0.031, 0.039],
            mat: .brushed,
            radialSegs: 24
        )

        let center = Vec3(0.425, 0.255, 0.032)
        let faceNormal = Vec3(0.22, -0.10, 1).normalized
        let faceAcross = Vec3(0, 1, 0).cross(faceNormal).normalized
        let faceUp = faceNormal.cross(faceAcross).normalized
        let headProfile: [(Double, Double, Mat)] = [
            (0.001, -0.112, .diaphragm), (0.131, -0.112, .diaphragm),
            (0.143, -0.114, .rim), (0.157, -0.113, .rim), (0.169, -0.104, .rim),
            (0.172, -0.087, .rim), (0.166, -0.076, .rim),
            (0.154, -0.069, .brushed), (0.140, -0.049, .brushed),
            (0.137, -0.020, .brushed), (0.151, 0.007, .brushed), (0.183, 0.035, .brushed),
            (0.229, 0.052, .brushed), (0.241, 0.061, .brushed), (0.246, 0.073, .rim),
            (0.246, 0.092, .rim), (0.238, 0.103, .rim), (0.221, 0.105, .rim),
            (0.211, 0.100, .rim), (0.208, 0.095, .diaphragm),
            (0.197, 0.095, .diaphragm), (0.001, 0.095, .diaphragm)
        ]
        addLathe(center: center, uAxis: faceAcross, vAxis: faceUp, wAxis: faceNormal,
                 profile: headProfile, radialSegs: 72)

        return Mesh(vertices: verts, triangles: indices)
    }

    struct GeometryParts {
        let sources: [SCNGeometrySource]
        let elements: [SCNGeometryElement]
        let materials: [Mat]
    }

    static let parts: GeometryParts = {
        let positions = shared.vertices.map { SCNVector3(Float($0.pos.x), Float($0.pos.y), Float($0.pos.z)) }
        let normals = shared.vertices.map { SCNVector3(Float($0.nrm.x), Float($0.nrm.y), Float($0.nrm.z)) }
        var batches = [[UInt32]](repeating: [], count: Mat.allCases.count + 1)
        for index in stride(from: 0, to: shared.triangles.count, by: 3) {
            let triangle = shared.triangles[index ..< index + 3]
            let material = shared.vertices[Int(triangle[triangle.startIndex])].mat
            batches[material.rawValue].append(contentsOf: triangle)
        }
        let materials = Mat.allCases.filter { !batches[$0.rawValue].isEmpty }
        return GeometryParts(
            sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals)],
            elements: materials.map { SCNGeometryElement(indices: batches[$0.rawValue], primitiveType: .triangles) },
            materials: materials
        )
    }()

    static func geometry(darkMode: Bool) -> SCNGeometry {
        let mesh = SCNGeometry(sources: parts.sources, elements: parts.elements)
        mesh.materials = parts.materials.map { finish in
            let (base, roughness, metalness): (UInt32, CGFloat, CGFloat) = switch finish {
            case .tube: (darkMode ? 0x568C81 : 0x386A61, 0.48, 0.0)
            case .chrome: (0xCED1D0, 0.22, 0.72)
            case .brushed: (0xA9AEAD, 0.35, 0.68)
            case .rim: (0x343836, 0.56, 0.0)
            case .eartip: (0x242A29, 0.58, 0.0)
            case .diaphragm: (0xDBDDD5, 0.5, 0.0)
            case .bore: (0x1D282B, 0.65, 0)
            }
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = UIColor(red: CGFloat((base >> 16) & 255) / 255,
                                                green: CGFloat((base >> 8) & 255) / 255,
                                                blue: CGFloat(base & 255) / 255, alpha: 1)
            material.roughness.contents = roughness
            material.metalness.contents = metalness
            return material
        }
        return mesh
    }
}

private struct StethoscopeSceneKitView: UIViewRepresentable {
    let pitch: Double
    let yaw: Double
    let roll: Double
    let darkMode: Bool

    final class Coordinator {
        let stethNode = SCNNode()
        var darkMode: Bool?
        var orientation: SIMD3<Double>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 120
        view.rendersContinuously = false
        view.allowsCameraControl = false
        view.isUserInteractionEnabled = false

        let scene = SCNScene()
        let camNode = SCNNode()
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = 53.91
        camera.zNear = 0.2
        camera.zFar = 10.0
        camNode.camera = camera
        camNode.position = SCNVector3(0, 0, 2.85)
        scene.rootNode.addChildNode(camNode)
        scene.rootNode.addChildNode(context.coordinator.stethNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 430
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
        let studio: [(SCNVector3, CGFloat, UIColor)] = [
            (SCNVector3(-2.0, 3.4, 4.1), 960, UIColor(red: 1, green: 0.97, blue: 0.92, alpha: 1)),
            (SCNVector3(3.0, -1.8, 2.8), 540, UIColor(red: 0.88, green: 0.96, blue: 1, alpha: 1)),
            (SCNVector3(1.0, 3.2, -2.2), 680, .white),
        ]
        for (position, intensity, color) in studio {
            let light = SCNLight()
            light.type = .directional
            light.intensity = intensity
            light.color = color
            let node = SCNNode()
            node.light = light
            scene.rootNode.addChildNode(node)
            node.position = position
            node.look(at: SCNVector3Zero)
        }
        view.scene = scene
        view.pointOfView = camNode

        applyState(to: view, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        applyState(to: view, coordinator: context.coordinator)
    }

    private func applyState(to view: SCNView, coordinator: Coordinator) {
        let orientation = SIMD3(pitch, yaw, roll)
        guard orientation != coordinator.orientation || darkMode != coordinator.darkMode else { return }
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        if coordinator.darkMode != darkMode {
            coordinator.stethNode.geometry = StethoscopeMeshData.geometry(darkMode: darkMode)
            coordinator.darkMode = darkMode
        }
        let rx = simd_quatf(angle: Float(pitch), axis: SIMD3(1, 0, 0))
        let ry = simd_quatf(angle: Float(yaw), axis: SIMD3(0, 1, 0))
        let rz = simd_quatf(angle: Float(roll), axis: SIMD3(0, 0, 1))
        coordinator.stethNode.simdOrientation = rz * rx * ry
        SCNTransaction.commit()
        coordinator.orientation = orientation
        view.setNeedsDisplay()
    }
}

/// A pre-lit 3D pass composited with hand-drawn marks. The GPU samples one transparent
/// atlas. Core Animation releases the animation at rest, without a display-link timer.
struct StudyMotionClip: View {
    let sequence: MiniatureSequence
    var playing: Bool
    var step: Int?
    var holdsFirstFrame: Bool
    @Environment(\.studyTheme) private var theme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ sequence: MiniatureSequence, playing: Bool = true, step: Int? = nil, holdsFirstFrame: Bool = false) {
        self.sequence = sequence
        self.playing = playing
        self.step = step
        self.holdsFirstFrame = holdsFirstFrame
    }

    var body: some View {
        AtlasView(sequence: sequence, playing: playing && !reduceMotion, step: step,
                  waitingAtStart: holdsFirstFrame || (sequence == .setup && !playing && !reduceMotion),
                  suspended: phase != .active, ink: UIColor(theme.rim))
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct AtlasView: UIViewRepresentable {
    let sequence: MiniatureSequence
    let playing: Bool
    let step: Int?
    let waitingAtStart: Bool
    let suspended: Bool
    let ink: UIColor

    final class CelView: UIView {
        var sequence: MiniatureSequence?
        var playing = false
        var step: Int?
        var waitingAtStart = false
        var started = false
        private var suspended = false
        let inkLayer = CALayer()
        let inkMask = CALayer()

        func suspend(_ suspended: Bool) {
            guard suspended != self.suspended else { return }
            self.suspended = suspended
            if suspended {
                let now = layer.convertTime(CACurrentMediaTime(), from: nil)
                layer.speed = 0
                layer.timeOffset = now
            } else {
                let stopped = layer.timeOffset
                layer.speed = 1
                layer.timeOffset = 0
                layer.beginTime = 0
                layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - stopped
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            inkLayer.frame = bounds
            inkMask.frame = inkLayer.bounds
            CATransaction.commit()
        }
        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            layer.masksToBounds = true
            inkLayer.mask = inkMask
            layer.addSublayer(inkLayer)
        }
        required init?(coder: NSCoder) { nil }
    }

    func makeUIView(context: Context) -> CelView { CelView(frame: .zero) }

    func updateUIView(_ view: CelView, context: Context) {
        let resolvedInk = ink.resolvedColor(with: view.traitCollection)
        view.inkLayer.backgroundColor = resolvedInk.cgColor
        view.suspend(suspended)
        guard sequence != view.sequence || playing != view.playing || step != view.step
                || waitingAtStart != view.waitingAtStart else { return }
        let previous = view.step
        let differentStep = sequence != view.sequence || previous != step
        if differentStep { view.started = false }
        let alreadyStarted = view.started
        // A second tap may arrive while the pencil is still crossing the page.
        let visibleRect = sequence == .setup && view.sequence == .setup && view.layer.animation(forKey: "miniature") != nil
            ? view.layer.presentation()?.contentsRect : nil
        view.waitingAtStart = waitingAtStart
        view.sequence = sequence
        view.step = step
        view.playing = playing
        let rows = (sequence.frames + 7) / 8
        func rect(_ frame: Int) -> CGRect {
            CGRect(x: CGFloat(frame % 8) / 8, y: CGFloat(frame / 8) / CGFloat(rows),
                   width: 1.0 / 8, height: 1.0 / CGFloat(rows))
        }
        let stridePerStep = MiniatureSequence.setupFramesPerStep
        let end = step.map { min(sequence.frames - 1, ($0 + 1) * stridePerStep) } ?? (sequence.frames - 1)
        let visibleFrame = visibleRect.map { rect in
            let row = Int((rect.minY * CGFloat(rows)).rounded())
            let column = Int((rect.minX * 8).rounded())
            return row * 8 + column
        }
        let start = step.map { index in
            if let visibleFrame { return min(sequence.frames - 1, max(0, visibleFrame)) }
            return differentStep ? (previous.map { min(sequence.frames - 1, ($0 + 1) * stridePerStep) } ?? index * stridePerStep) : index * stridePerStep
        } ?? 0
        let layer = view.layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: "miniature")
        layer.contents = UIImage(named: "Motion-" + sequence.rawValue)?.cgImage
        view.inkLayer.isHidden = sequence != .generation
        view.inkMask.removeAnimation(forKey: "miniature")
        view.inkMask.contents = sequence == .generation ? UIImage(named: "Motion-generation-ink")?.cgImage : nil
        layer.contentsGravity = .resize
        let restingFrame = waitingAtStart && !playing ? (step ?? 0) * stridePerStep : end
        layer.contentsRect = rect(!playing && sequence.loops ? sequence.frames / 2 : restingFrame)
        view.inkMask.contentsRect = layer.contentsRect
        CATransaction.commit()
        guard playing, start != end, !alreadyStarted || sequence.loops else { return }
        view.started = true
        let animation = CAKeyframeAnimation(keyPath: "contentsRect")
        let frames = Array(stride(from: start, through: end, by: start < end ? 1 : -1))
        animation.values = frames.map { NSValue(cgRect: rect($0)) } + [NSValue(cgRect: rect(sequence.loops ? start : end))]
        animation.keyTimes = (0...frames.count).map { NSNumber(value: Double($0) / Double(frames.count)) }
        animation.calculationMode = .discrete
        animation.duration = Double(frames.count) / sequence.fps
        if #available(iOS 15.0, *) {
            let rate = Float(sequence.fps)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: 60, preferred: rate)
        }
        animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
        if sequence.loops { animation.repeatCount = .infinity }
        layer.add(animation, forKey: "miniature")
        if sequence == .generation { view.inkMask.add(animation, forKey: "miniature") }
    }
}

enum StudyLanding: Equatable {
    case desk, planner(Int)
}

private struct LandingAnchor {
    let kind: StudyLanding
    let bounds: Anchor<CGRect>
}

private struct LaunchArtAnchor: PreferenceKey {
    static var defaultValue: LandingAnchor? { nil }
    static func reduce(value: inout LandingAnchor?, nextValue: () -> LandingAnchor?) {
        value = nextValue() ?? value
    }
}

private enum LandingVisibility: EnvironmentKey {
    static let defaultValue = true
}

private extension EnvironmentValues {
    var landingArtVisible: Bool {
        get { self[LandingVisibility.self] }
        set { self[LandingVisibility.self] = newValue }
    }
}

private struct LandingArt: ViewModifier {
    let kind: StudyLanding?
    @Environment(\.landingArtVisible) private var visible

    func body(content: Content) -> some View {
        content.opacity(kind == nil || visible ? 1 : 0)
            .anchorPreference(key: LaunchArtAnchor.self, value: .bounds) { anchor in
                kind.map { LandingAnchor(kind: $0, bounds: anchor) }
            }
    }
}

extension View {
    func launchArtDestination(_ kind: StudyLanding?) -> some View {
        modifier(LandingArt(kind: kind))
    }

    func openingDesk(ready: Bool, finished: Binding<Bool>) -> some View {
        modifier(DeskEntrance(ready: ready, finished: finished))
    }
}

private struct DeskEntrance: ViewModifier {
    let ready: Bool
    @Binding var finished: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.environment(\.landingArtVisible, finished || reduced)
            .overlayPreferenceValue(LaunchArtAnchor.self) { anchor in
                if !finished {
                    GeometryReader { geometry in
                        OpeningDesk(ready: ready, kind: anchor?.kind,
                                    destination: anchor.map { geometry[$0.bounds] },
                                    bounds: geometry.size, finished: $finished)
                    }
                    // Match the system launch image's full-window coordinate space.
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

private struct OpeningDesk: View {
    let ready: Bool
    let kind: StudyLanding?
    let destination: CGRect?
    let bounds: CGSize
    @Binding var finished: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress: CGFloat = 0
    @State private var started = false
    @State private var landing: StudyLanding?
    @State private var lastTarget: CGRect?

    private enum Request: Equatable {
        case waiting, ready(StudyLanding?)
    }

    private var request: Request {
        ready && phase == .active ? .ready(kind) : .waiting
    }

    var body: some View {
        DeskFlight(progress: progress, landing: landing, target: destination ?? lastTarget,
                   size: bounds, reduced: reduced)
            .task(id: request) {
                guard case .ready = request, !started else { return }
                if CommandLine.arguments.contains("-captureOpeningMidFlight") {
                    started = true
                    landing = kind
                    lastTarget = destination
                    progress = 0.32
                    return
                }
                if destination == nil {
                    do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                started = true
                landing = kind
                lastTarget = destination
                let timing: Animation
                if reduced || kind == nil {
                    timing = .easeOut(duration: 0.22)
                } else if case .planner = kind {
                    timing = .linear(duration: 1.65)
                } else {
                    timing = .linear(duration: 1.17)
                }
                withAnimation(timing, completionCriteria: .removed) {
                    progress = 1
                } completion: {
                    finished = true
                }
            }
            .onChange(of: phase) { _, phase in
                if phase == .background && ready { finished = true }
            }
    }
}

private struct DeskFlight: View, Animatable {
    var progress: CGFloat
    let landing: StudyLanding?
    let target: CGRect?
    let size: CGSize
    let reduced: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func phase(from start: CGFloat, to end: CGFloat) -> CGFloat {
        let t = max(0, min(1, (progress - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let posterSide: CGFloat = 176
        let rect = target ?? CGRect(origin: center, size: .zero)
        let moves = !reduced && landing != nil && target != nil
        let travel = phase(from: 0.35, to: 1.0)
        let arrive = phase(from: 0.36, to: 0.99)
        let dissolve = phase(from: 0.15, to: 0.47)
        let revealContent = phase(from: 0.46, to: 1.0)
        let currentSide = posterSide + (rect.width - posterSide) * arrive
        let point = CGPoint(x: center.x + (rect.midX - center.x) * travel,
                            y: center.y + (rect.midY - center.y) * travel)

        ZStack(alignment: .topLeading) {
            Color("LaunchCanvas")
                .opacity(1 - (moves ? revealContent : progress))

            StudyMotionClip(.launch, playing: moves && progress > 0, holdsFirstFrame: true)
                .frame(width: posterSide, height: posterSide)
                .position(center)
                .opacity(1 - (moves ? dissolve : progress))

            if moves {
                // The halo and model share the destination rectangle until the live view takes over.
                StudyStethoscope3DView(cinematicProgress: arrive)
                    .studyTheme(.menu)
                    .frame(width: currentSide, height: currentSide)
                    .position(point)
                    .opacity(dissolve)
            }
        }
    }
}

// MARK: - Study animation

/// The leading highlight and progress arc run on the same track.
struct StudyMasteryRing: View {
    let progress: Double
    let valueText: String
    var caption: String = ""
    var size: CGFloat = 78
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedProgress: Double = 0

    var body: some View {
        let clamped = max(0, min(1, progress))
        let shown = reduceMotion ? clamped : animatedProgress
        let strokeW = max(6, size * 0.105)
        ZStack {
            Circle()
                .stroke(theme.wash, lineWidth: strokeW)
            Circle()
                .stroke(theme.rim.opacity(0.24), lineWidth: 1)
                .padding(-strokeW * 0.48)

            Circle()
                .inset(by: strokeW / 2)
                .trim(from: 0, to: shown)
                .stroke(
                    AngularGradient(
                        colors: [theme.rim, theme.ink, theme.ink],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: strokeW, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: theme.ink.opacity(0.28), radius: 4, x: 0, y: 2)

            if shown > 0.03 {
                let angle = -Double.pi / 2 + shown * 2 * Double.pi
                let radius = (size - strokeW) / 2
                Circle()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: strokeW * 0.52, height: strokeW * 0.52)
                    .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius)
            }

            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: max(12, size * 0.21), weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(theme.ink)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                if !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: max(8, size * 0.12), weight: .semibold))
                        .foregroundStyle(StudyPalette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .padding(strokeW + 2)
        }
        .frame(width: size, height: size)
        .onChange(of: clamped, initial: true) { _, next in
            withAnimation(reduceMotion ? nil : StudyMotion.reveal) { animatedProgress = next }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption.isEmpty ? "Progress" : caption) \(valueText)")
    }
}

/// The trace and cursor share a continuous sweep.
struct StudyLiveEcgRibbon: View {
    var rhythm: CardiacRhythmKind = .sinus
    var label: String = "Live clinical telemetry"
    @Environment(\.studyTheme) private var theme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    var body: some View {
        let paused = reduceMotion || phase != .active || Self.uiTestQuiescent
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: paused)) { timeline in
            let elapsed = paused ? 0.62 : max(0, timeline.date.timeIntervalSince(start))
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let midY = h * 0.56
                let amp = h * 0.36
                let samples = 96
                let headU = (elapsed / 3.0).truncatingRemainder(dividingBy: 1.0)
                let headPoint = CGPoint(x: CGFloat(headU) * w, y: midY - CGFloat(rhythm.amplitude(at: headU * 2.2)) * amp)

                // Subtle telemetry grid
                var grid = Path()
                let step = max(14, w / 16)
                var x: CGFloat = step
                while x < w {
                    grid.move(to: CGPoint(x: x, y: 3))
                    grid.addLine(to: CGPoint(x: x, y: h - 3))
                    x += step
                }
                grid.move(to: CGPoint(x: 4, y: midY))
                grid.addLine(to: CGPoint(x: w - 4, y: midY))
                context.stroke(grid, with: .color(theme.rim.opacity(0.16)), lineWidth: 0.7)

                // Authentic bedside oscilloscope phosphor-decay trace with moving erase gap
                let eraseGap = 0.09
                var prevPt: CGPoint? = nil
                for i in 0...samples {
                    let u = Double(i) / Double(samples)
                    let px = CGFloat(u) * w
                    let py = midY - CGFloat(rhythm.amplitude(at: u * 2.2)) * amp
                    let pt = CGPoint(x: px, y: py)
                    // Age behind the sweeping beam (0 = fresh at beam, 1 = oldest right ahead of erase gap)
                    var age = headU - u
                    if age < 0 { age += 1.0 }
                    if age > 1.0 - eraseGap {
                        prevPt = nil
                        continue
                    }
                    if let p0 = prevPt {
                        let decay = pow(max(0.0, 1.0 - age / (1.0 - eraseGap)), 1.55)
                        let alpha = 0.14 + 0.84 * decay
                        var seg = Path()
                        seg.move(to: p0)
                        seg.addLine(to: pt)
                        context.stroke(
                            seg,
                            with: .color(theme.ink.opacity(alpha)),
                            style: StrokeStyle(lineWidth: 1.6 + 0.8 * CGFloat(decay), lineCap: .round, lineJoin: .round)
                        )
                    }
                    prevPt = pt
                }

                // Glowing cathode ray cursor
                let outerGlow = CGRect(x: headPoint.x - 8, y: headPoint.y - 8, width: 16, height: 16)
                context.fill(Path(ellipseIn: outerGlow), with: .color(theme.ink.opacity(0.22)))
                let coreDot = CGRect(x: headPoint.x - 3, y: headPoint.y - 3, width: 6, height: 6)
                context.fill(Path(ellipseIn: coreDot), with: .color(theme.ink))
                let hotSpec = CGRect(x: headPoint.x - 1.3, y: headPoint.y - 1.3, width: 2.6, height: 2.6)
                context.fill(Path(ellipseIn: hotSpec), with: .color(Color.white.opacity(0.85)))
            }
        }
        .frame(height: 36)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background { StudySurface(depth: .recessed, radius: 14, fill: theme.surface, outline: theme.rim.opacity(0.32)) }
        .accessibilityHidden(true)
    }
}

/// The timer marker sits on the end of the progress arc.
struct StudyFocusOrbitalRing: View {
    let progress: Double
    let active: Bool
    var size: CGFloat = 124
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = max(0, min(1, progress))
        let trackInset: CGFloat = 6
        let markerAngle = fraction * 2 * Double.pi - Double.pi / 2
        let trackRadius = size / 2 - trackInset
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [theme.wash.opacity(0.6), theme.wash.opacity(0.08)],
                                     center: .center, startRadius: 0, endRadius: size / 2))
            Circle()
                .inset(by: trackInset)
                .stroke(theme.rim.opacity(0.28), lineWidth: 5.5)
            Circle()
                .inset(by: trackInset)
                .trim(from: 0, to: fraction)
                .stroke(theme.ink, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if fraction > 0 {
                Circle()
                    .fill(theme.ink)
                    .frame(width: 8, height: 8)
                    .offset(x: trackRadius * CGFloat(cos(markerAngle)), y: trackRadius * CGFloat(sin(markerAngle)))
            }

            StudyArtwork(artwork: .focus, size: size * 0.62)
                .studyKineticFloat(amplitude: 1.8, period: 3.4, enabled: active)
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : StudyMotion.selection, value: fraction)
        .accessibilityHidden(true)
    }
}

/// The player adds a quiet visual pulse while audio is running.
struct StudyAcousticHalo: View {
    let active: Bool
    var size: CGFloat = 166
    @Environment(\.studyTheme) private var theme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    var body: some View {
        let paused = !active || reduceMotion || phase != .active || Self.uiTestQuiescent
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
                let t = paused ? 0.25 : max(0, timeline.date.timeIntervalSince(start))
                Canvas { context, canvasSize in
                    let cx = canvasSize.width / 2
                    let cy = canvasSize.height / 2
                    let maxR = min(cx, cy)
                    for i in 0..<2 {
                        let wave = (t / 2.1 + Double(i) / 2.0).truncatingRemainder(dividingBy: 1.0)
                        let r = maxR * CGFloat(0.48 + 0.45 * wave)
                        let alpha = paused ? 0.12 : 0.38 * sin(.pi * wave)
                        let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                        context.stroke(Path(ellipseIn: rect), with: .color(theme.rim.opacity(alpha)), lineWidth: 1.8)
                    }
                }
            }
            StudyArtwork(artwork: .audio, size: size * 0.72)
                .studyKineticFloat(amplitude: 2.4, period: 4.2, enabled: active)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A restrained bob for a single active hero object.
private struct StudyKineticFloatModifier: ViewModifier {
    let amplitude: CGFloat
    let period: Double
    let enabled: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    func body(content: Content) -> some View {
        let paused = !enabled || reduceMotion || phase != .active || Self.uiTestQuiescent
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
            let t = paused ? 0.0 : max(0, timeline.date.timeIntervalSince(start))
            let w = (t / max(0.5, period)) * 2 * Double.pi
            let bob = paused ? 0.0 : sin(w) * 0.74 + sin(w * 2) * 0.12
            let yawDeg = paused ? 0.0 : 2.2 * sin(w - .pi / 7)
            let pitchDeg = paused ? 0.0 : 1.2 * sin(w + .pi / 3)
            content
                .offset(y: CGFloat(bob) * amplitude)
                .rotation3DEffect(.degrees(yawDeg), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                .rotation3DEffect(.degrees(pitchDeg), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        }
    }
}

/// One light pass on entry. The card is still while it is being read.
private struct StudyGlassSheenModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var swept = false

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    func body(content: Content) -> some View {
        let enabled = !reduceMotion && phase == .active && !Self.uiTestQuiescent
        content.overlay {
            if enabled {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(scheme == .dark ? 0.06 : 0.12), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: geo.size.width * 0.46)
                    .offset(x: swept ? geo.size.width : -geo.size.width * 0.46)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .allowsHitTesting(false)
            }
        }
        .task(id: enabled) {
            guard enabled, !swept else { return }
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            withAnimation(.easeInOut(duration: 0.74)) { swept = true }
        }
    }
}

/// Smooth staggered spring reveal for dashboard cards (instant in reduced motion / UI tests).
private struct StudyStaggerAppearModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    func body(content: Content) -> some View {
        let immediate = reduceMotion || Self.uiTestQuiescent
        content
            .opacity(immediate || shown ? 1 : 0)
            .offset(y: immediate || shown ? 0 : 8)
            .scaleEffect(immediate || shown ? 1 : 0.985)
            .onAppear {
                guard !immediate, !shown else { return }
                withAnimation(StudyMotion.reveal.delay(Double(min(index, 5)) * 0.035)) {
                    shown = true
                }
            }
    }
}

extension View {
    func studyKineticFloat(amplitude: CGFloat = 2.6, period: Double = 3.6, enabled: Bool = true) -> some View {
        modifier(StudyKineticFloatModifier(amplitude: amplitude, period: period, enabled: enabled))
    }

    func studyGlassSheen(radius: CGFloat = 22) -> some View {
        modifier(StudyGlassSheenModifier(radius: radius))
    }

    func studyStagger(_ index: Int) -> some View {
        modifier(StudyStaggerAppearModifier(index: index))
    }
}
