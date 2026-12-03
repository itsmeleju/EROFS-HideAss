#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/service.sh
MODDIR=${0%/*}
. "$MODDIR/common.sh" || exit 1

sleep 2
check_deps
[ "$HAS_NOMOUNT" -eq 0 ] && [ "$HAS_ZYGISK" -eq 0 ] && exit 0

cleanup_leaks
sh "$MODDIR/hide.sh" >/dev/null 2>&1
