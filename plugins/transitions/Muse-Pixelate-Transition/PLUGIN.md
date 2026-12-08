# Muse Pixelate Transition

- 类型：转场（2 个输入：A 出场 / B 入场）
- 风格：像素方块
- 说明：方块按随机阈值依次翻到 B 素材的马赛克翻块转场。
- 适用分辨率：任意（含 1920x1080），着色器用归一化 uv，与分辨率无关。
- 默认转场时长：1 秒（在 FCP 时间线 / Motion 模板里设置，见根目录 README）。

## 参数（FCP / Motion 检查器）

| ID | 参数 | 默认值 | 范围 |
|----|------|--------|------|
| 1 | 进度 | 0.5 | 0.0–1.0 |
| 2 | 强度 | 0.7 | 0.0–1.0 |
| 3 | 像素大小 | 20.0 | 2.0–64.0 |
| 4 | 方块大小 | 0.5 | 0.0–1.0 |

## 本文件夹

| 文件 | 说明 |
|------|------|
| `MusePixelateTransitionFilter.swift` | 插件类：参数、状态、渲染入口 |
| `musePixelateTransition.metal` | Metal 计算核函数 |
| `Info.plist` | XPC Service 的 FxPlug 配置（需与模板生成的 plist 合并对照） |
| `main.swift` | XPC Service 入口 |
| `Bridging-Header.h` | 引入 FxPlugSDK.h |
| `large.png` / `small.png` | 占位缩略图（非真实渲染预览） |

共用文件在包根目录 `Shared/`：`MetalRenderer.swift`、`MusePluginState.swift`，
编译时也要加入同一个 XPC Service target。
