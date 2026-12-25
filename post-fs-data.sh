#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/post-fs-data.sh
# Early boot sync before Zygote spawns app processes

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss
. "$MODDIR/common.sh" || exit 1

check_deps
check_zygisk_update >/dev/null 2>&1 || true
cleanup_leaks

SKIP_NM_RELOAD=1 sync_unhidden_targets >/dev/null 2>&1 || true
[ "$NM_READY" -eq 1 ] && sync_nomount_module >/dev/null 2>&1 || true
SKIP_NM_RELOAD=1 sh "$MODDIR/hide.sh" >/dev/null 2>&1 || true

if [ "$NM_READY" -eq 1 ] && [ -f "$MODDIR/overlay.sh" ]; then
    SKIP_NM_RELOAD=1 sh "$MODDIR/overlay.sh" apply >/dev/null 2>&1 || true
fi
