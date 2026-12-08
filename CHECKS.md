# 自查报告（CHECKS.md）

自查脚本：`scripts/validate.py`。在本机 Linux 上运行的结果。

- 通过：605 项
- 失败：0 项

## 在本机验证过的事

- 20 个插件的 Info.plist 都是合法 XML plist，键齐全、UUID / Bundle ID /
  显示名 / 类名全仓库唯一，两套分组 UUID 各 8 / 12 个，不冲突。
- Swift / Metal 结构一致性：核函数名、参数 ID 1..4、MuseParams 字段顺序、
  纹理数量、ADAPTER A/B/C 标记、缩略图尺寸。
- plugins.json 清单与磁盘上的 20 个插件完全一致。
- 工作流 YAML 可解析：含 workflow_dispatch、matrix 构建、artifact 上传、
  SDK 缺失时 fail fast，且没有写死的 SDK 下载链接。
- scripts/*.py 通过 py_compile，scripts/*.sh 通过 bash -n；
  select-plugins 在 all / 单个 / 多个 / 未知输入下行为正确；
  generate-xcodeproj --force-fallback 能在 Linux 上生成最小工程文件。
- 仓库里没有 .pkg / .dmg，没有 Apple ID 密码 / token 明文。

## 在本机无法验证的事（需在 GitHub runner / Mac 上做）

- GitHub Actions 工作流是否真的能在 macos-15 runner 上跑通：
  本机无 macOS / Xcode，工作流**未实跑过**。第一次触发后请把日志贴回来再修。
- generate-xcodeproj.py 的模板方案：能否在 runner 上找到 FxPlug 4 模板、
  占位符替换是否完整；兜底的最小 .xcodeproj 是否真的能被 xcodebuild 打开并编译。
- FxPlug 4 SDK 的安装：install-sdk.sh 只处理用户提供的 .pkg / .dmg / .zip，
  SDK 本身不在仓库里，也无法自动从 Apple 下载。
- Swift / Metal 代码的实际编译、插件在 Motion / Final Cut Pro 里的加载渲染、
  ADAPTER A/B/C 三处单行写法（见各插件包 README 第 3 步）。
- 转场在 FCP 里的使用需经 Motion 转场模板包装。

## 结论

本仓库是“可推送、可触发的 CI 仓库”，不是“已在 GitHub 上编译成功的成品”。
按 README 走完建仓库、设 Secret、触发、下载、安装流程后，才能确认可用。
