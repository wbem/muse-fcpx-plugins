# Muse FCPX 插件 — GitHub Actions 云编译仓库

20 个 Final Cut Pro / Motion 插件的 FxPlug 4 Swift + Metal 源码，
加上一套 GitHub Actions 工作流：**把源码推到公开 GitHub 仓库，
在 GitHub 的免费 macOS 机器上云编译，下载编译好的插件，再装到你的 Mac 上。**

| 套 | 风格 | 特效 | 转场 |
|----|------|------|------|
| 第一套（8 个） | 故障科技风 | Muse Glitch | Muse Glitch Transition |
|  | 模糊缩放 | Muse Zoom Blur | Muse Zoom Blur Transition |
|  | 闪白电影感 | Muse Flash | Muse Flash Transition |
|  | 复古胶片 | Muse Vintage | Muse Vintage Transition |
| 第二套（12 个） | 无限缩放 | Muse Infinite Zoom | Muse Infinite Zoom Transition |
|  | 拉伸辉光 | Muse Stretch Glow | Muse Stretch Glow Transition |
|  | 像素方块 | Muse Pixelate | Muse Pixelate Transition |
|  | 漏光胶片烧蚀 | Muse Light Leak | Muse Light Leak Transition |
|  | 黑白闪切 | Muse BW Flash | Muse BW Flash Transition |
|  | 冲击缩放 | Muse Impact Zoom | Muse Impact Zoom Transition |

每个插件都有 4 个可在 FCP / Motion 检查器里调的参数，1920×1080 及
其他分辨率均适用，转场默认时长 1 秒。全部 20 个插件的 UUID、Bundle ID、
显示名各不相同，可以同时安装。插件清单（由 Info.plist 生成，未手写）
见 `plugins.json`。

---

## 第 0 步：先说清楚——免费吗？能保证成功吗？

**免费（公开仓库）：是。** GitHub 规定：公开仓库用标准 GitHub-hosted
runner 是免费的，不限分钟（较大 runner 除外）。所以把本仓库设为
**公开（Public）**，macOS 编译就不花钱。

**私有仓库：每月有额度。** 免费版每月 $12 额度的计算量，macOS 标准
runner $0.062/分钟，所以约 193 个 macOS 分钟；artifact 存储 500 MB。
20 个插件各编译一次，若每个平均 3–5 分钟，一共约 60–100 分钟，
理论上够一次，但 Xcode 首次启动、SDK 安装、失败重试都会烧分钟。
**不要承诺免费额度一定够**——如果超了或超时，按第 6 步分批编译，
只编译你需要的几个插件。

价格以 GitHub 计费文档为准（2026 年改过两次价，之后可能再变）：
https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-actions/about-billing-for-github-actions

**不能保证一次成功。** 这个工作流**没有在 GitHub 上实跑过**
（本机是 Linux，没有 macOS / Xcode，跑不了）。第一次触发后，
大概率要在 runner 日志里按报错调整——最可能出问题的地方是：
FxPlug 4 SDK 的安装、模板工程的生成、3 个 ADAPTER 适配点
（见各插件包 README 第 3 步）。第一次触发后把失败日志贴回来再修，
不要以为点一下就一定能拿到成品。

**这仓库里有什么，没有什么：**

- 有：20 个插件的完整源码、共用渲染器（`Shared/`）、插件清单
  （`plugins.json`）、生成 Xcode 工程的脚本、工作流、本地自查脚本。
- 没有：编译好的 `.app` 插件、`.moef` / `.motr` 模板文件、
  **FxPlug 4 SDK 本身**。SDK 是 Apple 的，不在仓库里，也无法自动下载，
  必须按第 2 步由你自己提供。

---

## 第 1 步：建一个公开 GitHub 仓库，把代码推上去

1. 在 GitHub 上新建仓库（New repository），名字例如 `muse-fcpx-plugins`，
   选 **Public（公开）**——公开才能免费跑 macOS 编译。
   不要勾选 Initialize with README（本仓库已有 README）。
2. 在本机（Linux / Mac / Windows 都行，只要有 git）解压本仓库的 zip，
   进到解压后的目录：
   ```bash
   cd muse-fcpx-plugins   # 解压后的目录名以实际为准
   git init
   git add .
   git commit -m "Muse FCPX plugins: 20 FxPlug 4 plugins + GitHub Actions CI"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/muse-fcpx-plugins.git
   git push -u origin main
   ```
   把 `<你的用户名>` 换成你自己的 GitHub 用户名。
3. 推上去之后，在 GitHub 仓库页面确认文件都在：`plugins/`（20 个插件）、
   `Shared/`、`.github/workflows/build.yml`、`plugins.json`、`scripts/`。

注意：推送本身**不会**自动编译。工作流默认只手动触发（第 4 步），
push 到 main 时只有提交信息里写了 `[ci build]` 才编译，避免每次
推送都烧分钟。

---

## 第 2 步：提供 FxPlug 4 SDK（最关键的一步）

SDK 不在 GitHub runner 里自带，也无法从 Apple 开发者网站免登录自动下载。
**不要把 Apple ID 密码写进仓库或 Secret，不要把 SDK 安装包直接放进仓库**
（.gitignore 已排除 `*.pkg` / `*.dmg`）。

先去 Apple 开发者网站下载 SDK：登录
https://developer.apple.com/download/all/（或在开发者网站搜索
“FxPlug”），下载 **FxPlug 4 SDK** 安装包（通常是 `.pkg` 或 `.dmg`，
也可能是 `.zip`）。下载完不要改文件名以外的任何东西。

然后二选一提供给工作流：

### 方式 A：直链（推荐，最简单）

1. 把 SDK 安装包传到一个**只有你能访问、但链接本身不需登录就能下载**
   的位置，例如你自己的对象存储（S3 / 阿里云 OSS / 腾讯云 COS 等）
   的私有文件直链，或一个带签名的临时链接。
   注意：签名链接会过期，过期后工作流会下载失败，重新生成一个再更新 Secret。
2. 在 GitHub 仓库页面点 **Settings → Secrets and variables → Actions
   → New repository secret**，新建一个 Secret：
   - Name：`FXPLUG_SDK_URL`
   - Value：上面那个直链（完整 URL，以 `.pkg` / `.dmg` / `.zip` /
     `.tar.gz` 结尾）
   点 Add secret 保存。工作流会用 `curl` 下载它，**链接本身会被遮住，
   不会出现在日志里**。
3. 不要把这个链接发到公开的地方——拿到链接的人就能下载 SDK。

### 方式 B：Release 附件

1. 在 GitHub 仓库页面点 **Releases → Draft a new release**，
   Tag 写例如 `sdk-4.3.1`，Title 写 `FxPlug 4 SDK`，把 SDK 安装包
   作为附件上传，点 Publish release。
   注意：这个 Release 最好也设在**公开仓库里会公开可见**——如果你不
   想让别人下载 SDK 附件，就用方式 A，不要用方式 B。
2. 再新建两个 Secret（同上位置）：
   - `FXPLUG_SDK_RELEASE_TAG`：刚才的 tag，例如 `sdk-4.3.1`
   - `FXPLUG_SDK_ASSET_NAME`：附件的文件名，例如 `FxPlug_4.3.1.pkg`
     （必须和上传的文件名一模一样，包括大小写和后缀）
3. 工作流会用 `gh release download` 从该 Release 下载附件。

### 没设 Secret 会怎样？

工作流会**立即失败（fail fast）**，报错写得很清楚，中英文都有：
“未设置 FXPLUG_SDK_URL，请按 README 第 2 步提供 FxPlug 4 SDK”。
它不会静默跳过、不会假装编译成功。看到这个报错，就按上面两步补 Secret，
再重新触发一次。

---

## 第 3 步：触发前，先在本地自查一次（可选，但建议做）

```bash
python3 scripts/validate.py
```

它会检查 20 个插件的 plist、Swift/Metal 一致性、工作流 YAML、
脚本语法等，通过多少项、失败多少项都会打印出来，并写进 `CHECKS.md`。
本地自查通过**不等于**云编译能成功——它只能证明文件结构没问题。

---

## 第 4 步：手动触发云编译

1. 在 GitHub 仓库页面点 **Actions**，左侧选
   **Build Muse FCPX Plugins (macOS)**。
2. 点右边的 **Run workflow**，填两个输入：
   - **plugins**：要编译的插件 slug，逗号分隔；`all` 表示全部 20 个。
     slug 见 `plugins.json`，例如只编译两个：
     `muse-glitch,muse-infinitezoom`
     第一次建议**先只编译 1 个**（例如 `muse-glitch`），跑通了再编译全部，
     这样失败时日志短、烧的分钟少。
   - **configuration**：`Release`（默认）或 `Debug`。
3. 点绿色的 **Run workflow**。工作流会先选出插件（select job），
   再为每个插件开一个 macOS 任务并行编译（matrix job），最后打包成一个总包。

也可以用 push 触发：在提交信息里写 `[ci build]` 再 push 到 main，
例如 `git commit -m "fix adapter [ci build]"`。没有 `[ci build]` 的
push 不会编译。

---

## 第 5 步：下载编译产物

1. 等 Actions 运行结束（每个插件一个任务，全部绿色才算成功）。
   点进某一次运行，在页面下方的 **Artifacts** 里会看到：
   - 每个插件一个 artifact，名字是 `muse-<slug>`，例如 `muse-glitch`，
     里面是编译好的 `.app` 包装器；
   - 一个总包 `Muse-FCPX-Plugins-Built`，里面是全部已编译插件的 zip。
   Artifact 默认保留 7 天，免费版存储上限 500 MB，过期后要重新触发。
2. 把需要的 `.app` 下载到你的 **Mac** 上（不是 Windows / Linux，
   FCP 只能在 Mac 上跑）。

---

## 第 6 步：在 Mac 上安装、测试

1. 把下载的 `.app`（例如 `MuseGlitch.app`）拷到 Mac 的
   `/Applications/` 里，双击运行一次（Wrapper Application，
   标题栏出现插件名说明注册成功）。
2. 在终端确认注册：
   ```bash
   pluginkit -m -p FxPlug | grep Muse
   ```
   应该列出 `Muse Glitch(1.0)` 等。
3. 在 Motion 里测试特效：新建 1920×1080 项目，放一段素材或
   Checkerboard → Library → Filters 里找到 Muse 的特效 → Apply，
   拖动检查器里的 4 个参数，看画面是否按预期变化。
4. 转场要多做一步：FxPlug 转场在 Motion 里可直接用，但在 FCP 里
   必须包一层 Motion 转场模板（Apple 的规定）：
   在 Motion 里新建 **Final Cut Transition** 项目，时长设为 1 秒
   （30fps 下 30 帧），把对应的 FxPlug 转场滤镜应用到过渡上，
   发布“进度”参数，保存为模板；重启 FCP 后在 Transitions 浏览器里找到它。
   详细步骤见各插件包 README 第 4–5 步。
5. **如果编译报错，先看 3 个适配点**（各插件 Swift 文件里的 ADAPTER 注释）：
   - A：`FxImageTile` 取 `MTLTexture` 的写法（`tile.metalTexture` 那一行），
     对照 FxBrightness 模板工程的渲染器改；
   - B：取整幅图矩形的写法（`sourceImages[0].tileRect` 那一行），
     对照 SDK 头文件 `FxImageTile.h` 改；
   - C（仅转场）：转场进度改接 `FxTimingAPI_v4`，或先对“进度”打关键帧 0 → 1 用。
   除这三处外，代码不依赖未查证的 API。

---

## 如果超时 / 超额 / 失败了怎么办

- **免费额度不够**：不要一次编译 20 个。触发时 `plugins` 只填
  你现在需要的几个，例如 `muse-glitch,muse-flash`，用完再编译下一批。
  私有仓库每月额度用完后，超出的部分按 $0.062/分钟收费，
  可在仓库 Settings → Billing 里看用量、设预算提醒。
- **单个任务超时**：工作流每个插件任务限 60 分钟，正常编译几分钟就够。
  超时通常是 SDK 下载卡住或 xcodebuild 在等输入，先看日志里卡在哪一步。
- **SDK 下载失败**：检查 Secret 的链接是否过期（方式 A 的签名链接会过期）、
  文件名是否写错（方式 B 的附件名必须一模一样）、链接是否真的不需登录。
- **找不到 FxPlug 模板**：日志里会写“未找到 FxPlug 模板，改用最小
  .xcodeproj 兜底方案”。兜底工程**未在 GitHub 上实跑过**，
  很可能需要按 xcodebuild 的报错调整——先确认 SDK 是否真的装上了
  （日志里 `install-sdk.sh` 那一步有没有找到模板目录），
  再把失败日志贴回来。
- **画面全红 / 插件不显示**：先看适配点 A，再看 Console 日志；
  连续崩溃 3 次 FCP 会停用插件，修好后重启 FCP。
- **转场进度不动**：对“进度”打关键帧 0 → 1，或按适配点 C 接 Timing API。

---

## 文件清单

```
README.md                  本文件
CHECKS.md                  自查报告（本地运行 scripts/validate.py 生成）
SOURCES.md                 查证来源与决策记录
LICENSE                    MIT（只覆盖本仓库自己的代码，不含 Apple SDK）
.gitignore                 排除 SDK 安装包、构建产物、.app
plugins.json               20 个插件清单（由 Info.plist 生成）
plugins/
  effects/                 10 个特效（第一套 4 个 + 第二套 6 个）
  transitions/             10 个转场（第一套 4 个 + 第二套 6 个）
Shared/
  MetalRenderer.swift      共用 Metal 计算渲染器（20 个插件共用）
  MusePluginState.swift    共用参数结构 MuseParams（Swift/Metal 必须同序）
scripts/
  select-plugins.py        按输入选插件，输出 Actions matrix
  install-sdk.sh           在 runner 上下载并安装 FxPlug 4 SDK（fail fast）
  generate-xcodeproj.py    生成 Xcode 工程：模板优先，找不到模板用最小工程兜底
  build-macos.sh           选 Xcode -> 生成工程 -> xcodebuild 编译 -> 收集 .app
  validate.py              本地自查脚本（写 CHECKS.md）
.github/workflows/
  build.yml                GitHub Actions 工作流（手动触发 + [ci build] push）
```

每个插件文件夹里有：插件 Swift 类、Metal 着色器、Info.plist、
`main.swift`、桥接头文件、占位缩略图（`large.png` / `small.png`，
代码生成的渐变图，**不是真实渲染预览**）、`PLUGIN.md` 参数说明。

---

## 未验证事项（诚实说明）

- GitHub Actions 工作流**未实跑过**：本机无 macOS / Xcode，
  无法验证它在 macos-15 runner 上是否真的能跑通。
- `generate-xcodeproj.py` 的模板方案与最小工程兜底方案**未实跑过**。
- Swift / Metal 代码未在本机编译（无 Xcode / FxPlug SDK / Metal 编译器）。
- 未在 Motion / Final Cut Pro 里加载、渲染、测试过。
- 第一次触发后请把失败日志贴回来，再按日志修——这是这个仓库
  预期内的流程，不是“点一下就一定能用”。
