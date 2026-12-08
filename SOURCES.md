# 查证来源与决策记录（SOURCES.md）

本文件记录做这个仓库之前查到的事实、来源链接，以及每个关键决策的依据。
插件本身的查证记录见各插件包的 SOURCES.md（内容与第一套相同）。

## 1. 为什么是 FxPlug 4 源码，不是 .moef / .motr

- Motion 模板（`.moef` 特效 / `.motr` 转场）是 OZML 工程文件，一个能被
  FCP 加载的 `.motr` 需要约 14 种 factory 节点、场景图、通道/曲线模型、
  已发布参数 rig 等完整结构；公开资料里没有“保证能加载的最小骨架”，
  唯一可靠的路径是在 Motion 里验证母版模板再克隆改值——Linux 上没有
  Motion，无法验证。硬写模板属于造假文件，所以不做。
  来源：https://github.com/ismael-joffroy-chandoutis/agentic-cli-filmmaker/blob/HEAD/essays/2026-09-14-agent-editing-ranking-by-phase.md
  来源：https://github.com/vjeux/fcp-headless-transitions/commit/6d3dd7265c571a318226baff4792ca0112b5aced
- Apple 官方文档：FxPlug 4 模板工程自带预配置接口、源码和 Metal 渲染器，
  是一个调亮度的基础滤镜插件，“先让它跑起来，再改成你自己的插件”。
  来源：https://developer.apple.com/documentation/professional-video-applications/building-an-fxplug-plug-in-from-an-xcode-template
- 环境要求：Xcode 15+、FxPlug 4 SDK、Motion 5.6.4+、FCP 10.6.6+。
  来源：https://developer.apple.com/documentation/professional-video-applications/setting-up-for-fxplug-development
- FxPlug 4 为进程外（out-of-process）插件，用 XPC 与宿主通信，可用
  Metal / Core Graphics / Core Image 渲染。
  来源：https://developer.apple.com/documentation/professional-video-applications/fxplug
- FCP 里使用插件必须包在模板里（Motion 里可直接用插件）。
  来源：同上（Setting up for FxPlug development）。
- 社区参考：FidelityFuze 的 FxBrightness Swift 示例、Spectra（.cube LUT
  的 FxPlug 4 插件）。
  来源：https://fcp.cafe/developers/fxplug/ 、https://github.com/FidelityFuze/FxBrightness

## 2. GitHub Actions 免费与计费（2026 年 12 月查到的规则）

- 公开仓库：标准 GitHub-hosted runner 免费，不限分钟（较大 runner 除外）。
- 私有仓库：免费版每月 $12 额度的计算量（按 Linux 2 核 $0.006/分钟折算
  约 2,000 分钟），macOS 标准 runner $0.062/分钟，所以 $12 约 193 个
  macOS 分钟；Pro / Team 每月 $18，Enterprise Cloud 每月 $300。
- artifact 存储：免费版 500 MB，每个仓库缓存 10 GB。
- 价格以 GitHub 计费文档为准，2026 年 1 月与 10 月各改过一次价，
  本仓库写到的数字是 2026 年 12 月 8 日查到的，之后可能变，
  请以 https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-actions/about-billing-for-github-actions
  为准。不要承诺免费额度一定够 20 个插件一次编译完——README 第 6 步
  写了分批编译的办法。
- 本仓库的推算：20 个插件各编译一次，若每个插件平均 3–5 分钟，
  一共约 60–100 个 macOS 分钟，私有仓库免费额度（约 193 分钟）理论上
  够一次，但 Xcode 首次启动、SDK 安装、失败重试都会烧分钟，
  所以工作流支持只编译某几个插件（workflow_dispatch 输入）。

## 3. FxPlug 4 SDK 为什么不能自动下载

- SDK 不在 GitHub runner 的预装软件里，也不在本机。
- Apple 开发者网站的下载需要登录 Apple ID，本仓库不会让用户把
  Apple ID 密码写进仓库或 Secret，也不会在工作流里写一个假的下载链接。
- 因此 SDK 必须由用户自己提供：方式 A 是用户自己托管的直链
  （Secret `FXPLUG_SDK_URL`），方式 B 是本仓库 Release 附件
  （Secret `FXPLUG_SDK_RELEASE_TAG` + `FXPLUG_SDK_ASSET_NAME`）。
  两种方式都在 README 第 2 步一步一步写了，工作流没设 Secret 时会
  fail fast，报错中英文都写清楚。

## 4. 本机明确未查证、已在代码与文档里标出的点

- `FxImageTile` 取 `MTLTexture` 的属性名（代码暂用 `tile.metalTexture`，
  已标 ADAPTER A，需对照模板渲染器确认）。
- `FxImageTile` 取整幅图矩形的属性名（代码暂用 `sourceImages[0].tileRect`，
  已标 ADAPTER B，需对照 SDK 头文件确认）。
- 转场 `protocolNames` 取 `FxTransition`（特效取 `FxFilter` 已查证；
  转场一项需对照模板/ SDK 的过渡示例确认）。
- 转场进度自动驱动（`FxTimingAPI_v4`，已标 ADAPTER C）。
- `generate-xcodeproj.py` 的模板方案：能否在 runner 上找到 FxPlug 4
  模板、占位符替换是否完整，未在 GitHub 上实跑过；兜底的最小
  `.xcodeproj` 也是按 pbxproj 公开结构手写的最小骨架，未实跑过。
- GitHub Actions 工作流本身未实跑过（本机无 macOS / Xcode）。
