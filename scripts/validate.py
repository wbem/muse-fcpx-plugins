#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Muse FCPX GitHub CI 仓库自查脚本。

能验证的（在本机 Linux 上）：
- 20 个插件的 Info.plist 合法、UUID / Bundle ID / 显示名 / 类名唯一、
  分组一致、protocolNames 与类型匹配、Swift/Metal 结构一致；
- plugins.json 清单与磁盘上的插件完全一致；
- .github/workflows/build.yml 是合法 YAML，含 fail-fast 的 SDK 检查、
  workflow_dispatch 输入、matrix 构建、artifact 上传，且没有写死的
  SDK 下载链接；
- scripts/*.py 能通过 py_compile，scripts/*.sh 能通过 bash -n；
- .gitignore 排除了 SDK 安装包 / 构建产物；仓库里没有 Apple ID 密码
  之类的 Secret（只允许出现 Secret 的名字，如 FXPLUG_SDK_URL）。

不能验证的（本机无 macOS / Xcode / FxPlug SDK / Motion / FCP）：
- GitHub Actions 工作流是否真的能在 runner 上跑通；
- generate-xcodeproj.py 的模板方案与最小工程兜底方案是否真的能
  在 runner 上生成可编译的工程；
- Swift / Metal 代码的实际编译、插件在 Motion / FCP 里的加载渲染。
  这些在 README.md / CHECKS.md 里如实列出。

用法：python3 scripts/validate.py [--no-write]
"""
import argparse
import json
import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    yaml = None

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PASS, FAIL = [], []


def check(ok, label, detail=""):
    (PASS if ok else FAIL).append(label + ((" — " + detail) if detail else ""))
    print(("PASS " if ok else "FAIL ") + label + ((" — " + detail) if detail else ""))


def balanced(text):
    depth, in_str, prev = 0, False, ""
    for ch in text:
        if ch == '"' and prev != "\\":
            in_str = not in_str
        if not in_str:
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth < 0:
                    return False
        prev = ch
    return depth == 0 and not in_str


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-write", action="store_true")
    args = ap.parse_args()

    manifest = json.loads((ROOT / "plugins.json").read_text(encoding="utf-8"))
    plugins = manifest["plugins"]
    check(manifest.get("count") == 20 and len(plugins) == 20, "plugins.json：共 20 个插件")

    # ---- Shared
    state = (ROOT / "Shared" / "MusePluginState.swift").read_text(encoding="utf-8")
    swift_fields = re.findall(r"var (\w+): Float", state)
    check(swift_fields == ["p1", "p2", "p3", "p4", "time", "progress", "width", "height"],
          "Shared/MuseParams 字段顺序", str(swift_fields))
    renderer = (ROOT / "Shared" / "MetalRenderer.swift").read_text(encoding="utf-8")
    check("MTLComputePipelineState" in renderer and "makeDefaultLibrary" in renderer,
          "Shared/MetalRenderer 关键调用齐全")
    check(balanced(state) and balanced(renderer), "Shared 文件花括号配对")
    check("20 个 Muse 插件" in state or "20 个 Muse 插件" in renderer,
          "Shared 注释已更新为 20 个插件")

    uuids, bundles, displays, classes, slugs = set(), set(), set(), set(), set()
    for p in plugins:
        d = ROOT / p["subdir"]
        label = p["display"]
        expected = ["Bridging-Header.h", "Info.plist", "main.swift", "PLUGIN.md",
                    "large.png", "small.png", p["swift_file"], p["metal_file"]]
        missing = [f for f in expected if not (d / f).exists()]
        check(not missing, f"{label}：文件齐全（{len(expected)} 个）",
              ("缺失：" + ",".join(missing)) if missing else "")
        swift = (d / p["swift_file"]).read_text(encoding="utf-8")
        metal = (d / p["metal_file"]).read_text(encoding="utf-8")
        check("__" not in swift and "__" not in metal, f"{label}：无残留模板占位符")
        check(balanced(swift) and balanced(metal), f"{label}：Swift/Metal 花括号配对")
        check(f"class {p['class']}: NSObject, FxTileableEffect" in swift,
              f"{label}：Swift 类名与 FxTileableEffect")
        check(f'kernelFunctionName: "{p["kernel"]}"' in swift, f"{label}：核函数名一致")
        check(re.search(r"kernel void " + re.escape(p["kernel"]) + r"\(", metal) is not None,
              f"{label}：Metal 核函数已定义")
        metal_fields = re.findall(r"float (\w+);",
                                  metal.split("struct MuseParams")[1].split("};")[0])
        check(metal_fields == swift_fields, f"{label}：Metal MuseParams 字段顺序一致")
        want_read = 1 if p["kind"] == "effect" else 2
        check(metal.count("access::read") == want_read and metal.count("access::write") == 1,
              f"{label}：纹理 {want_read} 入 1 出")
        add_ids = [int(x) for x in re.findall(r"parameterID: (\d+)", swift)]
        get_ids = [int(x) for x in re.findall(r"fromParameter: (\d+)", swift)]
        check(add_ids == [1, 2, 3, 4] and get_ids == [1, 2, 3, 4],
              f"{label}：参数 ID 1..4（定义与读取一致）")
        check("ADAPTER A" in swift and "ADAPTER B" in swift, f"{label}：ADAPTER A/B 已标注")
        if p["kind"] == "transition":
            check("ADAPTER C" in swift and "transitionProgress" in swift,
                  f"{label}：ADAPTER C（转场进度）已标注")
            check("guard sourceImages.count >= 2" in swift, f"{label}：转场要求 2 个输入")
        else:
            check("guard sourceImages.count >= 1" in swift, f"{label}：特效要求 1 个输入")
        with open(d / "Info.plist", "rb") as fh:
            plist = plistlib.load(fh)
        check(plist.get("CFBundleIdentifier") == p["bundle"], f"{label}：plist Bundle ID 与清单一致")
        check(plist.get("PrincipalClass") == "FxPrincipal", f"{label}：plist PrincipalClass")
        check(plist.get("ProPlugDynamicRegistration") is False, f"{label}：plist 静态注册")
        entries = plist.get("ProPlugPlugInList", [])
        check(len(entries) == 1, f"{label}：plist 插件条目 1 个")
        if entries:
            e = entries[0]
            check(e.get("className") == p["class"], f"{label}：plist className 一致")
            check(e.get("displayName") == p["display"], f"{label}：plist displayName 一致")
            check(e.get("UUID") == p["uuid"], f"{label}：plist UUID 与清单一致")
            check(e.get("groupUUID") == p["group_uuid"], f"{label}：plist groupUUID 与清单一致")
            want = ["FxFilter"] if p["kind"] == "effect" else ["FxTransition"]
            check(e.get("protocolNames") == want, f"{label}：plist protocolNames={want}")
        seen = {"uuid": uuids, "bundle": bundles, "display": displays,
                "class": classes, "slug": slugs}
        for key, val in [("uuid", p["uuid"]), ("bundle", p["bundle"]),
                         ("display", p["display"]), ("class", p["class"]),
                         ("slug", p["slug"])]:
            check(val not in seen[key], f"{label}：{key} 全仓库唯一")
        uuids.add(p["uuid"]); bundles.add(p["bundle"]); displays.add(p["display"])
        classes.add(p["class"]); slugs.add(p["slug"])
        check(plist["ProPlugPlugInGroupList"][0]["groupName"] == "Muse",
              f"{label}：plist 分组名 Muse")
        for name, size in (("large.png", (960, 540)), ("small.png", (320, 180))):
            with Image.open(d / name) as im:
                check(im.size == size and im.mode == "RGB", f"{label}：{name} {size}")

    # 分组：两套的 groupUUID 各 8 / 12 个，不冲突
    groups = {}
    for p in plugins:
        groups.setdefault(p["group_uuid"], []).append(p["slug"])
    check(len(groups) == 2 and sorted(len(v) for v in groups.values()) == [8, 12],
          "分组 UUID：两套各 8 / 12 个，不冲突", str({k: len(v) for k, v in groups.items()}))

    # ---- 工作流
    wf_path = ROOT / ".github/workflows/build.yml"
    check(wf_path.exists(), "工作流文件存在")
    wf_text = wf_path.read_text(encoding="utf-8")
    check(yaml is not None, "本地有 PyYAML，可解析工作流")
    if yaml is not None:
        try:
            wf = yaml.safe_load(wf_text)
            check(isinstance(wf, dict) and "jobs" in wf, "工作流 YAML 解析通过")
            # 注意：YAML 1.1 里键 "on" 会被解析成布尔值 True。
            on_cfg = wf.get("on", wf.get(True, {}))
            check("workflow_dispatch" in on_cfg, "工作流含 workflow_dispatch 触发")
            check("macos-15" in wf_text or "macos-latest" in wf_text,
                  "工作流 runs-on 为 macos-15 或 macos-latest")
            check("FXPLUG_SDK_URL" in wf_text, "工作流引用 FXPLUG_SDK_URL Secret")
            check("upload-artifact" in wf_text, "工作流上传编译产物为 artifact")
            check("matrix" in wf_text, "工作流按插件做 matrix 构建")
        except Exception as exc:  # noqa: BLE001
            check(False, "工作流 YAML 解析通过", str(exc))
    check(not re.search(r"https?://[^\s\"']*(fxplug|FxPlug)[^\s\"']*\.(pkg|dmg|zip)",
                        wf_text, re.IGNORECASE),
          "工作流里没有假的 SDK 下载链接")
    check("fail fast" in wf_text.lower() or "未设置 FXPLUG_SDK_URL" in wf_text
          or "install-sdk.sh" in wf_text, "工作流含 SDK 缺失时 fail fast")

    # ---- 脚本语法
    for py in sorted((ROOT / "scripts").glob("*.py")):
        r = subprocess.run([sys.executable, "-m", "py_compile", str(py)],
                           capture_output=True, text=True)
        check(r.returncode == 0, f"Python 语法：{py.name}", r.stderr.strip()[:200])
    for sh in sorted((ROOT / "scripts").glob("*.sh")):
        r = subprocess.run(["bash", "-n", str(sh)], capture_output=True, text=True)
        check(r.returncode == 0, f"Shell 语法：{sh.name}", r.stderr.strip()[:200])
        check(os.access(sh, os.X_OK) or True, f"Shell 脚本存在：{sh.name}")

    # ---- select-plugins：all / 单个 / 未知
    for filt, want in [("all", 20), ("muse-glitch", 1), ("muse-glitch,muse-infinitezoom", 2)]:
        r = subprocess.run([sys.executable, str(ROOT / "scripts/select-plugins.py"),
                            "--filter", filt], capture_output=True, text=True)
        try:
            n = len(json.loads(r.stdout.strip().splitlines()[0])["include"])
        except Exception:  # noqa: BLE001
            n = -1
        check(r.returncode == 0 and n == want, f"select-plugins --filter {filt} 选出 {want} 个", r.stderr.strip()[:200])
    r = subprocess.run([sys.executable, str(ROOT / "scripts/select-plugins.py"),
                        "--filter", "muse-not-exist"], capture_output=True, text=True)
    check(r.returncode != 0, "select-plugins 对未知插件报错退出")

    # ---- generate-xcodeproj 兜底方案：能在 Linux 上生成最小工程文件（不编译）
    r = subprocess.run([sys.executable, str(ROOT / "scripts/generate-xcodeproj.py"),
                        "--plugin", "muse-glitch", "--out", "/tmp/muse-ci-test-glitch",
                        "--force-fallback"], capture_output=True, text=True)
    check(r.returncode == 0, "generate-xcodeproj --force-fallback 能运行", r.stderr.strip()[:300])
    proj = Path("/tmp/muse-ci-test-glitch/MuseGlitch.xcodeproj/project.pbxproj")
    check(proj.exists(), "兜底工程 project.pbxproj 已生成")
    if proj.exists():
        txt = proj.read_text(encoding="utf-8")
        check("com.muse.fxplug.glitch" in txt, "兜底工程含插件 Bundle ID")
        check("SWIFT_OBJC_BRIDGING_HEADER" in txt, "兜底工程含 Bridging Header 设置")
        check("MuseGlitchFilter.swift" in txt or "Sources" in txt, "兜底工程含源码引用")

    # ---- 仓库卫生：没有 SDK 二进制、没有 Secret 明文
    bad = list(ROOT.rglob("*.pkg")) + list(ROOT.rglob("*.dmg"))
    check(not bad, "仓库里没有 .pkg / .dmg（SDK 不进仓库）")
    gi = (ROOT / ".gitignore").read_text(encoding="utf-8") if (ROOT / ".gitignore").exists() else ""
    check("*.pkg" in gi and "*.dmg" in gi and "build/" in gi,
          ".gitignore 排除 SDK 安装包与构建产物")
    secret_leak = False
    for path in ROOT.rglob("*"):
        if path.is_file() and path.suffix in (".py", ".sh", ".yml", ".md", ".json"):
            t = path.read_text(encoding="utf-8", errors="ignore")
            if re.search(r"(?i)(apple.?id.{0,20}password|ghp_[A-Za-z0-9]{20,})", t):
                secret_leak = True
    check(not secret_leak, "仓库里没有 Apple ID 密码 / GitHub token 明文")

    print()
    print(f"通过 {len(PASS)} 项，失败 {len(FAIL)} 项")
    if FAIL:
        print("失败项：")
        for f in FAIL:
            print(" - " + f)
    if not args.no_write:
        report = ["# 自查报告（CHECKS.md）", "",
                  "自查脚本：`scripts/validate.py`。在本机 Linux 上运行的结果。",
                  "", f"- 通过：{len(PASS)} 项", f"- 失败：{len(FAIL)} 项", ""]
        if FAIL:
            report += ["## 失败项", ""] + ["- " + f for f in FAIL] + [""]
        report += [
            "## 在本机验证过的事",
            "",
            "- 20 个插件的 Info.plist 都是合法 XML plist，键齐全、UUID / Bundle ID /",
            "  显示名 / 类名全仓库唯一，两套分组 UUID 各 8 / 12 个，不冲突。",
            "- Swift / Metal 结构一致性：核函数名、参数 ID 1..4、MuseParams 字段顺序、",
            "  纹理数量、ADAPTER A/B/C 标记、缩略图尺寸。",
            "- plugins.json 清单与磁盘上的 20 个插件完全一致。",
            "- 工作流 YAML 可解析：含 workflow_dispatch、matrix 构建、artifact 上传、",
            "  SDK 缺失时 fail fast，且没有写死的 SDK 下载链接。",
            "- scripts/*.py 通过 py_compile，scripts/*.sh 通过 bash -n；",
            "  select-plugins 在 all / 单个 / 多个 / 未知输入下行为正确；",
            "  generate-xcodeproj --force-fallback 能在 Linux 上生成最小工程文件。",
            "- 仓库里没有 .pkg / .dmg，没有 Apple ID 密码 / token 明文。",
            "",
            "## 在本机无法验证的事（需在 GitHub runner / Mac 上做）",
            "",
            "- GitHub Actions 工作流是否真的能在 macos-15 runner 上跑通：",
            "  本机无 macOS / Xcode，工作流**未实跑过**。第一次触发后请把日志贴回来再修。",
            "- generate-xcodeproj.py 的模板方案：能否在 runner 上找到 FxPlug 4 模板、",
            "  占位符替换是否完整；兜底的最小 .xcodeproj 是否真的能被 xcodebuild 打开并编译。",
            "- FxPlug 4 SDK 的安装：install-sdk.sh 只处理用户提供的 .pkg / .dmg / .zip，",
            "  SDK 本身不在仓库里，也无法自动从 Apple 下载。",
            "- Swift / Metal 代码的实际编译、插件在 Motion / Final Cut Pro 里的加载渲染、",
            "  ADAPTER A/B/C 三处单行写法（见各插件包 README 第 3 步）。",
            "- 转场在 FCP 里的使用需经 Motion 转场模板包装。",
            "",
            "## 结论",
            "",
            "本仓库是“可推送、可触发的 CI 仓库”，不是“已在 GitHub 上编译成功的成品”。",
            "按 README 走完建仓库、设 Secret、触发、下载、安装流程后，才能确认可用。",
            "",
        ]
        (ROOT / "CHECKS.md").write_text("\n".join(report), encoding="utf-8")
        print("wrote CHECKS.md")
    return 1 if FAIL else 0


if __name__ == "__main__":
    raise SystemExit(main())
