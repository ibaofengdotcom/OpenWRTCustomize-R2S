#!/usr/bin/env python3
"""Preflight and apply the source customizations without running OpenWrt make."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
BUNDLED_PACKAGES = ("packages/luci-app-nft-qos", "services/r2s-fan")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def checked_path(root, relative):
    path = root
    for part in Path(relative).parts:
        if part in (".", "..", "/"):
            raise ValueError(f"不安全的路径: {relative}")
        path = path / part
        if path.is_symlink():
            raise ValueError(f"不写入符号链接: {path}")
    return path


def snapshot(directory):
    if not directory.is_dir():
        raise ValueError(f"不是目录: {directory}")
    result = {}
    for path in sorted(directory.rglob("*")):
        mode = path.lstat().st_mode
        key = path.relative_to(directory).as_posix()
        if stat.S_ISREG(mode):
            result[key] = ("file", sha(path.read_bytes()), mode & 0o111)
        elif stat.S_ISDIR(mode):
            result[key] = ("dir",)
        else:
            raise ValueError(f"包内存在符号链接或特殊文件: {path}")
    return result


def prepare_patch(root, spec):
    rel = Path(spec["root"]) / spec["path"]
    path = checked_path(root, rel)
    if not path.is_file():
        raise ValueError(f"缺少源文件: {rel}；请先安装对应 feeds")
    before = path.read_bytes()
    digest = sha(before)
    if digest == spec["after"]:
        print(f"已应用：{rel}")
        return None
    steps = spec["steps"]
    start = next((i for i, step in enumerate(steps) if step["before"] == digest), None)
    if start is None:
        raise ValueError(f"文件与已验证的上游版本不同: {rel}；确认差异后再更新补丁")
    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.TemporaryDirectory(prefix="openwrt-patch-check-") as tmp:
        temp = Path(tmp) / spec["path"]
        temp.parent.mkdir(parents=True)
        temp.write_bytes(before)
        temp.chmod(mode)
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        for step in steps[start:]:
            if sha(temp.read_bytes()) != step["before"]:
                raise ValueError(f"补丁输入校验失败: {rel}")
            patch = HERE / "patches" / step["patch"]
            subprocess.run(["git", "apply", "--whitespace=nowarn", str(patch)], cwd=tmp, env=env, check=True)
        after = temp.read_bytes()
    if sha(after) != spec["after"]:
        raise ValueError(f"补丁输出校验失败: {rel}")
    print(f"待应用：{rel}")
    return path, before, after, mode


def write_atomic(path, data, mode):
    fd, name = tempfile.mkstemp(prefix=".openwrt-customize-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
        os.chmod(name, mode)
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)


def prepare_package(root, bundled):
    name = bundled.name
    expected = snapshot(bundled)
    for pattern in (f"package/feeds/*/{name}", f"feeds/*/applications/{name}"):
        matches = sorted(root.glob(pattern))
        if matches:
            raise ValueError(f"feeds 已提供同名包: {matches[0].relative_to(root)}；请先选择使用哪个版本")
    dest = checked_path(root, Path("package/local") / name)
    if dest.exists():
        if snapshot(dest) != expected:
            raise ValueError(f"已有包内容不同，不覆盖: {dest.relative_to(root)}")
        print(f"已安装：{dest.relative_to(root)}")
        return None
    print(f"待安装：{dest.relative_to(root)}")
    return dest


def install_package(bundled, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".openwrt-customize-", dir=dest.parent) as temp:
        staged = Path(temp) / dest.name
        shutil.copytree(bundled, staged)
        if dest.exists() or dest.is_symlink():
            raise ValueError(f"包目录在预检后出现: {dest}")
        staged.rename(dest)


def apply_all(root, do_apply):
    for required in ("include/toplevel.mk", "scripts/diffconfig.sh", "feeds/luci/luci.mk"):
        if not (root / required).is_file():
            raise ValueError(f"找不到 {required}；请检查 OPENWRT_DIR 并先完成 feeds update/install")
    if root == HERE or root.is_relative_to(HERE) or HERE.is_relative_to(root):
        raise ValueError("定制仓库与 OpenWrt 源码目录必须分开")
    print(f"OpenWrt：{root}")
    manifest = json.loads((HERE / "manifest.json").read_text())
    edits = [edit for spec in manifest["patches"] if (edit := prepare_patch(root, spec))]

    installs = []
    for source in BUNDLED_PACKAGES:
        bundled = HERE / source
        dest = prepare_package(root, bundled)
        if dest is not None:
            installs.append((bundled, dest))

    if not do_apply:
        print("预检通过，未修改 OpenWrt 源码。需要写入时加 --apply。")
        return
    applied = []
    installed = []
    try:
        for path, before, after, mode in edits:
            if path.read_bytes() != before:
                raise ValueError(f"文件在预检后发生了变化: {path}")
            write_atomic(path, after, mode)
            applied.append((path, before, after, mode))
        for bundled, dest in installs:
            install_package(bundled, dest)
            installed.append((bundled, dest))
    except Exception:
        for path, before, after, mode in reversed(applied):
            if path.is_file() and path.read_bytes() == after:
                write_atomic(path, before, mode)
        for bundled, dest in reversed(installed):
            if not dest.is_symlink() and dest.is_dir() and snapshot(dest) == snapshot(bundled):
                shutil.rmtree(dest)
        raise
    if edits or installs:
        print("应用完成。未读取或写入 .config，未下载或编译。")
    else:
        print("定制已全部就绪，无需修改。")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="实际写入；不传时仅预检")
    args = parser.parse_args()
    try:
        override = os.environ.get("OPENWRT_DIR")
        if override is not None and not override.strip():
            raise ValueError("OPENWRT_DIR 不能为空")
        root = Path(override if override is not None else Path.home() / "openwrt").expanduser().resolve(strict=True)
        if not root.is_dir():
            raise ValueError(f"不是目录: {root}")
        fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX if args.apply else fcntl.LOCK_SH)
            apply_all(root, args.apply)
        finally:
            os.close(fd)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"停止：{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
