import SceneKit

/// The moving parts: traffic, people, boats, smoke, gulls and so on.
final class SceneProps {
    private(set) var materials: [SCNMaterial] = []
    private let scenery: Scenery, body: SCNNode
    private var parts: [String: SCNNode] = [:]
    private var puffs: [SCNNode] = [], gulls: [SCNNode] = []
    private let beam = SCNNode(), weed = SCNNode()
    private var home: [String: SIMD3<Float>] = [:]
    private var spin = 0.0, last = 0.0
    private var sea: SCNMaterial?
    private var smokeAt = SIMD3<Double>()

    init(_ scenery: Scenery, _ body: SCNNode, beams: Bool = true) {
        self.scenery = scenery
        self.body = body
        body.enumerateHierarchy { n, _ in
            guard let name = n.name, !name.isEmpty, name != "umbrella" else { return }
            parts[name] = n
            home[name] = n.simdPosition
        }
        switch scenery {
        case .city: break
        case .alpine: addSmoke([2.45, 3.75, -1.45])
        case .coast: addSmoke([-2.6, 3.69, -0.95]); addSea(); addGulls(); if beams { addBeam() }
        case .desert: addWeed()
        }
    }

    func update(_ s: SceneState, time t: Double, night: Double) {
        let umbrella = Float(max(0.001, min(1, s.rain * 6)))
        for (name, n) in parts where name.hasPrefix("person") || name == "keeper" {
            n.childNode(withName: "umbrella", recursively: false)?.simdScale = SIMD3(repeating: umbrella)
        }
        switch scenery {
        case .city:
            drive("taxi", t, 9, -4.4, 4.4); drive("blue", t + 3, 11, 4.4, -4.4); drive("van", t + 5, 13, 4.4, -4.4, alongZ: true)
            parts["train"]?.simdPosition.z = Float(-2.05 + sin(t * 0.35) * 1.1)
            for i in 0..<4 {
                guard let p = parts["person\(i)"] else { continue }
                p.simdPosition.y = 0.1 + Float(abs(sin(t * 3 + Double(i))) * 0.03)
                p.simdEulerAngles.y = Float(i) * 1.3
            }
            parts["person2"]?.simdPosition.z = Float(2.45 + sin(t * 0.4) * 1.3)
            parts["person2"]?.simdEulerAngles.y = cos(t * 0.4) > 0 ? 0 : .pi
        case .alpine:
            let a = SIMD3<Float>(-0.35, 2.7, 1.0), b = SIMD3<Float>(-1.9, 4.6, -1.7)
            parts["cabin"]?.simdPosition = simd_mix(a, b, SIMD3(repeating: Float(0.5 - 0.42 * cos(t * 0.3))))
            parts["cabin"]?.simdEulerAngles.z = Float(sin(t * 1.4) * 0.12 * s.wind)
            // a snowman turns up once enough snow has settled
            parts["snowman"]?.simdScale = SIMD3(repeating: Float(max(0.001, smoothstep(s.cover, 0.45, 0.75))))
            smoke(t, 0.2 + s.wind)
        case .coast:
            let a = 0.05 + s.wind * 0.2
            if let sea { Materials.set(sea, "uTime", t.truncatingRemainder(dividingBy: 3600)); Materials.set(sea, "uSwell", a) }
            for (i, r) in [0.6, 1.4, -0.4].enumerated() {
                guard let b = parts["boat\(i)"], let at = home["boat\(i)"] else { continue }
                let n = Double(i)
                b.simdPosition.y = Float(0.46 + swell(Double(at.x), Double(at.z), t.truncatingRemainder(dividingBy: 3600), a))
                b.simdEulerAngles = SIMD3(Float(sin(t * 1.3 + n) * a * 0.8), Float(r + sin(t * 0.3 + n) * 0.12), Float(cos(t * 1.1 + n) * a * 0.8))
            }
            beam.simdEulerAngles.y = Float((t * 0.7).truncatingRemainder(dividingBy: 2 * .pi))
            beam.opacity = smoothstep(night, 0.4, 0.8)
            for (i, g) in gulls.enumerated() {
                let n = Double(i), u = t * (0.35 + n * 0.04) + n * 1.7, r = 2 + n * 0.5
                g.simdPosition = SIMD3(Float(1.2 + cos(u) * r), Float(4.4 + n * 0.4 + sin(u * 2) * 0.2), Float(0.6 + sin(u) * r))
                g.simdEulerAngles.y = Float(-u)
                let flap = Float(sin(t * 7 + n) * 0.35)
                g.childNodes[0].simdEulerAngles.z = flap
                g.childNodes[1].simdEulerAngles.z = -flap
                g.isHidden = night > 0.6 || s.rain > 0.3
            }
            smoke(t, 0.2 + s.wind)
        case .desert:
            spin += clamp(t - last, 0, 0.1) * (0.6 + s.wind * 9)
            last = t
            parts["fan"]?.simdEulerAngles.z = Float(spin.truncatingRemainder(dividingBy: 2 * .pi))
            drive("truck", t, 10, -4.3, 4.3); drive("red", t + 6, 14, 4.3, -4.3)
            let u = ((t + 2) / 9).truncatingRemainder(dividingBy: 1)
            weed.simdPosition = SIMD3(Float(-4.4 + 8.8 * u), Float(0.24 + abs(sin(t * 2.4)) * 0.45), Float(4 + sin(t * 0.5) * 0.3))
            weed.simdScale = SIMD3(repeating: Float(max(0.001, smoothstep(min(u, 1 - u), 0, 0.05))))
            weed.simdEulerAngles.z = Float(-(t * 4).truncatingRemainder(dividingBy: 2 * .pi))
        }
    }

    /// Drives something along the road in a loop, popping in and out at the slab's edges.
    private func drive(_ name: String, _ t: Double, _ period: Double, _ from: Double, _ to: Double, alongZ: Bool = false) {
        guard let n = parts[name] else { return }
        let u = (t / period).truncatingRemainder(dividingBy: 1), at = Float(lerp(from, to, u))
        if alongZ { n.simdPosition.z = at } else { n.simdPosition.x = at }
        n.simdScale = SIMD3(repeating: Float(max(0.001, smoothstep(min(u, 1 - u), 0, 0.05))))
    }

    /// The same waves as the water shader, so boats ride them.
    private func swell(_ x: Double, _ z: Double, _ t: Double, _ a: Double) -> Double {
        a * (sin(x * 1.1 + t * 1.5) * 0.5 + sin(z * 1.5 - t * 1.2 + x * 0.6) * 0.5 + sin((x + z) * 2.6 + t * 2.3) * 0.22)
    }

    // MARK: Extra props

    private func plain(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = color
        m.emission.contents = color.withAlphaComponent(1)
        m.emission.intensity = 0.35
        return m
    }

    private func addSmoke(_ at: SIMD3<Double>) {
        smokeAt = at
        for _ in 0..<5 {
            let ball = SCNSphere(radius: 1)
            ball.segmentCount = 16
            ball.materials = [plain(.white)]
            let n = SCNNode(geometry: ball)
            n.castsShadow = false
            body.addChildNode(n)
            puffs.append(n)
        }
    }

    private func smoke(_ t: Double, _ wind: Double) {
        for (i, n) in puffs.enumerated() {
            let u = (t * 0.22 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
            n.simdPosition = SIMD3<Float>(smokeAt + SIMD3(u * wind * 2.4 + sin(t + Double(i) * 2) * 0.06, u * 1.5, -u * wind))
            n.simdScale = SIMD3(repeating: Float(0.07 + u * 0.2))
            n.opacity = 0.75 * (1 - u) * min(1, u * 8)
        }
    }

    private func addSea() {
        let m = Materials.water(), grid = Self.grid(9.6, cells: 48)
        grid.materials = [m]
        let water = SCNNode(geometry: grid)
        water.simdPosition.y = 0.5
        water.castsShadow = false
        water.renderingOrder = 5
        let sides = SCNNode(geometry: SCNBox(width: 9.58, height: 0.55, length: 9.58, chamferRadius: 0))
        let blue = plain(UIColor(hex: "#1f9fb3"))
        blue.transparency = 0.6
        sides.geometry?.materials = [blue]
        sides.simdPosition.y = 0.2
        sides.castsShadow = false
        sides.renderingOrder = 4
        body.addChildNode(sides)
        body.addChildNode(water)
        sea = m
        materials.append(m)
    }

    /// A flat grid in x and z, which the water shader moves up and down.
    private static func grid(_ size: Float, cells n: Int) -> SCNGeometry {
        var points: [SCNVector3] = [], normals: [SCNVector3] = [], index: [Int32] = []
        for z in 0...n { for x in 0...n {
            points.append(SCNVector3((Float(x) / Float(n) - 0.5) * size, 0, (Float(z) / Float(n) - 0.5) * size))
            normals.append(SCNVector3(0, 1, 0))
        } }
        for z in 0..<n { for x in 0..<n {
            let a = Int32(z * (n + 1) + x), b = a + Int32(n + 1)
            index += [a, b, a + 1, a + 1, b, b + 1]
        } }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)], elements: [SCNGeometryElement(indices: index, primitiveType: .triangles)])
    }

    private func addBeam() {
        let fade = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 128)).image { c in
            let colors = [UIColor(red: 1, green: 0.92, blue: 0.62, alpha: 0.5).cgColor, UIColor(red: 1, green: 0.92, blue: 0.62, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
            }
        }
        for side in [1.0, -1.0] {
            let cone = SCNCone(topRadius: 0.02, bottomRadius: 0.95, height: 7), m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = fade
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            let clear = SCNMaterial()
            clear.transparency = 0
            clear.writesToDepthBuffer = false
            cone.materials = [m, clear, clear]
            let n = SCNNode(geometry: cone)
            n.simdEulerAngles.z = Float(side * .pi / 2)
            n.simdPosition.x = Float(side * 3.5)
            n.castsShadow = false
            n.renderingOrder = 15
            beam.addChildNode(n)
        }
        beam.simdPosition = SIMD3(-0.4, 6.02, -2.2)
        body.addChildNode(beam)
    }

    private func addGulls() {
        let m = plain(.white)
        for _ in 0..<4 {
            let bird = SCNNode()
            for side: Float in [1, -1] {
                let joint = SCNNode(), wing = SCNNode(geometry: SCNBox(width: 0.34, height: 0.025, length: 0.12, chamferRadius: 0))
                wing.geometry?.materials = [m]
                wing.simdPosition.x = side * 0.17
                joint.addChildNode(wing)
                bird.addChildNode(joint)
            }
            body.addChildNode(bird)
            gulls.append(bird)
        }
    }

    private func addWeed() {
        let ball = SCNSphere(radius: 0.24), m = plain(UIColor(hex: "#a37a45"))
        ball.isGeodesic = true
        ball.segmentCount = 6
        m.fillMode = .lines
        ball.materials = [m]
        weed.geometry = ball
        body.addChildNode(weed)
    }
}
