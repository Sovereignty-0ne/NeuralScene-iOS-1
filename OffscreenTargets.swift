import Metal

struct OffscreenTargets {
    let colorTexture: MTLTexture
    let depthTexture: MTLTexture
    let width: Int
    let height: Int

    init?(device: MTLDevice, width: Int = 512, height: Int = 288) {
        guard width > 0, height > 0 else { return nil }
        self.width = width
        self.height = height

        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm_srgb,
            width: width,
            height: height,
            mipmapped: false
        )
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .private

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: width,
            height: height,
            mipmapped: false
        )
        depthDesc.usage = [.renderTarget]
        depthDesc.storageMode = .private

        guard let color = device.makeTexture(descriptor: colorDesc),
              let depth = device.makeTexture(descriptor: depthDesc) else {
            return nil
        }
        color.label = "Gate1.OffscreenColor.512x288"
        depth.label = "Gate1.OffscreenDepth.512x288"
        colorTexture = color
        depthTexture = depth
    }

    func makeRenderPassDescriptor() -> MTLRenderPassDescriptor {
        let desc = MTLRenderPassDescriptor()
        desc.colorAttachments[0].texture = colorTexture
        desc.colorAttachments[0].loadAction = .clear
        desc.colorAttachments[0].storeAction = .store
        desc.colorAttachments[0].clearColor = MTLClearColor(
            red: 0.05, green: 0.05, blue: 0.08, alpha: 1
        )
        desc.depthAttachment.texture = depthTexture
        desc.depthAttachment.loadAction = .clear
        desc.depthAttachment.storeAction = .store
        desc.depthAttachment.clearDepth = 1
        return desc
    }
}
