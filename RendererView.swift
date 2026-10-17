import SwiftUI
import MetalKit

struct RendererView: UIViewRepresentable {
    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .depth32Float
        view.framebufferOnly = false
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.03, alpha: 1)
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var renderer: SceneRenderer?
        func attach(to view: MTKView) {
            do {
                let renderer = try SceneRenderer(view: view)
                self.renderer = renderer
                view.delegate = renderer
            } catch {
                print("NeuralScene initialization FAIL: \(error)")
            }
        }
    }
}
