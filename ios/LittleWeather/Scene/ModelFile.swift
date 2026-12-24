import SceneKit

/// Loads the meshes written by scripts/export-models.js.
struct ModelFile: @unchecked Sendable {
    struct Light: Decodable { var position: [Float]; var color: String; var power: Double }
    private struct Mesh: Decodable { var vertices, vertexOffset, indices, indexOffset: Int }
    private struct Node: Decodable { var name: String; var position, rotation: [Float]; var mesh: Mesh?; var children: [Node] }
    private struct Header: Decodable { var height: Double; var lights: [Light]; var root: Node }

    let height: Double
    let lights: [Light]
    private let root: SCNNode

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: ModelFile] = [:]

    static func named(_ name: String) -> ModelFile {
        lock.withLock {
            if let hit = cache[name] { return hit }
            guard let url = Bundle.main.url(forResource: name, withExtension: "diorama"), let data = try? Data(contentsOf: url),
                  let model = try? ModelFile(data) else { fatalError("Missing or damaged model: \(name)") }
            cache[name] = model
            return model
        }
    }

    init(_ data: Data) throws {
        let length = data.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }
        let header = try JSONDecoder().decode(Header.self, from: data.subdata(in: 4..<4 + length))
        height = header.height
        lights = header.lights
        root = Self.build(header.root, data, 4 + length)
    }

    /// A fresh node tree that shares vertex data but draws with the given material.
    /// Worlds are built on several threads, and SceneKit objects can't be copied by two at once.
    func instance(_ material: SCNMaterial) -> SCNNode {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        let copy = root.clone()
        copy.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            geometry.materials = [material]
            node.geometry = geometry
        }
        return copy
    }

    private static func build(_ n: Node, _ data: Data, _ base: Int) -> SCNNode {
        let node = SCNNode()
        node.name = n.name
        node.simdPosition = SIMD3(n.position[0], n.position[1], n.position[2])
        node.simdOrientation = simd_quatf(ix: n.rotation[0], iy: n.rotation[1], iz: n.rotation[2], r: n.rotation[3])
        if let m = n.mesh { node.geometry = geometry(m, data, base) }
        n.children.forEach { node.addChildNode(build($0, data, base)) }
        return node
    }

    private static func geometry(_ m: Mesh, _ data: Data, _ base: Int) -> SCNGeometry {
        // unpacked per vertex: position 3, normal 3, then three texture coordinate pairs
        // carrying (red, green), (blue, snow), (glow red, glow green) and one more for (glow blue, -)
        let floats = 14
        var out = [Float](repeating: 0, count: m.vertices * floats)
        data.withUnsafeBytes { raw in
            for i in 0..<m.vertices {
                let p = base + m.vertexOffset + i * 28, o = i * floats
                for k in 0..<3 {
                    out[o + k] = raw.loadUnaligned(fromByteOffset: p + k * 4, as: Float.self)
                    out[o + 3 + k] = Float(raw.load(fromByteOffset: p + 12 + k, as: Int8.self)) / 127
                    let c = Float(raw.load(fromByteOffset: p + 16 + k, as: UInt8.self)) / 255
                    out[o + 6 + k] = c * c
                    out[o + 10 + k] = half(raw.loadUnaligned(fromByteOffset: p + 20 + k * 2, as: UInt16.self))
                }
                out[o + 9] = Float(raw.load(fromByteOffset: p + 15, as: UInt8.self)) / 255
            }
        }
        let vertices = out.withUnsafeBytes { Data($0) }
        func source(_ s: SCNGeometrySource.Semantic, _ count: Int, _ offset: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: vertices, semantic: s, vectorCount: m.vertices, usesFloatComponents: true, componentsPerVector: count,
                              bytesPerComponent: 4, dataOffset: offset * 4, dataStride: floats * 4)
        }
        let start = base + m.indexOffset
        let element = SCNGeometryElement(data: data.subdata(in: start..<start + m.indices * 4), primitiveType: .triangles, primitiveCount: m.indices / 3, bytesPerIndex: 4)
        return SCNGeometry(sources: [source(.vertex, 3, 0), source(.normal, 3, 3), source(.texcoord, 2, 6), source(.texcoord, 2, 8), source(.texcoord, 2, 10), source(.texcoord, 2, 12)], elements: [element])
    }

    /// Half to single precision, by hand because Float16 is missing on Intel simulators.
    private static func half(_ h: UInt16) -> Float {
        let e = Int(h >> 10) & 31, m = Float(h & 1023)
        return e == 0 ? m / 16_777_216 : (1 + m / 1024) * Float(sign: .plus, exponent: e - 15, significand: 1)
    }
}
