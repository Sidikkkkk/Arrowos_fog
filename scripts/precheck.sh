#!/usr/bin/env bash
# ==============================================================================
# Pre-flight Validator for ArrowOS-HK (arrow-13.1_ext) Redmi 10C (fog) Bringup
# Runs locally (even on Android/ARM64) or on VPS before repo sync/build.
# Usage: ./scripts/precheck.sh [--online]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ONLINE=0

if [[ "${1:-}" == "--online" ]]; then
    ONLINE=1
fi

cd "$ROOT_DIR"

pass() { printf '\033[1;32m[PASS]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[FAIL]\033[0m %s\n' "$*" >&2; exit 1; }

# 1. Shell script syntax checks
for shfile in build.sh scripts/setup_vps.sh scripts/precheck.sh device/xiaomi/fog/vendorsetup.sh; do
    [[ -f "$shfile" ]] || fail "Missing script: $shfile"
    bash -n "$shfile" || fail "Bash syntax error in $shfile"
done
pass "All shell scripts passed bash -n"

# 2. XML validation
python3 - <<'PY'
import pathlib, sys, xml.etree.ElementTree as ET
xml_files = sorted(pathlib.Path('.').rglob('*.xml'))
if not xml_files:
    print("No XML files found", file=sys.stderr)
    sys.exit(1)
bad = []
for p in xml_files:
    try:
        ET.parse(p)
    except Exception as e:
        bad.append((str(p), str(e)))
if bad:
    for f, err in bad:
        print(f"XML ERROR: {f}: {err}", file=sys.stderr)
    sys.exit(1)
print(f"OK: {len(xml_files)} XML files parsed cleanly.")
PY
pass "All XML files valid"

# 3. Verify all local file references in device.mk and BoardConfig.mk exist
python3 - <<'PY'
import pathlib, re, sys
dev = pathlib.Path("device/xiaomi/fog")
checks = [
    ("device.mk", r'\$\(LOCAL_PATH\)/([^:\s,]+)'),
    ("BoardConfig.mk", r'\$\(DEVICE_PATH\)/([^\s:]+)'),
]
missing = []
for fname, pat in checks:
    txt = (dev / fname).read_text()
    for m in re.findall(pat, txt):
        if not (dev / m).exists():
            missing.append(f"{fname}: {m}")
if missing:
    for item in missing:
        print(f"MISSING PATH: {item}", file=sys.stderr)
    sys.exit(1)
print("OK: All $(LOCAL_PATH) and $(DEVICE_PATH) references exist.")
PY
pass "All local device.mk / BoardConfig.mk file paths exist"

# 4. Validate powerhint.json & prop value length (<= 91 bytes)
python3 - <<'PY'
import json, pathlib, sys
data = json.load(open("device/xiaomi/fog/configs/powerhint.json"))
nodes = {n["Name"]: set(n["Values"]) for n in data["Nodes"]}
for idx, act in enumerate(data["Actions"]):
    if act["Node"] not in nodes or act["Value"] not in nodes[act["Node"]]:
        print(f"POWERHINT ERROR at action #{idx}: {act}", file=sys.stderr)
        sys.exit(1)
for p in sorted(pathlib.Path("device/xiaomi/fog/configs/props").glob("*.prop")):
    seen = {}
    for i, line in enumerate(p.read_text().splitlines(), 1):
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = s.split("=", 1)
        k_clean = k.rstrip("?")
        if len(v.encode("utf-8")) > 91:
            print(f"PROP TOO LONG: {p}:{i} {k} ({len(v.encode('utf-8'))}B > 91B)", file=sys.stderr)
            sys.exit(1)
        if k_clean in seen:
            print(f"DUPLICATE PROP: {p}:{i} {k_clean}", file=sys.stderr)
            sys.exit(1)
        seen[k_clean] = i
print("OK: powerhint.json & all *.prop files validated cleanly.")
PY
pass "powerhint.json & *.prop files valid"

# 5. ArrowOS-HK tree invariants
[[ -f "device/xiaomi/fog/arrow_fog.mk" ]] || fail "Missing arrow_fog.mk"
[[ ! -f "device/xiaomi/fog/lineage_fog.mk" ]] || fail "Stale lineage_fog.mk still present"
[[ ! -d "device/xiaomi/fog/overlay/LineageSDKFog" ]] || fail "Stale LineageSDKFog overlay still present"
[[ ! -d "device/xiaomi/fog/overlay/ApertureFog" ]] || fail "Stale ApertureFog overlay still present"

grep -q 'vendor/arrow/config/common.mk' device/xiaomi/fog/arrow_fog.mk || fail "arrow_fog.mk missing vendor/arrow/config/common.mk"
grep -q 'PRODUCT_NAME := arrow_fog' device/xiaomi/fog/arrow_fog.mk || fail "arrow_fog.mk missing PRODUCT_NAME := arrow_fog"
grep -q 'arrow_fog.mk' device/xiaomi/fog/AndroidProducts.mk || fail "AndroidProducts.mk missing arrow_fog.mk"
grep -q 'TARGET_FORCE_PREBUILT_KERNEL := true' device/xiaomi/fog/BoardConfig.mk || fail "BoardConfig.mk missing TARGET_FORCE_PREBUILT_KERNEL"
grep -q 'TARGET_PREBUILT_KERNEL := \$(KERNEL_PATH)/Image' device/xiaomi/fog/BoardConfig.mk || fail "BoardConfig.mk missing TARGET_PREBUILT_KERNEL"
grep -q 'TARGET_KERNEL_VERSION := 4.19' device/xiaomi/fog/BoardConfig.mk || fail "BoardConfig.mk missing TARGET_KERNEL_VERSION"
grep -q 'ARROW_GAPPS' device/xiaomi/fog/BoardConfig.mk || fail "BoardConfig.mk missing ARROW_GAPPS check"
grep -q 'device/qcom/sepolicy_vndr-legacy-um/SEPolicy.mk' device/xiaomi/fog/BoardConfig.mk || fail "BoardConfig.mk missing ArrowOS sepolicy_vndr-legacy-um"
grep -q 'device/xiaomi/fog-kernel/vendor-modules' device/xiaomi/fog/device.mk || fail "device.mk missing prebuilt vendor-modules copy"
grep -q 'AntHalService' device/xiaomi/fog/device.mk || fail "device.mk missing AntHalService"
! grep -q 'AntHalService-Soong' device/xiaomi/fog/device.mk || fail "device.mk still has Lineage-only AntHalService-Soong"
! grep -rnI -E 'vendor/lineage|lineage_fog|LineageSDKFog|ApertureFog' device/xiaomi/fog/ || fail "Found stale Lineage references in device/xiaomi/fog"
grep -q 'prebuilt-with-sdcardfs' local_manifests/fog.xml || fail "local_manifests/fog.xml missing prebuilt-with-sdcardfs"
pass "All ArrowOS-HK device tree invariants passed"

# 5. Optional live remote check (uses raw.githubusercontent.com / git ls-remote to avoid API rate limits)
if [[ "$ONLINE" == "1" ]]; then
    python3 - <<'PY'
import subprocess, sys, xml.etree.ElementTree as ET
root = ET.parse('local_manifests/fog.xml').getroot()
remotes = {r.attrib['name']: r.attrib['fetch'].rstrip('/') for r in root.findall('remote')}
targets = [
    ("https://github.com/ArrowOS-HK/android_manifest.git", "arrow-13.1_ext"),
]
for proj in root.findall('project'):
    base = remotes[proj.attrib['remote']]
    repo_url = f"{base}/{proj.attrib['name']}.git"
    targets.append((repo_url, proj.attrib['revision']))

for url, rev in targets:
    res = subprocess.run(
        ["git", "ls-remote", "--heads", url, rev],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=20
    )
    if res.returncode != 0 or not res.stdout.strip():
        print(f"REMOTE CHECK FAILED: {url} @ {rev}\n{res.stderr}", file=sys.stderr)
        sys.exit(1)
    sha = res.stdout.strip().split()[0][:10]
    print(f"OK [{sha}]: {url} @ {rev}")
PY
    pass "All remote Git repositories & branches verified live"
fi

echo "All precheck tests passed!"
