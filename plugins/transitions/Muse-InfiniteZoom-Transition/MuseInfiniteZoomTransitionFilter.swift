// Muse Infinite Zoom Transition — FxPlug 4 插件（转场）
// 风格：无限缩放
// A 素材不断推近、B 素材由大推到正常，两段在缩放中衔接的无限缩放转场。
//
// 使用方式（详见包根目录 README.md）：
//   1. 在 Xcode 里用 FxPlug 4 模板新建一个 FxBrightness 工程，确认能编译运行；
//   2. 把本文件夹的 .swift / .metal 文件和 Shared/ 下的两个 .swift 文件
//      加入该工程的 XPC Service target，把 Info.plist 里的 ProPlug* 两段
//      键合并进模板生成的 Info.plist；
//   3. Build & Run wrapper app，在 Motion / Final Cut Pro 里测试。
//
// FxPlug 类型（FxTileableEffect、FxImageTile、FxRect 等）经
// Bridging-Header.h 引入 <FxPlug/FxPlugSDK.h> 获得，本文件不 import FxPlug。
// API 签名依据 Apple 官方文档（Building an FxPlug plug-in manually /
// Adding parameters to plug-ins / Using FxPlug APIs）。
//
// ADAPTER（适配点，需在 Mac 上对照模板工程确认，见 README 第 3 步）：
//   A. metalTexture(for:) —— FxImageTile 取 MTLTexture 的写法；
//   B. destinationImageRect —— FxImageTile 取整幅图矩形的写法；
//   C. 仅转场：transitionProgress(from:at:) —— 转场进度建议改接
//      FxTimingAPI_v4（SDK 头文件里的转场计时 API），目前用“进度”滑杆值，
//      可在检查器里对它打关键帧 0 -> 1。
// 除这三处单行/单函数外，本文件不依赖任何未查证的 API。

import Foundation
import CoreMedia
import Metal

@objc(MuseInfiniteZoomTransitionFilter) class MuseInfiniteZoomTransitionFilter: NSObject, FxTileableEffect {

    let _apiManager: PROAPIAccessing!

    required init?(apiManager: PROAPIAccessing) {
        _apiManager = apiManager
    }

    private lazy var renderer: MetalRenderer? =
        MetalRenderer(kernelFunctionName: "museInfiniteZoomTransition")

    static var defaultParams: MuseParams {
        MuseParams(p1: 0.5, p2: 0.7, p3: 1.2, p4: 2.0,
                   time: 0, progress: 0.5, width: 1920, height: 1080)
    }

    // MARK: - 属性

    func properties(_ properties: AutoreleasingUnsafeMutablePointer<NSDictionary>?) throws {
        let swiftProps = [
            kFxPropertyKey_MayRemapTime: NSNumber(booleanLiteral: false),
            kFxPropertyKey_PixelTransformSupport: NSNumber(value: kFxPixelTransform_Full),
            kFxPropertyKey_VariesWhenParamsAreStatic: NSNumber(booleanLiteral: true),
            kFxPropertyKey_ChangesOutputSize: NSNumber(booleanLiteral: false),
            // 本插件按整幅图渲染（不分块），避免错位 / 模糊采样跨块出错。
            kFxPropertyKey_NeedsFullBuffer: NSNumber(booleanLiteral: true)
        ]
        properties?.pointee = NSDictionary(dictionary: swiftProps)
    }

    // MARK: - 参数（显示在 FCP / Motion 检查器里）

    func addParameters() throws {
        let paramAPI = _apiManager!.api(for: FxParameterCreationAPI_v5.self) as! FxParameterCreationAPI_v5
        paramAPI.addFloatSlider(withName: "进度", parameterID: 1, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: FxParameterFlags(kFxParameterFlag_DEFAULT))
        paramAPI.addFloatSlider(withName: "强度", parameterID: 2, defaultValue: 0.7, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: FxParameterFlags(kFxParameterFlag_DEFAULT))
        paramAPI.addFloatSlider(withName: "缩放速度", parameterID: 3, defaultValue: 1.2, parameterMin: 0.0, parameterMax: 3.0, sliderMin: 0.0, sliderMax: 3.0, delta: 0.05, parameterFlags: FxParameterFlags(kFxParameterFlag_DEFAULT))
        paramAPI.addFloatSlider(withName: "循环次数", parameterID: 4, defaultValue: 2.0, parameterMin: 1.0, parameterMax: 5.0, sliderMin: 1.0, sliderMax: 5.0, delta: 0.5, parameterFlags: FxParameterFlags(kFxParameterFlag_DEFAULT))
    }

    func parameterChanged(_ paramID: UInt32, at time: CMTime) {
        // 本插件的参数之间没有联动关系，无需处理。
    }

    // MARK: - 插件状态（每帧把参数值传给渲染器）

    func pluginState(_ pluginState: AutoreleasingUnsafeMutablePointer<NSData>?,
                     at renderTime: CMTime, quality qualityLevel: UInt) throws {
        let paramAPI = _apiManager!.api(for: FxParameterRetrievalAPI_v6.self) as! FxParameterRetrievalAPI_v6
        var v1 = 0.0
        var v2 = 0.0
        var v3 = 0.0
        var v4 = 0.0
        paramAPI.getFloatValue(&v1, fromParameter: 1, at: renderTime)
        paramAPI.getFloatValue(&v2, fromParameter: 2, at: renderTime)
        paramAPI.getFloatValue(&v3, fromParameter: 3, at: renderTime)
        paramAPI.getFloatValue(&v4, fromParameter: 4, at: renderTime)
        let params = MuseParams(p1: Float(v1), p2: Float(v2), p3: Float(v3), p4: Float(v4),
                                time: Float(CMTimeGetSeconds(renderTime)),
                                progress: transitionProgress(from: v1, at: renderTime),
                                width: 0, height: 0)
        pluginState?.pointee = museParamsData(params) as NSData
    }

    // MARK: - 转场进度（ADAPTER C）

    /// 转场进度 0（A 素材）-> 1（B 素材）。
    /// 目前直接取“进度”滑杆的值：在 Motion / FCP 里对它打关键帧即可。
    /// 若想让它自动跟随转场播放，请在 Mac 上对照 FxPlug SDK 头文件里的
    /// FxTimingAPI_v4，把这里改成从 Timing API 读转场进度；只改这一个函数。
    private func transitionProgress(from sliderValue: Double, at renderTime: CMTime) -> Float {
        return Float(sliderValue)
    }

    // MARK: - 渲染

    func renderDestinationImage(_ destinationImage: FxImageTile,
                                sourceImages: [FxImageTile],
                                pluginState: Data?, at renderTime: CMTime) {
        guard sourceImages.count >= 2 else { return }
        guard let outputTexture = metalTexture(for: destinationImage) else { return }
        var inputTextures: [MTLTexture] = []
        for tile in sourceImages {
            guard let texture = metalTexture(for: tile) else { return }
            inputTextures.append(texture)
        }
        var params = museParams(from: pluginState) ?? Self.defaultParams
        params.width = Float(outputTexture.width)
        params.height = Float(outputTexture.height)
        _ = renderer?.render(inputTextures: inputTextures,
                             outputTexture: outputTexture, params: params)
    }

    func sourceTileRect(_ sourceTileRect: UnsafeMutablePointer<FxRect>,
                        sourceImageIndex: UInt, sourceImages: [FxImageTile],
                        destinationTileRect: FxRect, destinationImage: FxImageTile,
                        pluginState: Data?, at renderTime: CMTime) {
        // 整幅图渲染：源图取图范围 = 目标图块范围。
        sourceTileRect.pointee = destinationTileRect
    }

    func destinationImageRect(_ destinationImageRect: UnsafeMutablePointer<FxRect>,
                              sourceImages: [FxImageTile], destinationImage: FxImageTile,
                              pluginState: Data?, at renderTime: CMTime) {
        // 输出尺寸 = 输入尺寸。
        // ADAPTER B：FxImageTile 取整幅图矩形的写法以 SDK 头文件为准，
        // 若 Xcode 提示 tileRect 不存在，换成模板工程里 destinationImageRect
        // 的那一行写法即可，其余代码不用改。
        destinationImageRect.pointee = sourceImages[0].tileRect
    }

    // MARK: - ADAPTER A：FxImageTile -> MTLTexture

    private func metalTexture(for tile: FxImageTile) -> MTLTexture? {
        // ADAPTER A：取纹理的写法以 FxBrightness 模板工程的渲染器为准。
        // 若 Xcode 提示 metalTexture 不存在，把这一行换成模板里的写法即可。
        return tile.metalTexture
    }
}
