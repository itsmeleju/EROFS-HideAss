#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/post-fs-data.sh
MODDIR=${0%/*}
. "$MODDIR/common.sh" || exit 1

check_deps
[ "$HAS_NOMOUNT" -eq 0 ] && [ "$HAS_ZYGISK" -eq 0 ] && exit 0

cleanup_leaks
sync_unhidden_targets >/dev/null 2>&1
sh "$MODDIR/hide.sh" >/dev/null 2>&1
