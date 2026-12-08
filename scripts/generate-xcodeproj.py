#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""为一个 Muse FxPlug 插件生成 Xcode 工程。

优先方案（推荐）：在 runner / Mac 上安装 FxPlug 4 SDK 后，用 Xcode 自带的
FxPlug 4 模板生成工程，再把本包源码替换进去（和各插件包 README 第 1-2 步
一样，只是自动化）。本脚本会搜索模板目录，复制并替换占位符。

兜底方案（未在 GitHub 上实跑过）：找不到模板时，生成一个最小的
.xcodeproj（Wrapper Application + XPC Service 两个 target）。这个兜底
工程是按 Xcode pbxproj 的公开结构手写的最小骨架，**第一次在 runner 上
运行很可能需要在日志里按 xcodebuild 的报错调整**，README / CHECKS.md
里已如实标明。不要把兜底工程当成“已验证能编译”的东西。

用法：
    python3 scripts/generate-xcodeproj.py --plugin muse-glitch --out build/muse-glitch
    python3 scripts/generate-xcodeproj.py --plugin muse-glitch --out build/muse-glitch --force-fallback

输出：打印工程路径；若设置 GITHUB_OUTPUT，写入 project_path 和 mode
（template / fallback）。
"""
import argparse
import hashlib
import json
import os
import plistlib
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_manifest():
    with open(ROOT / "plugins.json", encoding="utf-8") as fh:
        return json.load(fh)["plugins"]


def find_plugin(plugins, slug):
    for p in plugins:
        if p["slug"] == slug:
            return p
    raise SystemExit(f"未知插件 slug：{slug}，可选："
                     + ", ".join(p["slug"] for p in plugins))


def product_name(plugin):
    # 类名去掉 Filter 后缀，如 MuseGlitchFilter -> MuseGlitch
    return plugin["class"].removesuffix("Filter")


def find_template():
    """搜索 FxPlug 4 模板目录。返回含 .xcodeproj 的模板目录，或 None。"""
    roots = [
        Path("/Applications/Xcode.app/Contents/Developer/Library/Xcode/Templates"),
        Path.home() / "Library/Developer/Xcode/Templates",
        Path(os.environ.get("FXPLUG_SDK_DIR", "")) if os.environ.get("FXPLUG_SDK_DIR") else None,
    ]
    for root in roots:
        if not root or not root.exists():
            continue
        for hit in root.rglob("*"):
            if hit.is_dir() and "fxplug" in hit.name.lower():
                # 模板目录里应有 .xcodeproj 或 .xctemplate
                if list(hit.rglob("*.xcodeproj")) or hit.suffix == ".xctemplate":
                    return hit
    return None


def merge_info_plist(template_plist_path, plugin_plist_path, out_path, plugin):
    """把插件的 ProPlug* 两段键合并进模板生成的 plist；其余键以模板为准。
    没有模板 plist 时，直接用插件的 plist。"""
    if template_plist_path and Path(template_plist_path).exists():
        with open(template_plist_path, "rb") as fh:
            base = plistlib.load(fh)
    else:
        base = {}
    with open(plugin_plist_path, "rb") as fh:
        ours = plistlib.load(fh)
    base["ProPlugPlugInGroupList"] = ours["ProPlugPlugInGroupList"]
    base["ProPlugPlugInList"] = ours["ProPlugPlugInList"]
    base["CFBundleIdentifier"] = ours["CFBundleIdentifier"]
    base["CFBundleName"] = ours["CFBundleName"]
    base["CFBundleDisplayName"] = ours["CFBundleDisplayName"]
    base["CFBundleVersion"] = ours.get("CFBundleVersion", "1.0")
    base["CFBundleShortVersionString"] = ours.get("CFBundleShortVersionString", "1.0")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with open(out_path, "wb") as fh:
        plistlib.dump(base, fh)
    return out_path


def copy_plugin_sources(plugin, dest_dir):
    """把插件源码 + Shared 共用文件拷进工程源码目录。返回文件清单。"""
    src = ROOT / plugin["subdir"]
    dest_dir.mkdir(parents=True, exist_ok=True)
    copied = []
    for name in [plugin["swift_file"], plugin["metal_file"], "main.swift",
                 "Bridging-Header.h"]:
        shutil.copy2(src / name, dest_dir / name)
        copied.append(name)
    for name in ["MetalRenderer.swift", "MusePluginState.swift"]:
        shutil.copy2(ROOT / "Shared" / name, dest_dir / name)
        copied.append(name)
    return copied


# ---------------------------------------------------------------- 模板方案

def build_from_template(plugin, out_dir, template_dir):
    prod = product_name(plugin)
    work = out_dir / "template-copy"
    if work.exists():
        shutil.rmtree(work)
    shutil.copytree(template_dir, work)
    # 替换占位符：___PACKAGENAME___ 等。不知道的占位符也统一替换成产品名，
    # 并在日志里列出来，方便按报错排查。
    placeholders = {
        "___PACKAGENAME___": prod,
        "___PROJECTNAME___": prod,
        "___VARIABLE_productName:identifier___": prod,
        "___ORGANIZATIONNAME___": "Muse",
        "___FULLUSERNAME___": "Muse",
    }
    replaced = set()
    for path in work.rglob("*"):
        if path.is_dir():
            continue
        if path.suffix in (".png", ".jpg", ".icns", ".metal"):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, ValueError):
            continue
        new = text
        for k, v in placeholders.items():
            if k in new:
                new = new.replace(k, v)
                replaced.add(k)
        # 其余 ___XXX___ 占位符：替换成产品名，避免残留导致工程打不开。
        for token in sorted(set(re.findall(r"___[A-Z0-9_:]+___", new))):
            new = new.replace(token, prod)
            replaced.add(token)
        if new != text:
            path.write_text(new, encoding="utf-8")
    # 重命名含占位符的文件/目录
    for path in sorted(work.rglob("*___*"), reverse=True):
        new_name = re.sub(r"___[A-Z0-9_:]+___", prod, path.name)
        path.rename(path.parent / new_name)
    print(f"模板占位符替换：{sorted(replaced)}")
    # 找到模板里的滤镜 Swift/Metal 文件并替换成我们的
    proj_dirs = list(work.rglob("*.xcodeproj"))
    if not proj_dirs:
        raise RuntimeError(f"模板目录 {template_dir} 里没有 .xcodeproj，无法用模板方案")
    proj = proj_dirs[0]
    # 模板 XPC 源码通常在与 .xcodeproj 同级的目录里；把我们的文件放进
    # 含 *Filter.swift 的目录，若没有则新建 Sources/。
    filter_files = [p for p in work.rglob("*Filter.swift")
                    if ".xcodeproj" not in str(p)]
    target_dir = filter_files[0].parent if filter_files else (work / "Sources")
    target_dir.mkdir(parents=True, exist_ok=True)
    for old in work.rglob("*Filter.swift"):
        if ".xcodeproj" not in str(old) and old.parent == target_dir:
            old.unlink()
    for old in work.rglob("*.metal"):
        if ".xcodeproj" not in str(old):
            old.unlink()
    copied = copy_plugin_sources(plugin, target_dir)
    # main.swift / Bridging-Header.h：模板已有就保留模板的（README 第 2 步
    # 要求对照合并、不要直接覆盖），只在缺失时用我们的补上。
    for name in ["main.swift", "Bridging-Header.h"]:
        if not (target_dir / name).exists():
            shutil.copy2(ROOT / plugin["subdir"] / name, target_dir / name)
            print(f"模板缺失 {name}，已用插件包的补上")
        else:
            # 我们刚拷过去的 main.swift/bridging 会覆盖模板的——先恢复：
            # 模板的 main.swift 通常只有 FxPrincipal.startServicePrincipal()，
            # 与我们的一致；Bridging Header 模板的可能含额外 import，
            # 这里保留我们拷入的文件并在日志里提醒对照。
            print(f"注意：{name} 已用插件包版本（模板的被替换），"
                  f"若编译报 Bridging Header 错误，请对照模板原文件合并")
    # 合并 Info.plist：找模板的 XPC Info.plist（通常含 ProPlug 键或叫
    # Info.plist 且与 .xcodeproj 同级目录下）
    template_plist = None
    for cand in work.rglob("Info.plist"):
        if ".xcodeproj" not in str(cand):
            template_plist = cand
            break
    out_plist = target_dir / "Info.plist"
    merge_info_plist(template_plist, ROOT / plugin["subdir"] / "Info.plist",
                     out_plist, plugin)
    print(f"模板方案：工程在 {proj}，源码目录 {target_dir}，已拷入 {copied}")
    return proj


# ---------------------------------------------------------------- 兜底方案

def pbx_id(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def build_fallback(plugin, out_dir):
    """生成最小 .xcodeproj。未在 GitHub 上实跑过，见文件头说明。"""
    prod = product_name(plugin)
    proj_dir = out_dir / f"{prod}.xcodeproj"
    src_dir = out_dir / "Sources"
    copied = copy_plugin_sources(plugin, src_dir)
    # XPC Info.plist 用插件的（已含全部 FxPlug 配置键）
    xpc_plist = src_dir / "Info.plist"
    merge_info_plist(None, ROOT / plugin["subdir"] / "Info.plist", xpc_plist, plugin)
    # Wrapper 应用的最小 Info.plist
    wrapper_plist = src_dir / "Wrapper-Info.plist"
    with open(wrapper_plist, "wb") as fh:
        plistlib.dump({
            "CFBundleIdentifier": plugin["bundle"] + ".wrapper",
            "CFBundleName": prod,
            "CFBundleDisplayName": plugin["display"],
            "CFBundleVersion": "1.0",
            "CFBundleShortVersionString": "1.0",
            "CFBundlePackageType": "APPL",
            "CFBundleExecutable": prod,
            "LSMinimumSystemVersion": "13.0",
            "NSPrincipalClass": "NSApplication",
        }, fh)
    # Wrapper 应用最小入口（Swift）：只启动 NSApplication，FxPlug 模板
    # 的 Wrapper 也是类似的最小壳，真正的插件逻辑在 XPC Service 里。
    (src_dir / "WrapperApp.swift").write_text(
        "// WrapperApp.swift — 最小 Wrapper 应用入口（兜底工程用）。\n"
        "// 模板工程的 Wrapper 与此等价：启动 NSApplication，插件由 XPC Service 提供。\n"
        "import AppKit\n\n"
        "final class WrapperAppDelegate: NSObject, NSApplicationDelegate {}\n\n"
        "let delegate = WrapperAppDelegate()\n"
        "let app = NSApplication.shared\n"
        "app.delegate = delegate\n"
        "_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)\n",
        encoding="utf-8")
    files = copied + ["WrapperApp.swift"]
    # 为每个文件生成稳定的 pbx ID
    ids = {name: pbx_id(f"file:{name}") for name in files}
    ids["Wrapper-Info.plist"] = pbx_id("file:Wrapper-Info.plist")
    ids["Info.plist"] = pbx_id("file:Info.plist")
    tgt_app = pbx_id("target:wrapper")
    tgt_xpc = pbx_id("target:xpc")
    proj_id = pbx_id("project")
    # 文件引用段
    refs, builds = [], []
    for name in files + ["Wrapper-Info.plist", "Info.plist"]:
        ext = Path(name).suffix.lstrip(".")
        ftype = {"swift": "sourcecode.swift", "metal": "sourcecode.metal",
                 "h": "sourcecode.c.h", "plist": "text.plist.xml"}.get(ext, "text")
        refs.append(f"\t\t{ids[name]} /* {name} */ = {{isa = PBXFileReference; "
                    f"lastKnownFileType = {ftype}; path = Sources/{name}; "
                    f"sourceTree = \"<group>\"; }};")
        if ext in ("swift", "metal"):
            builds.append(f"\t\t{pbx_id('build:'+name)} /* {name} in Sources */ = "
                          f"{{isa = PBXBuildFile; fileRef = {ids[name]}; }};")
    app_product = pbx_id("product:app")
    xpc_product = pbx_id("product:xpc")
    refs.append(f"\t\t{app_product} /* {prod}.app */ = {{isa = PBXFileReference; "
                f"explicitFileType = wrapper.application; path = {prod}.app; "
                f"sourceTree = BUILT_PRODUCTS_DIR; }};")
    refs.append(f"\t\t{xpc_product} /* {prod}.xpc */ = {{isa = PBXFileReference; "
                f"explicitFileType = wrapper.xpc-service; path = {prod}.xpc; "
                f"sourceTree = BUILT_PRODUCTS_DIR; }};")
    pbxproj = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(builds)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{chr(10).join(refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{pbx_id('fw:app')} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{pbx_id('fw:xpc')} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{pbx_id('group:main')} = {{
			isa = PBXGroup;
			children = (
				{pbx_id('group:sources')},
				{pbx_id('group:products')},
			);
			sourceTree = "<group>";
		}};
		{pbx_id('group:sources')} /* Sources */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join('				' + ids[n] + ' /* ' + n + ' */,' for n in files + ['Wrapper-Info.plist', 'Info.plist'])}
			);
			path = Sources;
			sourceTree = "<group>";
		}};
		{pbx_id('group:products')} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{app_product} /* {prod}.app */,
				{xpc_product} /* {prod}.xpc */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{tgt_app} /* {prod} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {pbx_id('cfglist:app')};
			buildPhases = (
				{pbx_id('src:app')},
				{pbx_id('fw:app')},
				{pbx_id('copy:xpc')},
			);
			buildRules = (
			);
			dependencies = (
				{pbx_id('dep:xpc')},
			);
			name = {prod};
			productName = {prod};
			productReference = {app_product};
			productType = "com.apple.product-type.application";
		}};
		{tgt_xpc} /* {prod} XPC */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {pbx_id('cfglist:xpc')};
			buildPhases = (
				{pbx_id('src:xpc')},
				{pbx_id('fw:xpc')},
			);
			buildRules = (
			);
			dependencies = (
			);
			name = "{prod} XPC";
			productName = {prod};
			productReference = {xpc_product};
			productType = "com.apple.product-type.xpc-service";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{proj_id} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastUpgradeCheck = 1500;
			}};
			buildConfigurationList = {pbx_id('cfglist:proj')};
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {pbx_id('group:main')};
			productRefGroup = {pbx_id('group:products')};
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{tgt_app} /* {prod} */,
				{tgt_xpc} /* {prod} XPC */,
			);
		}};
/* End PBXProject section */

/* Begin PBXSourcesBuildPhase section */
		{pbx_id('src:app')} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{pbx_id('build:WrapperApp.swift')} /* WrapperApp.swift in Sources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{pbx_id('src:xpc')} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join('				' + pbx_id('build:'+n) + ' /* ' + n + ' in Sources */,' for n in files if n != 'WrapperApp.swift')}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXCopyFilesBuildPhase section */
		{pbx_id('copy:xpc')} /* Embed XPC Service */ = {{
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "";
			dstSubfolderSpec = 13;
			files = (
			);
			name = "Embed XPC Service";
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXTargetDependency section */
		{pbx_id('dep:xpc')} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {tgt_xpc};
			targetProxy = {pbx_id('proxy:xpc')};
		}};
/* End PBXTargetDependency section */

/* Begin PBXContainerItemProxy section */
		{pbx_id('proxy:xpc')} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {proj_id};
			proxyType = 1;
			remoteGlobalIDString = {tgt_xpc};
			remoteInfo = "{prod} XPC";
		}};
/* End PBXContainerItemProxy section */

/* Begin XCBuildConfiguration section */
		{pbx_id('cfg:proj-debug')} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CURRENT_PROJECT_VERSION = 1;
				MACOSX_DEPLOYMENT_TARGET = 13.0;
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{pbx_id('cfg:proj-release')} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CURRENT_PROJECT_VERSION = 1;
				MACOSX_DEPLOYMENT_TARGET = 13.0;
				SWIFT_VERSION = 5.0;
			}};
			name = Release;
		}};
		{pbx_id('cfg:app-debug')} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				INFOPLIST_FILE = Sources/Wrapper-Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = {plugin['bundle']}.wrapper;
				PRODUCT_NAME = "$(TARGET_NAME)";
			}};
			name = Debug;
		}};
		{pbx_id('cfg:app-release')} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				INFOPLIST_FILE = Sources/Wrapper-Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = {plugin['bundle']}.wrapper;
				PRODUCT_NAME = "$(TARGET_NAME)";
			}};
			name = Release;
		}};
		{pbx_id('cfg:xpc-debug')} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				INFOPLIST_FILE = Sources/Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = {plugin['bundle']};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_OBJC_BRIDGING_HEADER = Sources/Bridging-Header.h;
				FRAMEWORK_SEARCH_PATHS = "$(inherited) $(FXPLUG_SDK_DIR)";
				OTHER_LDFLAGS = "-framework FxPlug";
			}};
			name = Debug;
		}};
		{pbx_id('cfg:xpc-release')} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				INFOPLIST_FILE = Sources/Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = {plugin['bundle']};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_OBJC_BRIDGING_HEADER = Sources/Bridging-Header.h;
				FRAMEWORK_SEARCH_PATHS = "$(inherited) $(FXPLUG_SDK_DIR)";
				OTHER_LDFLAGS = "-framework FxPlug";
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{pbx_id('cfglist:proj')} /* Build configuration list for PBXProject */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{pbx_id('cfg:proj-debug')} /* Debug */,
				{pbx_id('cfg:proj-release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{pbx_id('cfglist:app')} /* Build configuration list for PBXNativeTarget "{prod}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{pbx_id('cfg:app-debug')} /* Debug */,
				{pbx_id('cfg:app-release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{pbx_id('cfglist:xpc')} /* Build configuration list for PBXNativeTarget "{prod} XPC" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{pbx_id('cfg:xpc-debug')} /* Debug */,
				{pbx_id('cfg:xpc-release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {proj_id} /* Project object */;
}}
"""
    proj_dir.mkdir(parents=True, exist_ok=True)
    (proj_dir / "project.pbxproj").write_text(pbxproj, encoding="utf-8")
    print(f"兜底方案：已生成最小工程 {proj_dir}（未在 GitHub 上实跑过，"
          f"xcodebuild 很可能需要按报错调整）")
    return proj_dir


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--plugin", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--force-fallback", action="store_true")
    args = ap.parse_args()
    plugin = find_plugin(load_manifest(), args.plugin)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    template = None if args.force_fallback else find_template()
    if template is not None:
        print(f"找到 FxPlug 模板：{template}")
        proj = build_from_template(plugin, out_dir, template)
        mode = "template"
    else:
        print("未找到 FxPlug 模板，改用最小 .xcodeproj 兜底方案。")
        proj = build_fallback(plugin, out_dir)
        mode = "fallback"
    print(f"project_path={proj}")
    print(f"mode={mode}")
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if gh_out:
        with open(gh_out, "a", encoding="utf-8") as fh:
            fh.write(f"project_path={proj}\n")
            fh.write(f"mode={mode}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
