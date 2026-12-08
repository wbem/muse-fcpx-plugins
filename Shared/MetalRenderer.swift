// MetalRenderer.swift — 20 个 Muse 插件共用的 Metal 计算渲染器。
//
// 只用标准 Metal API：MTLCreateSystemDefaultDevice、defaultLibrary、
// 计算管线、MTLTexture。核函数名由各插件在初始化时传入
//（例如 "museGlitch"），对应各插件 .metal 文件里的 kernel 函数。
// 输入纹理按顺序对应核函数的 [[texture(0)]], [[texture(1)]]…，
// 输出纹理是最后一个；参数经 [[buffer(0)]] 传入。

import Foundation
import Metal

final class MetalRenderer {

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLComputePipelineState

    init?(kernelFunctionName: String) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary(),
              let function = library.makeFunction(name: kernelFunctionName),
              let pipeline = try? device.makeComputePipelineState(function: function) else {
            return nil
        }
        self.device = device
        self.commandQueue = queue
        self.pipelineState = pipeline
    }

    /// 渲染一帧。inputTextures：特效 1 张， 转场 2 张（A 出场 / B 入场）。
    @discardableResult
    func render(inputTextures: [MTLTexture], outputTexture: MTLTexture,
                params: MuseParams) -> Bool {
        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            return false
        }
        encoder.setComputePipelineState(pipelineState)
        for (index, texture) in inputTextures.enumerated() {
            encoder.setTexture(texture, index: index)
        }
        encoder.setTexture(outputTexture, index: inputTextures.count)
        var p = params
        encoder.setBytes(&p, length: MemoryLayout<MuseParams>.size, index: 0)
        let w = pipelineState.threadExecutionWidth
        let h = pipelineState.maxTotalThreadsPerThreadgroup / w
        let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
        let groups = MTLSize(width: (outputTexture.width + w - 1) / w,
                             height: (outputTexture.height + h - 1) / h,
                             depth: 1)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        return true
    }
}
