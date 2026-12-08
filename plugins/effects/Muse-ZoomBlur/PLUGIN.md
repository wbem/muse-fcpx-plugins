# Muse Zoom Blur

- 类型：特效（1 个输入）
- 风格：模糊缩放
- 说明：以可调中心为原点的径向缩放模糊，可做速度感 / 聚焦感。
- 适用分辨率：任意（含 1920x1080），着色器用归一化 uv，与分辨率无关。
- 默认转场时长：1 秒（在 FCP 时间线 / Motion 模板里设置，见根目录 README）。

## 参数（FCP / Motion 检查器）

| ID | 参数 | 默认值 | 范围 |
|----|------|--------|------|
| 1 | 强度 | 0.6 | 0.0–1.0 |
| 2 | 模糊半径 | 8.0 | 0.0–30.0 |
| 3 | 中心 X | 0.5 | 0.0–1.0 |
| 4 | 中心 Y | 0.5 | 0.0–1.0 |

## 本文件夹

| 文件 | 说明 |
|------|------|
| `MuseZoomBlurFilter.swift` | 插件类：参数、状态、渲染入口 |
| `museZoomBlur.metal` | Metal 计算核函数 |
| `Info.plist` | XPC Service 的 FxPlug 配置（需与模板生成的 plist 合并对照） |
| `main.swift` | XPC Service 入口 |
| `Bridging-Header.h` | 引入 FxPlugSDK.h |
| `large.png` / `small.png` | 占位缩略图（非真实渲染预览） |

共用文件在包根目录 `Shared/`：`MetalRenderer.swift`、`MusePluginState.swift`，
编译时也要加入同一个 XPC Service target。
