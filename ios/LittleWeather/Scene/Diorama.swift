import SceneKit
import simd

/// One floating world: its models, lights, weather and camera.
final class Diorama: @unchecked Sendable {
    let scenery: Scenery
    let scene = SCNScene()
    let camera = SCNNode()

    private let root = SCNNode(), model: ModelFile, body: SCNNode
    private let toy = Materials.toy(), cloudToy = Materials.toy()
    private let sun = SCNNode(), lamps: [SCNNode]
    private var clouds: [SCNNode] = []
    private let rain: SCNNode, snow: SCNNode
    private let props: SceneProps
    /// Small pictures have an edge, so nothing may reach past it.
    private let isPicture: Bool

    /// x, y, z, size, and the cloud cover at which each cloud appears.
    private static let sky: [(SIMD3<Double>, Double, Double)] = [
        ([3.4, 6.2, -1.6], 1.0, 0.03), ([-3.4, 6.9, 2.4], 0.8, 0.3), ([0.4, 7.4, 1.4], 1.15, 0.55),
        ([2.9, 7.1, 2.9], 0.95, 0.7), ([-2.6, 7.9, -2.4], 1.2, 0.78), ([0.6, 8.1, -3.0], 1.1, 0.86),
    ]

    init(_ scenery: Scenery, isPicture: Bool = false) {
        self.scenery = scenery
        self.isPicture = isPicture
        model = .named(scenery.rawValue)
        body = model.instance(toy)
        props = SceneProps(scenery, body, beams: !isPicture)
        scene.background.contents = UIColor.clear
        scene.rootNode.addChildNode(root)
        root.addChildNode(body)

        let light = SCNLight()
        light.type = .directional
        light.castsShadow = true
        light.shadowMode = .forward
        light.shadowMapSize = CGSize(width: 2048, height: 2048)
        light.shadowSampleCount = 8
        light.shadowRadius = 2.5
        light.shadowBias = 0.6
        light.shadowColor = UIColor(white: 0, alpha: 1)
        light.automaticallyAdjustsShadowProjection = false
        light.orthographicScale = 9.5
        light.zNear = 1
        light.zFar = 50
        sun.light = light
        scene.rootNode.addChildNode(sun)

        lamps = model.lights.map { lamp in
            let node = SCNNode(), l = SCNLight()
            l.type = .omni
            l.color = UIColor(hex: lamp.color)
            l.attenuationStartDistance = 0.1
            l.attenuationEndDistance = 6
            l.attenuationFalloffExponent = 2
            node.light = l
            node.simdPosition = SIMD3(lamp.position[0], lamp.position[1], lamp.position[2])
            return node
        }
        rain = Self.precipitation(620, SCNBox(width: 0.022, height: 0.42, length: 0.022, chamferRadius: 0), Materials.falling("""
            y = fmod(off.y * H + uTime * -(9. + off.w * 3.), H); y = y < 0. ? y + H : y;
            float lean = uWind * .5;
            p.x += p.y * lean;
            p += float3((off.x - .5) * 9.6 + (y - H * .5) * lean, y, (off.z - .5) * 9.6);
            """, height: 7.4, opacity: 0.62))
        snow = Self.precipitation(700, SCNBox(width: 0.075, height: 0.075, length: 0.075, chamferRadius: 0), Materials.falling("""
            y = fmod(off.y * H - uTime * (.7 + off.w * .6), H); y = y < 0. ? y + H : y;
            p *= .6 + off.w * .7;
            p += float3((off.x - .5) * 9.6 + sin(uTime * .9 + off.w * 30.) * .3 + (y - H * .5) * uWind * .9, y, (off.z - .5) * 9.6 + cos(uTime * .7 + off.x * 30.) * .3);
            """, height: 7.4, opacity: 0.95))
        lamps.forEach(body.addChildNode)
        clouds = Self.sky.map { _ in ModelFile.named("cloud").instance(cloudToy) }
        clouds.forEach(root.addChildNode)
        scene.rootNode.addChildNode(rain)
        scene.rootNode.addChildNode(snow)

        let lens = SCNCamera()
        lens.fieldOfView = 20
        lens.projectionDirection = .vertical
        camera.camera = lens
        scene.rootNode.addChildNode(camera)
    }

    /// Fits the world into the free part of a view, leaving `top` and `bottom` points for other content.
    func frame(size: CGSize, top: Double, bottom: Double, zoom: Double = 1) {
        guard size.width > 0, size.height > 0 else { return }
        let half = tan(10 * Double.pi / 180), h = size.height, free = max(80, h - top - bottom)
        let dist = max(14.6 / (2 * half * size.width / h), 13.4 * h / free / (2 * half)) / zoom
        let e = 0.47, side = cos(e) / 2.squareRoot()
        let shift = (top - bottom) / 2 / h * 2 * half * dist
        let up = SIMD3(-sin(e) / 2.squareRoot(), cos(e), -sin(e) / 2.squareRoot())
        let target = SIMD3(0, 2.1, 0) + up * shift
        camera.simdPosition = SIMD3<Float>(target + SIMD3(side, sin(e), side) * dist)
        camera.simdLook(at: SIMD3<Float>(target))
        camera.camera?.zNear = max(1, dist - 16)
        camera.camera?.zFar = dist + 24
        distance = dist
    }
    private var distance = 40.0

    /// Dresses the world for a moment in time. `still` freezes idle movement for Reduce Motion.
    func update(_ s: SceneState, time t: Double, yaw: Double, still: Bool = false) {
        root.simdEulerAngles.y = Float(yaw + (still ? 0 : sin(t * 0.32) * 0.16))
        root.simdPosition.y = still ? 0 : Float(sin(t * 0.8) * 0.1)

        let day = smoothstep(s.alt, -4, 14), dark = 1 - smoothstep(s.alt, -7, 5)
        let gloom = clamp(s.cloud * 0.55 + max(s.rain, s.snow * 0.5, s.fog) * 0.35)
        let night = clamp(dark + gloom * 0.25 * (1 - dark))
        let strike = s.storm > 0.5 && !still ? max(0, sin(t * 1.3) - 0.985) * 66 * (sin(t * 47) > -0.3 ? 1 : 0.2) : 0

        // the sun crosses from left to right; once it has set, the moon takes over from the back left
        let front = SIMD3(1.0, 0, 1) / 2.squareRoot(), right = SIMD3(1.0, 0, -1) / 2.squareRoot()
        var from: SIMD3<Double>
        if s.alt > -2 {
            let a = clamp(s.angle, -105, 105) * .pi / 180, e = clamp(s.alt * 1.1, 9, 62) * .pi / 180
            from = simd_normalize(front * (cos(a) * 0.75 + 0.15) + right * sin(a)) * cos(e) * 24
            from.y = sin(e) * 24
            sun.light?.color = RGB(255, 154, 90).mix(RGB(255, 243, 223), smoothstep(s.alt, 0, 24)).uiColor
            sun.light?.intensity = 1100 * smoothstep(s.alt, -2, 9) * (1 - gloom * 0.78)
        } else {
            from = [-6, 17, 9]
            sun.light?.color = RGB(142, 166, 255).uiColor
            sun.light?.intensity = 480 * smoothstep(-s.alt, 2, 9) * (1 - gloom * 0.5)
        }
        sun.simdPosition = SIMD3<Float>(from)
        sun.simdLook(at: .zero)
        for (node, lamp) in zip(lamps, model.lights) { node.light?.intensity = lamp.power * 150 * night * night }

        let power = (lerp(2.0, 2.3, day) + gloom * 0.35 * day + strike * 4) / .pi
        let skyLight = RGB(86, 99, 184).mix(RGB(220, 235, 255), day).linear * power
        let ground = RGB(74, 53, 104).mix(RGB(216, 185, 154), day).linear * power
        let haze = RGB(58, 58, 99).mix(RGB(223, 229, 234), day).linear
        for m in [toy, cloudToy] + props.materials {
            Materials.set(m, "uSky", skyLight)
            Materials.set(m, "uGround", ground)
            Materials.set(m, "uNight", night)
            Materials.set(m, "uFogColor", haze)
            Materials.set(m, "uFog", SIMD3(s.fog * 0.85, distance - 7, 0))
            Materials.set(m, "uSnow", s.cover)
            Materials.set(m, "uWet", clamp(s.rain * 1.6))
        }
        Materials.set(cloudToy, "uTint", RGB(255, 255, 255).mix(RGB(141, 153, 173), clamp(s.rain * 0.8 + s.storm * 0.5)).linear)

        for (i, (at, size, cover)) in Self.sky.enumerated() {
            let k = smoothstep(s.cloud, cover - 0.02, cover + 0.18) * size, n = Double(i)
            clouds[i].isHidden = k < 0.01
            clouds[i].simdScale = SIMD3(repeating: Float(max(k, 0.01)))
            let drift = still ? 0 : sin(t * (0.1 + s.wind * 0.12) + n * 1.9) * 0.9
            var y = at.y + (model.height - 6) * 0.75 + sin(t * 0.5 + n) * 0.1
            // as high as a cloud can float before the camera's upper edge cuts it off
            if isPicture { y = min(y, 2.1 + (6.7 - size + 0.32 * (at.x + at.z)) / 0.891) }
            clouds[i].simdPosition = SIMD3<Float>(Float(at.x + drift), Float(y), Float(at.z - drift))
            clouds[i].simdEulerAngles.y = .pi / 4
        }
        let drop = RGB(143, 180, 255).mix(RGB(127, 176, 230), day).linear
        for (node, amount, color) in [(rain, s.rain, drop), (snow, s.snow, SIMD3(1, 1, 1) * lerp(0.75, 1, day))] {
            node.isHidden = amount < 0.02
            guard !node.isHidden, let m = node.geometry?.firstMaterial else { continue }
            Materials.set(m, "uTime", t.truncatingRemainder(dividingBy: 3600))
            Materials.set(m, "uWind", s.wind)
            Materials.set(m, "uAmount", amount)
            Materials.set(m, "uColor", color)
        }
        props.update(s, time: t, night: night)
    }

    /// Many copies of one small shape in a single mesh, each with four random numbers for the shader.
    private static func precipitation(_ count: Int, _ box: SCNBox, _ material: SCNMaterial) -> SCNNode {
        let w = Float(box.width) / 2, h = Float(box.height) / 2
        var positions: [SCNVector3] = [], a: [CGPoint] = [], b: [CGPoint] = [], index: [Int32] = []
        // two crossed quads facing the camera's diagonal read as a solid from every side
        let quads: [[SIMD3<Float>]] = [[[-w, -h, w], [w, -h, -w], [w, h, -w], [-w, h, w]], [[-w, -h, -w], [w, -h, w], [w, h, w], [-w, h, -w]]]
        for _ in 0..<count {
            let r = (0..<4).map { _ in Double.random(in: 0..<1) }
            for q in quads {
                let base = Int32(positions.count)
                for p in q { positions.append(SCNVector3(p.x, p.y, p.z)); a.append(CGPoint(x: r[0], y: r[1])); b.append(CGPoint(x: r[2], y: r[3])) }
                index += [0, 1, 2, 0, 2, 3].map { base + $0 }
            }
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(textureCoordinates: a), SCNGeometrySource(textureCoordinates: b)],
                            elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
        material.isDoubleSided = true
        g.materials = [material]
        let node = SCNNode(geometry: g)
        node.boundingBox = (SCNVector3(-9, -1, -9), SCNVector3(9, 9, 9))
        node.castsShadow = false
        node.renderingOrder = 20
        return node
    }
}

extension RGB {
    var uiColor: UIColor { UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1) }
}
extension UIColor {
    convenience init(hex: String) {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0xffffff
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1)
    }
}
