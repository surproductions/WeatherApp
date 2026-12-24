import SceneKit
import SwiftUI

/// A live diorama. Drag sideways to turn it.
struct DioramaView: UIViewRepresentable {
    var scenery: Scenery
    var state: SceneState
    /// Points kept free for text above and controls below.
    var top: Double
    var bottom: Double
    var isActive = true
    @Environment(\.accessibilityReduceMotion) private var still

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> StageView {
        let v = StageView()
        v.backgroundColor = .clear
        v.isOpaque = false
        #if targetEnvironment(simulator)
        // simulators without a graphics chip can't keep up, and starve the rest of the app
        v.antialiasingMode = .none
        v.preferredFramesPerSecond = 5
        #else
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        #endif
        v.autoenablesDefaultLighting = false
        v.delegate = context.coordinator
        v.onLayout = { [weak c = context.coordinator] in c?.resize($0) }
        v.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan)))
        return v
    }

    func updateUIView(_ v: StageView, context: Context) {
        let c = context.coordinator
        c.set(goal: state, still: still, top: top, bottom: bottom)
        if c.scenery != scenery {
            c.show(scenery, in: v)
        }
        c.resize(v.bounds.size)
        c.setActive(isActive, in: v)
    }

    final class StageView: SCNView {
        var onLayout: ((CGSize) -> Void)?
        override func layoutSubviews() {
            super.layoutSubviews()
            onLayout?(bounds.size)
        }
    }

    /// SceneKit calls back on its render thread, so everything it shares with the interface is behind a lock.
    final class Coordinator: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var diorama: Diorama?
        private var now: SceneState?, goal = SceneState()
        private var still = false, held = false
        private var yaw = 0.0, spin = 0.0, last = 0.0
        private var size = CGSize.zero, insets = (top: 0.0, bottom: 0.0), needsFrame = true
        /// Only touched on the main thread.
        private(set) var scenery: Scenery?
        private var active = false
        private static let workshop = DispatchQueue(label: "diorama-workshop", qos: .userInitiated)

        func set(goal: SceneState, still: Bool, top: Double, bottom: Double) {
            lock.withLock {
                self.goal = goal
                self.still = still
                if insets != (top, bottom) { insets = (top, bottom); needsFrame = true }
            }
        }

        func resize(_ s: CGSize) {
            lock.withLock { if size != s { size = s; needsFrame = true } }
        }

        /// Builds the world and compiles its shaders in the background, then fades it in.
        /// The text on screen never waits for it.
        func show(_ s: Scenery, in view: SCNView) {
            scenery = s
            Self.workshop.async { [weak self, weak view] in
                guard let self else { return }
                let d = Diorama(s)
                let (state, size, insets) = self.lock.withLock { (self.goal, self.size, self.insets) }
                d.frame(size: size, top: insets.top, bottom: insets.bottom)
                d.update(state, time: 0, yaw: 0)
                Trace.mark("world built")
                DispatchQueue.main.async {
                    guard let view, self.scenery == s else { return }
                    view.prepare([d.scene]) { _ in
                        DispatchQueue.main.async { self.reveal(d, s, in: view) }
                    }
                }
            }
        }

        private func reveal(_ d: Diorama, _ s: Scenery, in view: SCNView) {
            guard scenery == s else { return } // another one was picked meanwhile
            Trace.mark("world shown")
            lock.withLock { diorama = d; now = nil; needsFrame = true }
            view.alpha = 0
            view.scene = d.scene
            view.pointOfView = d.camera
            play(view)
            UIView.animate(withDuration: 0.35) { view.alpha = 1 }
        }

        func setActive(_ on: Bool, in view: SCNView) {
            guard active != on else { return }
            active = on
            play(view)
        }

        private func play(_ view: SCNView) {
            let on = active && view.scene != nil
            view.rendersContinuously = on
            view.isPlaying = on
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let dx = g.translation(in: g.view).x, speed = g.velocity(in: g.view).x
            g.setTranslation(.zero, in: g.view)
            lock.withLock {
                held = g.state == .began || g.state == .changed
                yaw += dx * 0.009
                // keeps turning after a flick, but not after a drag that had come to rest
                spin = g.state == .ended ? clamp(speed / 60 * 0.009, -0.2, 0.2) : 0
            }
        }

        func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
            lock.withLock {
                guard let diorama else { return }
                let dt = clamp(time - last, 0, 0.1)
                last = time
                if needsFrame { diorama.frame(size: size, top: insets.top, bottom: insets.bottom); needsFrame = false }
                var s = now ?? goal
                s.approach(goal, still ? 1 : 1 - exp(-dt * 7))
                now = s
                if !held { spin *= exp(-dt * 3); yaw += spin * dt * 60 }
                diorama.update(s, time: still ? 4 : time, yaw: yaw, still: still)
            }
        }
    }
}

/// Draws small still pictures of dioramas for the Places list.
actor Snapshots {
    static let shared = Snapshots()
    private let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice())
    private var worlds: [Scenery: Diorama] = [:]

    func picture(_ scenery: Scenery, _ state: SceneState, size: CGSize) async -> UIImage? {
        let world = worlds[scenery] ?? Diorama(scenery, isPicture: true)
        worlds[scenery] = world
        world.frame(size: size, top: 0, bottom: 0, zoom: 0.94)
        world.update(state, time: 104, yaw: 0.1, still: true)
        SCNTransaction.flush()
        // SceneKit can hand back an empty picture while shaders are still compiling, so look before using it
        for attempt in 0..<8 {
            renderer.scene = world.scene
            renderer.pointOfView = world.camera
            renderer.autoenablesDefaultLighting = false
            _ = renderer.prepare(world.scene, shouldAbortBlock: nil)
            let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
            if Self.hasContent(image) { return image }
            Trace.mark("blank picture of \(scenery.rawValue), attempt \(attempt + 1)")
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return nil }
            // another place may have used the same world during the pause
            world.frame(size: size, top: 0, bottom: 0, zoom: 0.94)
            world.update(state, time: 104, yaw: 0.1, still: true)
            SCNTransaction.flush()
        }
        return nil
    }

    private static func hasContent(_ image: UIImage) -> Bool {
        guard let picture = image.cgImage else { return false }
        var pixels = [UInt8](repeating: 0, count: 16 * 16 * 4)
        return pixels.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(picture, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            return stride(from: 3, to: raw.count, by: 4).filter { raw[$0] > 200 }.count > 25
        }
    }
}
