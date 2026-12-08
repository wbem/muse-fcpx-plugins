#!/usr/bin/env bash
# install-sdk.sh — 在 GitHub Actions macOS runner 上安装 FxPlug 4 SDK。
#
# 诚实说明（先读 README 第 2 步）：
# - FxPlug 4 SDK 不在 GitHub runner 里自带，也无法从 Apple 开发者网站
#   免登录自动下载。本脚本不会编造下载链接，也不会向你要 Apple ID 密码。
# - SDK 必须由用户自己提供，两种方式（二选一）：
#   (a) Secret FXPLUG_SDK_URL：SDK 安装包（.pkg / .dmg / .zip）的直链，
#       链接必须不需登录即可下载；
#   (b) Secret FXPLUG_SDK_RELEASE_TAG + FXPLUG_SDK_ASSET_NAME：
#       用户把 SDK 安装包作为本仓库某个 Release 的附件上传，
#       工作流用 gh CLI 从该 Release 下载。
# - 两种方式都没提供时，本脚本立即失败（fail fast），报错信息中英文
#   都写清楚，不会静默跳过、不会假装编译成功。
# - 脚本不会打印 Secret 的值（下载链接本身会被 ::add-mask:: 遮住）。
set -euo pipefail

fail_fast() {
  echo "::error::未设置 FXPLUG_SDK_URL，请按 README 第 2 步提供 FxPlug 4 SDK / FXPLUG_SDK_URL is not set. Please provide the FxPlug 4 SDK as described in README step 2."
  echo "未设置 FXPLUG_SDK_URL，也未设置 FXPLUG_SDK_RELEASE_TAG + FXPLUG_SDK_ASSET_NAME。"
  echo "请先在 Apple 开发者网站下载 FxPlug 4 SDK，再按 README 第 2 步提供下载方式。"
  echo "No SDK source configured. Set secret FXPLUG_SDK_URL, or FXPLUG_SDK_RELEASE_TAG + FXPLUG_SDK_ASSET_NAME."
  exit 1
}

mkdir -p "$HOME/fxplug-sdk-download"
SDK_FILE=""

if [[ -n "${FXPLUG_SDK_URL:-}" ]]; then
  echo "::add-mask::$FXPLUG_SDK_URL"
  echo "使用 FXPLUG_SDK_URL 下载 SDK（链接已遮住，不会出现在日志里）..."
  # 只根据 URL 后缀判断文件名，不把 URL 本身写进日志。
  case "$FXPLUG_SDK_URL" in
    *.pkg)  SDK_FILE="$HOME/fxplug-sdk-download/FxPlugSDK.pkg" ;;
    *.dmg)  SDK_FILE="$HOME/fxplug-sdk-download/FxPlugSDK.dmg" ;;
    *.zip)  SDK_FILE="$HOME/fxplug-sdk-download/FxPlugSDK.zip" ;;
    *.tar.gz|*.tgz) SDK_FILE="$HOME/fxplug-sdk-download/FxPlugSDK.tar.gz" ;;
    *) echo "::error::FXPLUG_SDK_URL 必须以 .pkg / .dmg / .zip / .tar.gz 结尾。"; exit 1 ;;
  esac
  curl -fL --retry 3 -o "$SDK_FILE" "$FXPLUG_SDK_URL"
elif [[ -n "${FXPLUG_SDK_RELEASE_TAG:-}" && -n "${FXPLUG_SDK_ASSET_NAME:-}" ]]; then
  echo "使用 Release 附件下载 SDK：tag=${FXPLUG_SDK_RELEASE_TAG} asset=${FXPLUG_SDK_ASSET_NAME}"
  SDK_FILE="$HOME/fxplug-sdk-download/${FXPLUG_SDK_ASSET_NAME}"
  gh release download "$FXPLUG_SDK_RELEASE_TAG" \
    --repo "${GITHUB_REPOSITORY:-}" \
    --pattern "$FXPLUG_SDK_ASSET_NAME" \
    --dir "$HOME/fxplug-sdk-download"
else
  fail_fast
fi

[[ -s "$SDK_FILE" ]] || { echo "::error::SDK 文件下载失败或为空：$SDK_FILE"; exit 1; }
echo "SDK 文件：$(basename "$SDK_FILE")，大小 $(du -h "$SDK_FILE" | cut -f1)"

case "$SDK_FILE" in
  *.pkg)
    echo "安装 .pkg ..."
    sudo installer -pkg "$SDK_FILE" -target /
    ;;
  *.dmg)
    echo "挂载 .dmg ..."
    MOUNT=$(hdiutil attach "$SDK_FILE" -nobrowse | tail -1 | awk '{$1=""; $2=""; print $0}' | sed 's/^ *//')
    PKG=$(find "$MOUNT" -maxdepth 2 -name "*.pkg" | head -1)
    [[ -n "$PKG" ]] || { echo "::error::dmg 里没有找到 .pkg 安装包。"; hdiutil detach "$MOUNT" || true; exit 1; }
    sudo installer -pkg "$PKG" -target /
    hdiutil detach "$MOUNT" || true
    ;;
  *.zip)
    echo "解压 .zip ..."
    unzip -q -o "$SDK_FILE" -d "$HOME/fxplug-sdk-download/unzipped"
    PKG=$(find "$HOME/fxplug-sdk-download/unzipped" -name "*.pkg" | head -1)
    if [[ -n "$PKG" ]]; then sudo installer -pkg "$PKG" -target /; else
      echo "::warning::zip 里没有 .pkg，已解压到 $HOME/fxplug-sdk-download/unzipped，请检查 README 第 2 步。"
      echo "FXPLUG_SDK_DIR=$HOME/fxplug-sdk-download/unzipped" >> "$GITHUB_ENV"
    fi
    ;;
  *.tar.gz|*.tgz)
    echo "解压 .tar.gz ..."
    mkdir -p "$HOME/fxplug-sdk-download/unzipped"
    tar -xzf "$SDK_FILE" -C "$HOME/fxplug-sdk-download/unzipped"
    PKG=$(find "$HOME/fxplug-sdk-download/unzipped" -name "*.pkg" | head -1)
    if [[ -n "$PKG" ]]; then sudo installer -pkg "$PKG" -target /; else
      echo "FXPLUG_SDK_DIR=$HOME/fxplug-sdk-download/unzipped" >> "$GITHUB_ENV"
    fi
    ;;
esac

echo "检查 FxPlug 4 模板是否已安装..."
TEMPLATE=$(find /Applications/Xcode.app ~/Library/Developer/Xcode -type d -iname "*fxplug*" 2>/dev/null | head -5 || true)
if [[ -n "$TEMPLATE" ]]; then
  echo "找到 FxPlug 相关目录："
  echo "$TEMPLATE"
else
  echo "::warning::没有找到 FxPlug 模板目录。SDK 可能未正确安装，或模板路径与预期不同。"
  echo "请在 runner 日志里搜索 FxPlug，或按 README 第 2 步检查 SDK 安装包的内容。"
  echo "后续步骤会先尝试用模板生成工程，找不到模板时会改用最小 .xcodeproj 兜底（未实跑过，见 CHECKS.md）。"
fi
echo "SDK 安装步骤完成。"
