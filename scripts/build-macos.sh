#!/usr/bin/env bash
# build-macos.sh — 在 macOS runner（或本地 Mac）上为一个插件生成工程并编译。
#
# 用法：
#   bash scripts/build-macos.sh --plugin muse-glitch
#   bash scripts/build-macos.sh --plugin muse-glitch --configuration Debug
#
# 流程：选 Xcode -> 生成工程（模板优先，找不到模板用最小工程兜底）
#       -> xcodebuild 编译 -> 在 DerivedData 里找 .app -> 拷到 dist/<slug>/
# 失败时退出非零，日志里会保留 xcodebuild 的完整报错。
set -euo pipefail

PLUGIN=""
CONFIGURATION="${CONFIGURATION:-Release}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --plugin) PLUGIN="$2"; shift 2 ;;
    --configuration) CONFIGURATION="$2"; shift 2 ;;
    *) echo "未知参数：$1"; exit 2 ;;
  esac
done
[[ -n "$PLUGIN" ]] || { echo "用法：bash scripts/build-macos.sh --plugin <slug>"; exit 2; }

echo "=== 插件：$PLUGIN，配置：$CONFIGURATION ==="

# 1. 选 Xcode：优先 Xcode 16，其次 15；都没有就用当前默认，并打印版本。
echo "--- Xcode ---"
if [[ -d /Applications/Xcode_16.2.app ]]; then
  sudo xcode-select -s /Applications/Xcode_16.2.app/Contents/Developer || true
elif [[ -d /Applications/Xcode_16.app ]]; then
  sudo xcode-select -s /Applications/Xcode_16.app/Contents/Developer || true
elif [[ -d /Applications/Xcode_15.app ]]; then
  sudo xcode-select -s /Applications/Xcode_15.app/Contents/Developer || true
fi
xcodebuild -version || { echo "::error::没有找到 Xcode。"; exit 1; }
ls -d /Applications/Xcode*.app 2>/dev/null || true

# 2. 生成工程
echo "--- 生成 Xcode 工程 ---"
OUT_DIR="$ROOT/build/$PLUGIN"
python3 scripts/generate-xcodeproj.py --plugin "$PLUGIN" --out "$OUT_DIR"
PROJECT=$(find "$OUT_DIR" -maxdepth 3 -name "*.xcodeproj" | head -1)
[[ -n "$PROJECT" ]] || { echo "::error::没有生成 .xcodeproj（见上一步日志）。"; exit 1; }
echo "工程：$PROJECT"

# 3. 提醒适配点：第一次编译报错大概率在这里
echo "--- 适配点提醒（见 README）---"
grep -n "ADAPTER" "$OUT_DIR"/Sources/*.swift "$OUT_DIR"/*/Sources/*.swift 2>/dev/null | head -20 || true
grep -rn "ADAPTER" "$ROOT/plugins" --include="*.swift" -l | head -3 || true

# 4. 列出 scheme，选 Wrapper Application（模板默认），否则用第一个
echo "--- 可用 scheme ---"
xcodebuild -list -project "$PROJECT" || true
SCHEME=$(xcodebuild -list -project "$PROJECT" 2>/dev/null \
  | awk '/Schemes:/{f=1;next} f&&NF{print $1; exit}')
if xcodebuild -list -project "$PROJECT" 2>/dev/null | grep -qi "Wrapper"; then
  SCHEME=$(xcodebuild -list -project "$PROJECT" 2>/dev/null \
    | grep -i "Wrapper" | head -1 | sed 's/^ *//')
fi
[[ -n "$SCHEME" ]] || { echo "::error::工程里没有可用的 scheme。"; exit 1; }
echo "使用 scheme：$SCHEME"

# 5. 编译
echo "--- xcodebuild 编译 ---"
DERIVED="$ROOT/build/$PLUGIN/DerivedData"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -derivedDataPath "$DERIVED" build

# 6. 找产物并拷到 dist/
echo "--- 收集产物 ---"
APP=$(find "$DERIVED/Build/Products/$CONFIGURATION" -maxdepth 1 -name "*.app" | head -1)
[[ -n "$APP" ]] || { echo "::error::编译完成但没找到 .app 产物。"; find "$DERIVED" -maxdepth 4 -type d | head -20; exit 1; }
mkdir -p "$ROOT/dist/$PLUGIN"
cp -R "$APP" "$ROOT/dist/$PLUGIN/"
echo "产物：$ROOT/dist/$PLUGIN/$(basename "$APP")"
ls -lh "$ROOT/dist/$PLUGIN/"

# 7. 尽量验证注册（runner 上可能没有 Motion/FCP，不强制成功，只记录）
echo "--- pluginkit 检查（仅记录，不强制）---"
pluginkit -m -p FxPlug 2>/dev/null | grep -i Muse || echo "（runner 上未发现已注册的 Muse 插件，这在 CI 里是正常的）"
echo "=== $PLUGIN 编译完成 ==="
