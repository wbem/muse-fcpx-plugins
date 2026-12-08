// MusePluginState.swift — 20 个 Muse 插件共用的参数状态结构。
//
// 与每个 .metal 文件里的 MuseParams 结构体字段顺序必须一致：
//   p1, p2, p3, p4, time, progress, width, height（均为 Float，共 32 字节）。
// p1..p4 的含义由各插件自己定义（见各插件 PLUGIN.md 的参数表）；
// time 为当前渲染时间的秒数，progress 仅转场使用（特效为 0）。

import Foundation

struct MuseParams {
    var p1: Float
    var p2: Float
    var p3: Float
    var p4: Float
    var time: Float
    var progress: Float
    var width: Float
    var height: Float
}

/// 从 host 传来的 pluginState 数据里解出参数；数据缺失/过短时返回 nil。
func museParams(from data: Data?) -> MuseParams? {
    guard let data = data, data.count >= MemoryLayout<MuseParams>.size else { return nil }
    return data.withUnsafeBytes { $0.load(as: MuseParams.self) }
}

/// 把参数编码成 host 需要的 pluginState 数据。
func museParamsData(_ params: MuseParams) -> Data {
    var p = params
    return withUnsafeBytes(of: &p) { Data($0) }
}
