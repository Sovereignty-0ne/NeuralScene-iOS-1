import Metal

enum ComputePassError: Error, CustomStringConvertible {
    case textureCreationFailed
    case validationBufferCreationFailed
    case shaderFunctionMissing(String)
    case pipelineCreationFailed(String, String)
    case encoderCreationFailed(String)
    case invalidInputDimensions

    var description: String {
        switch self {
        case .textureCreationFailed: return "Could not create processed output texture."
        case .validationBufferCreationFailed: return "Could not create Gate 2 validation buffer."
        case .shaderFunctionMissing(let name): return "Metal function '\(name)' was not found in the default library."
        case .pipelineCreationFailed(let name, let reason): return "Pipeline '\(name)' failed: \(reason)"
        case .encoderCreationFailed(let name): return "Could not create \(name) encoder."
        case .invalidInputDimensions: return "Gate 2 input dimensions do not match the 512×288 output."
        }
    }
}

final class ComputePass {
    private let processPipeline: MTLComputePipelineState
    private let validatePipeline: MTLComputePipelineState
    private let processedColor: MTLTexture
    private let validationBuffer: MTLBuffer

    var outputTexture: MTLTexture { processedColor }

    init(device: MTLDevice, width: Int = 512, height: Int = 288) throws {
        guard width > 0, height > 0 else { throw ComputePassError.invalidInputDimensions }

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        guard let output = device.makeTexture(descriptor: desc) else {
            throw ComputePassError.textureCreationFailed
        }
        output.label = "Gate2.ProcessedColor.512x288"
        processedColor = output

        guard let buffer = device.makeBuffer(
            length: MemoryLayout<UInt32>.stride,
            options: .storageModeShared
        ) else {
            throw ComputePassError.validationBufferCreationFailed
        }
        buffer.label = "Gate2.ValidationResult"
        buffer.contents().assumingMemoryBound(to: UInt32.self).pointee = 0
        validationBuffer = buffer

        guard let library = device.makeDefaultLibrary() else {
            throw ComputePassError.shaderFunctionMissing("default library")
        }
        guard let processFunction = library.makeFunction(name: "color_process") else {
            throw ComputePassError.shaderFunctionMissing("color_process")
        }
        guard let validateFunction = library.makeFunction(name: "validate_color_process") else {
            throw ComputePassError.shaderFunctionMissing("validate_color_process")
        }

        do {
            processPipeline = try device.makeComputePipelineState(function: processFunction)
        } catch {
            throw ComputePassError.pipelineCreationFailed("color_process", error.localizedDescription)
        }
        do {
            validatePipeline = try device.makeComputePipelineState(function: validateFunction)
        } catch {
            throw ComputePassError.pipelineCreationFailed("validate_color_process", error.localizedDescription)
        }
    }

    /// Encodes processing and a GPU-side sample validation. Call after the render encoder ends,
    /// on the same command buffer and before commit().
    func encode(commandBuffer: MTLCommandBuffer, inputColor: MTLTexture) throws {
        guard inputColor.width == processedColor.width,
              inputColor.height == processedColor.height else {
            throw ComputePassError.invalidInputDimensions
        }

        guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
            throw ComputePassError.encoderCreationFailed("color_process")
        }
        encoder.label = "Gate2.DeterministicColorProcess"
        encoder.setComputePipelineState(processPipeline)
        encoder.setTexture(inputColor, index: 0)
        encoder.setTexture(processedColor, index: 1)
        let tw = processPipeline.threadExecutionWidth
        let th = max(1, processPipeline.maxTotalThreadsPerThreadgroup / tw)
        encoder.dispatchThreads(
            MTLSize(width: processedColor.width, height: processedColor.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tw, height: th, depth: 1)
        )
        encoder.endEncoding()

        guard let validationEncoder = commandBuffer.makeComputeCommandEncoder() else {
            throw ComputePassError.encoderCreationFailed("validate_color_process")
        }
        validationEncoder.label = "Gate2.ValidateProcessedPixel"
        validationEncoder.setComputePipelineState(validatePipeline)
        validationEncoder.setTexture(inputColor, index: 0)
        validationEncoder.setTexture(processedColor, index: 1)
        validationEncoder.setBuffer(validationBuffer, offset: 0, index: 0)
        validationEncoder.dispatchThreads(
            MTLSize(width: 1, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1)
        )
        validationEncoder.endEncoding()
    }

    /// Read only after commandBuffer.status == .completed.
    func validationPassed() -> Bool {
        validationBuffer.contents().assumingMemoryBound(to: UInt32.self).pointee == 1
    }
}
