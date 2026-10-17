import Metal
import MetalKit
import simd

private struct SceneVertex {
    var position: SIMD4<Float>
    var color: SIMD4<Float>
}

enum SceneRendererError: Error, CustomStringConvertible {
    case noDevice
    case commandQueueFailed
    case offscreenTargetsFailed
    case missingShader(String)
    case renderPipelineFailed(String)
    case depthStateFailed

    var description: String {
        switch self {
        case .noDevice: return "No Metal device available."
        case .commandQueueFailed: return "Could not create Metal command queue."
        case .offscreenTargetsFailed: return "Could not create 512×288 offscreen targets."
        case .missingShader(let name): return "Missing Metal function: \(name)"
        case .renderPipelineFailed(let reason): return "Render pipeline failed: \(reason)"
        case .depthStateFailed: return "Could not create depth state."
        }
    }
}

final class SceneRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let offscreen: OffscreenTargets
    private let computePass: ComputePass
    private let scenePipeline: MTLRenderPipelineState
    private let displayPipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let vertexBuffer: MTLBuffer
    private let sampler: MTLSamplerState
    private var frameCount = 0
    private var lastGate2Result = false

    init(view: MTKView) throws {
        guard let device = view.device ?? MTLCreateSystemDefaultDevice() else {
            throw SceneRendererError.noDevice
        }
        self.device = device
        guard let queue = device.makeCommandQueue() else { throw SceneRendererError.commandQueueFailed }
        commandQueue = queue
        guard let targets = OffscreenTargets(device: device) else { throw SceneRendererError.offscreenTargetsFailed }
        offscreen = targets
        computePass = try ComputePass(device: device)

        guard let library = device.makeDefaultLibrary() else {
            throw SceneRendererError.missingShader("default library")
        }
        func function(_ name: String) throws -> MTLFunction {
            guard let result = library.makeFunction(name: name) else { throw SceneRendererError.missingShader(name) }
            return result
        }

        let sceneDescriptor = MTLRenderPipelineDescriptor()
        sceneDescriptor.label = "Gate1.OffscreenScenePipeline"
        sceneDescriptor.vertexFunction = try function("vertex_scene")
        sceneDescriptor.fragmentFunction = try function("fragment_scene")
        sceneDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
        sceneDescriptor.depthAttachmentPixelFormat = .depth32Float
        do {
            scenePipeline = try device.makeRenderPipelineState(descriptor: sceneDescriptor)
        } catch { throw SceneRendererError.renderPipelineFailed(error.localizedDescription) }

        let displayDescriptor = MTLRenderPipelineDescriptor()
        displayDescriptor.label = "Gate2.PreviewPipeline"
        displayDescriptor.vertexFunction = try function("vertex_display")
        displayDescriptor.fragmentFunction = try function("fragment_display")
        displayDescriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
        do {
            displayPipeline = try device.makeRenderPipelineState(descriptor: displayDescriptor)
        } catch { throw SceneRendererError.renderPipelineFailed(error.localizedDescription) }

        let depthDescriptor = MTLDepthStencilDescriptor()
        depthDescriptor.depthCompareFunction = .lessEqual
        depthDescriptor.isDepthWriteEnabled = true
        guard let depth = device.makeDepthStencilState(descriptor: depthDescriptor) else {
            throw SceneRendererError.depthStateFailed
        }
        depthState = depth

        let vertices: [SceneVertex] = [
            .init(position: [-0.85, -0.72, 0.4, 1], color: [0.95, 0.24, 0.18, 1]),
            .init(position: [ 0.00,  0.82, 0.4, 1], color: [0.20, 0.85, 0.50, 1]),
            .init(position: [ 0.85, -0.72, 0.4, 1], color: [0.18, 0.45, 0.98, 1])
        ]
        guard let vb = device.makeBuffer(bytes: vertices,
                                         length: MemoryLayout<SceneVertex>.stride * vertices.count,
                                         options: .storageModeShared) else {
            throw SceneRendererError.commandQueueFailed
        }
        vertexBuffer = vb

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            throw SceneRendererError.commandQueueFailed
        }
        self.sampler = sampler
        super.init()
        view.device = device
        view.drawableSize = CGSize(width: max(1, view.bounds.width * view.contentScaleFactor),
                                   height: max(1, view.bounds.height * view.contentScaleFactor))
        print("Gate 1 PASS: 512×288 private color/depth targets created.")
        print("Gate 2 PASS (setup only): compute and validation pipelines created.")
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            print("Gate 2 FAIL: drawable or command buffer unavailable.")
            return
        }

        guard let renderEncoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: offscreen.makeRenderPassDescriptor()
        ) else {
            print("Gate 1 FAIL: offscreen render encoder creation failed.")
            return
        }
        renderEncoder.label = "Gate1.OffscreenRender"
        renderEncoder.setRenderPipelineState(scenePipeline)
        renderEncoder.setDepthStencilState(depthState)
        renderEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        renderEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        renderEncoder.endEncoding()

        do {
            try computePass.encode(commandBuffer: commandBuffer, inputColor: offscreen.colorTexture)
        } catch {
            print("Gate 2 FAIL: compute encoding failed: \(error)")
            return
        }

        if let previewPass = view.currentRenderPassDescriptor,
           let previewEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: previewPass) {
            previewEncoder.label = "Gate2.ProcessedPreview"
            previewEncoder.setRenderPipelineState(displayPipeline)
            previewEncoder.setFragmentTexture(computePass.outputTexture, index: 0)
            previewEncoder.setFragmentSamplerState(sampler, index: 0)
            previewEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            previewEncoder.endEncoding()
        } else {
            print("Gate 2 FAIL: preview render encoder creation failed.")
            return
        }

        commandBuffer.addCompletedHandler { [weak self] buffer in
            guard let self else { return }
            guard buffer.status == .completed, buffer.error == nil else {
                print("Gate 2 FAIL: command buffer: \(String(describing: buffer.error))")
                return
            }
            let passed = self.computePass.validationPassed()
            self.lastGate2Result = passed
            self.frameCount += 1
            if self.frameCount == 1 || self.frameCount % 120 == 0 {
                print("Gate 2 \(passed ? "PASS" : "FAIL"): GPU command buffer completed; deterministic sample validation \(passed ? "passed" : "failed"). Frame \(self.frameCount).")
            }
        }
        commandBuffer.commit()
        drawable.present()
    }
}
