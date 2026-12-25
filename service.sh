#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/service.sh
# Fast late-boot persistence: exits wait loop immediately once NoMount driver responds.

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss
. "$MODDIR/common.sh" || exit 1

i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$i" -lt 30 ]; do
    sleep 2
    i=$((i + 1))
done

# Probe via CLI (supports NoMount v2.4.0+ Built-in without /dev/nomount)
j=0
while ! probe_nm_driver && [ "$j" -lt 15 ]; do
    sleep 2
    j=$((j + 1))
done

check_deps
ZYG_CHANGED=0
check_zygisk_update && ZYG_CHANGED=1

cleanup_leaks
SKIP_NM_RELOAD=1 sync_unhidden_targets >/dev/null 2>&1 || true

if [ "$ZYG_CHANGED" -eq 1 ] || [ "$NM_READY" -eq 1 ]; then
    # Single module tree rebuild + reload, then assert explicit VFS rules on top
    sync_nomount_module >/dev/null 2>&1 || true
    SKIP_NM_RELOAD=1 sh "$MODDIR/hide.sh" >/dev/null 2>&1 || true
    [ -f "$MODDIR/overlay.sh" ] && SKIP_NM_RELOAD=1 sh "$MODDIR/overlay.sh" apply >/dev/null 2>&1 || true
fi
