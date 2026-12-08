#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""根据 workflow_dispatch 输入选择要编译的插件，输出 GitHub Actions matrix。

用法（本地）：
    python3 scripts/select-plugins.py --filter all
    python3 scripts/select-plugins.py --filter muse-glitch,muse-infinitezoom
    python3 scripts/select-plugins.py --filter "glitch"        # 按 slug/显示名子串匹配
在 GitHub Actions 里：若环境变量 GITHUB_OUTPUT 存在，把 matrix 写进去，
否则只打印 JSON 到 stdout。
"""
import argparse
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_manifest():
    with open(ROOT / "plugins.json", encoding="utf-8") as fh:
        data = json.load(fh)
    return data["plugins"]


def select(plugins, filt):
    filt = (filt or "all").strip()
    if filt.lower() in ("all", "*", ""):
        return plugins
    wanted = [s.strip().lower() for s in filt.split(",") if s.strip()]
    chosen, unknown = [], []
    for w in wanted:
        exact = [p for p in plugins if p["slug"] == w]
        if exact:
            hits = exact
        else:
            hits = [p for p in plugins
                    if w in p["slug"] or w in p["display"].lower()]
        if not hits:
            unknown.append(w)
        for p in hits:
            if p not in chosen:
                chosen.append(p)
    if unknown:
        print("未知插件: " + ", ".join(unknown), file=sys.stderr)
        print("可选 slug: " + ", ".join(p["slug"] for p in plugins), file=sys.stderr)
        raise SystemExit(2)
    return chosen


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--filter", default=os.environ.get("PLUGIN_FILTER", "all"))
    args = ap.parse_args()
    chosen = select(load_manifest(), args.filter)
    matrix = {"include": [
        {"slug": p["slug"], "display": p["display"], "kind": p["kind"],
         "subdir": p["subdir"], "bundle": p["bundle"]}
        for p in chosen
    ]}
    out = json.dumps(matrix)
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if gh_out:
        with open(gh_out, "a", encoding="utf-8") as fh:
            fh.write(f"matrix={out}\n")
            fh.write(f"count={len(chosen)}\n")
    print(out)
    print(f"已选 {len(chosen)} 个插件: " + ", ".join(p['slug'] for p in chosen),
          file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
