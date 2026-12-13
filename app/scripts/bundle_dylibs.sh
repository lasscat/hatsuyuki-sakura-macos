#!/usr/bin/env bash
# Bundle non-system (Homebrew) arm64 FFmpeg dylibs and their transitive
# dependencies into Hatsuyuki Sakura.app/Contents/Frameworks/, rewrite Mach-O
# install names to @executable_path/../Frameworks and @loader_path, verify zero
# external Homebrew paths remain, and ad-hoc codesign the bundle.
#
# Usage:
#   ./app/scripts/bundle_dylibs.sh [path/to/Hatsuyuki Sakura.app]
#
# Requires only built-in macOS tools (python3, otool, install_name_tool, lipo, codesign).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
APP_BUNDLE="${1:-$REPO_ROOT/build/app/Hatsuyuki Sakura.app}"

if [[ ! -d "$APP_BUNDLE/Contents/MacOS" ]]; then
    echo "Error: app bundle not found: $APP_BUNDLE" >&2
    exit 1
fi

EXEC_PATH="$APP_BUNDLE/Contents/MacOS/HatsuyukiSakura"
if [[ ! -f "$EXEC_PATH" ]]; then
    echo "Error: executable not found: $EXEC_PATH" >&2
    exit 1
fi

FRAMEWORKS_DIR="$APP_BUNDLE/Contents/Frameworks"
mkdir -p "$FRAMEWORKS_DIR"

/usr/bin/python3 - "$EXEC_PATH" "$FRAMEWORKS_DIR" <<'PY'
import os
import shutil
import stat
import subprocess
import sys

exec_path = os.path.abspath(sys.argv[1])
frameworks_dir = os.path.abspath(sys.argv[2])
exec_dir = os.path.dirname(exec_path)

FALLBACK_SEARCH_DIRS = [
    frameworks_dir,
    "/opt/homebrew/lib",
    "/opt/homebrew/opt/ffmpeg/lib",
    "/usr/local/lib",
]


def run(cmd):
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        sys.stderr.write(res.stdout)
        sys.stderr.write(res.stderr)
        sys.exit(res.returncode)


def check_output(cmd):
    return subprocess.check_output(cmd, text=True)


def is_system_dep(dep: str) -> bool:
    return dep.startswith("/System/") or dep.startswith("/usr/lib/")


def otool_id(path: str):
    lines = check_output(["otool", "-D", path]).splitlines()
    return lines[1].strip() if len(lines) >= 2 else None


def otool_deps(path: str):
    self_id = otool_id(path)
    lines = check_output(["otool", "-L", path]).splitlines()[1:]
    deps = []
    for line in lines:
        dep = line.strip().split(" (compatibility")[0]
        if self_id and dep == self_id:
            continue
        deps.append(dep)
    return deps


def otool_rpaths(path: str):
    lines = check_output(["otool", "-l", path]).splitlines()
    rpaths = []
    for i, line in enumerate(lines):
        if "cmd LC_RPATH" in line:
            for j in range(i + 1, min(i + 6, len(lines))):
                if "path " in lines[j]:
                    rp = lines[j].strip().split("path ", 1)[1].split(" (offset", 1)[0]
                    rpaths.append(rp)
                    break
    return rpaths


def resolve_dep(dep: str, loader_path: str, loader_rpaths):
    loader_dir = os.path.dirname(loader_path)
    if dep.startswith("@executable_path/"):
        cand = os.path.normpath(os.path.join(exec_dir, dep[len("@executable_path/"):]))
        if os.path.exists(cand):
            return cand
    elif dep.startswith("@loader_path/"):
        cand = os.path.normpath(os.path.join(loader_dir, dep[len("@loader_path/"):]))
        if os.path.exists(cand):
            return cand
    elif dep.startswith("@rpath/"):
        rel = dep[len("@rpath/"):]
        search = []
        for rp in loader_rpaths:
            rp_exp = rp.replace("@loader_path", loader_dir).replace("@executable_path", exec_dir)
            search.append(os.path.normpath(rp_exp))
        search.extend(FALLBACK_SEARCH_DIRS)
        for base in search:
            cand = os.path.join(base, rel)
            if os.path.exists(cand):
                return cand
    else:
        if os.path.exists(dep):
            return dep
    return None


def verify_arm64(path: str):
    archs = check_output(["lipo", "-archs", path]).strip().split()
    if archs != ["arm64"]:
        sys.exit(f"Error: non-pure-arm64 binary detected ({archs}): {path}")


verify_arm64(exec_path)

# Map realpath -> bundled SONAME (basename under Contents/Frameworks)
real_to_name = {}
# Map (source binary realpath) -> list of (raw_dep, resolved_real_path)
dep_edges = {}
queue = [exec_path]
visited = set()

while queue:
    cur = queue.pop(0)
    cur_real = os.path.realpath(cur)
    if cur_real in visited:
        continue
    visited.add(cur_real)
    rpaths = otool_rpaths(cur_real)
    edges = []
    for raw_dep in otool_deps(cur_real):
        if is_system_dep(raw_dep):
            continue
        resolved = resolve_dep(raw_dep, cur_real, rpaths)
        if not resolved:
            sys.exit(f"Error: could not resolve dependency '{raw_dep}' referenced by '{cur}'")
        dep_real = os.path.realpath(resolved)
        if dep_real == cur_real:
            continue
        if dep_real not in real_to_name:
            real_to_name[dep_real] = os.path.basename(raw_dep)
        edges.append((raw_dep, dep_real))
        if dep_real not in visited:
            queue.append(dep_real)
    dep_edges[cur_real] = edges

# Copy every discovered dylib into Contents/Frameworks/<soname>
bundled_paths = {}
for dep_real, soname in sorted(real_to_name.items(), key=lambda kv: kv[1]):
    dst = os.path.join(frameworks_dir, soname)
    if os.path.realpath(dst) != dep_real:
        shutil.copy2(dep_real, dst)
    mode = os.stat(dst).st_mode
    os.chmod(dst, mode | stat.S_IWUSR | stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)
    verify_arm64(dst)
    bundled_paths[dep_real] = dst

# Rewrite install names in the main executable
exec_real = os.path.realpath(exec_path)
exec_mode = os.stat(exec_path).st_mode
os.chmod(exec_path, exec_mode | stat.S_IWUSR)

for raw_dep, dep_real in dep_edges.get(exec_real, []):
    target = f"@executable_path/../Frameworks/{real_to_name[dep_real]}"
    if raw_dep != target:
        run(["install_name_tool", "-change", raw_dep, target, exec_path])

for rp in otool_rpaths(exec_path):
    if rp.startswith("/opt/homebrew") or rp.startswith("/usr/local"):
        run(["install_name_tool", "-delete_rpath", rp, exec_path])

# Rewrite install IDs and dependency names in every bundled dylib
for dep_real, dst in sorted(bundled_paths.items(), key=lambda kv: kv[1]):
    soname = real_to_name[dep_real]
    new_id = f"@loader_path/{soname}"
    if otool_id(dst) != new_id:
        run(["install_name_tool", "-id", new_id, dst])
    for raw_dep, child_real in dep_edges.get(dep_real, []):
        target = f"@loader_path/{real_to_name[child_real]}"
        if raw_dep != target:
            run(["install_name_tool", "-change", raw_dep, target, dst])
    for rp in otool_rpaths(dst):
        if rp.startswith("/opt/homebrew") or rp.startswith("/usr/local"):
            run(["install_name_tool", "-delete_rpath", rp, dst])

# Strict post-rewrite audit: zero external non-system paths allowed anywhere
all_targets = [exec_path] + sorted(bundled_paths.values())
bad_refs = []
for target in all_targets:
    for dep in otool_deps(target):
        if is_system_dep(dep):
            continue
        if target == exec_path and dep.startswith("@executable_path/../Frameworks/"):
            name = dep[len("@executable_path/../Frameworks/"):]
            if os.path.isfile(os.path.join(frameworks_dir, name)):
                continue
        if target != exec_path and dep.startswith("@loader_path/"):
            name = dep[len("@loader_path/"):]
            if os.path.isfile(os.path.join(frameworks_dir, name)):
                continue
        bad_refs.append((os.path.basename(target), dep))

if bad_refs:
    for bin_name, dep in bad_refs:
        print(f"ERROR: lingering external dependency in {bin_name}: {dep}", file=sys.stderr)
    sys.exit(1)

print(f"Bundled {len(bundled_paths)} pure arm64 dylibs into {frameworks_dir}")
PY

# Ad-hoc codesign every bundled dylib first, then deep-sign and verify the .app
for dylib in "$FRAMEWORKS_DIR"/*.dylib; do
    [[ -f "$dylib" ]] || continue
    codesign --force --sign - "$dylib" 2>/dev/null
done

codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Verified self-contained bundle signature: $APP_BUNDLE"
