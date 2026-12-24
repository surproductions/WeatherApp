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
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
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
        v.rendersContinuously = isActive
        v.isPlaying = isActive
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
        private(set) var scenery: Scenery?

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

        func show(_ s: Scenery, in view: SCNView) {
            let d = Diorama(s)
            scenery = s
            lock.withLock { diorama = d; now = nil; needsFrame = true }
            view.scene = d.scene
            view.pointOfView = d.camera
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let dx = g.translation(in: g.view).x
            g.setTranslation(.zero, in: g.view)
            lock.withLock {
                held = g.state == .began || g.state == .changed
                if held { spin = dx * 0.009; yaw += spin }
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

    func picture(_ scenery: Scenery, _ state: SceneState, size: CGSize) -> UIImage {
        let world = worlds[scenery] ?? Diorama(scenery)
        worlds[scenery] = world
        world.frame(size: size, top: 0, bottom: 0, zoom: 0.94)
        world.update(state, time: 104, yaw: 0.1, still: true)
        renderer.scene = world.scene
        renderer.pointOfView = world.camera
        renderer.autoenablesDefaultLighting = false
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }
}
