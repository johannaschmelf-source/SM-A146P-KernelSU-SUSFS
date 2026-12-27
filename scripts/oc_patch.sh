#!/usr/bin/env bash
# OC patch for SM-A146P (MT6833): GPU 1068MHz unlock + CPU 2.4GHz (B24G bin) + voltage ceilings.
# Applies to the overlaid Binary-L source tree. Robust, anchor-counted; fails loudly if anchors drift.
set -euo pipefail

SRC="${1:?usage: oc_patch.sh <WORK_DIR/src>}"
KDM="$SRC/kernel/kernel_device_modules-6.6"
GPU="$KDM/drivers/gpu/mediatek/gpufreq/v2_legacy/gpufreq_mt6833.c"
CPUC="$KDM/drivers/misc/mediatek/cpufreq_v2/src/plat_k6833/mtk_cpufreq_platform.c"
CPUH="$KDM/drivers/misc/mediatek/cpufreq_v2/src/plat_k6833/mtk_cpufreq_platform.h"

for f in "$GPU" "$CPUC" "$CPUH"; do
  [ -f "$f" ] || { echo "::error::OC patch: missing source file $f"; exit 1; }
done

echo "=== [1/3] GPU: unlock signed OPP 0..10 (up to 1068 MHz) ==="
n=$(grep -c 'g_gpu.segment_upbound = 11;' "$GPU" || true)
[ "$n" = "1" ] || { echo "::error::GPU anchor 'segment_upbound = 11;' count=$n (expected 1)"; exit 1; }
sed -i 's|g_gpu.segment_upbound = 11;|g_gpu.segment_upbound = 0; /* OC: expose signed OPP up to 1068MHz */|' "$GPU"

echo "=== [2/3] CPU: force B24G (2.4 GHz) bin selection ==="
n=$(grep -c 'return lv;' "$CPUC" || true)
[ "$n" = "1" ] || { echo "::error::CPU anchor 'return lv;' count=$n (expected 1)"; exit 1; }
perl -0777 -i -pe 's|\treturn lv;|\tlv = CPU_LEVEL_2; /* OC: force B24G 2.4GHz bin */\n\treturn lv;|' "$CPUC"

echo "=== [3/3] CPU: raise Vproc/Vsram ceilings so 2.4GHz (code104=1.05V) is not clamped ==="
nv=$(grep -cE '#define[[:space:]]+MAX_VPROC_VOLT[[:space:]]+100000' "$CPUH" || true)
ns=$(grep -cE '#define[[:space:]]+MAX_VSRAM_VOLT[[:space:]]+100000' "$CPUH" || true)
[ "$nv" = "1" ] || { echo "::error::MAX_VPROC_VOLT anchor count=$nv (expected 1)"; exit 1; }
[ "$ns" = "1" ] || { echo "::error::MAX_VSRAM_VOLT anchor count=$ns (expected 1)"; exit 1; }
sed -i -E 's|(#define[[:space:]]+MAX_VPROC_VOLT[[:space:]]+)100000|\1110000|' "$CPUH"
sed -i -E 's|(#define[[:space:]]+MAX_VSRAM_VOLT[[:space:]]+)100000|\1120000|' "$CPUH"

echo "=== verification ==="
grep -n 'segment_upbound = 0;' "$GPU"
grep -n 'CPU_LEVEL_2; /\* OC' "$CPUC"
grep -nE '#define[[:space:]]+MAX_V(PROC|SRAM)_VOLT' "$CPUH"
echo "OC patch applied successfully."
