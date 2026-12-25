#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/hide.sh
# Keep HIDE_PATHS empty by default; edit hide.txt or use WebUI instead.

HIDE_PATHS=''

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss
. "$MODDIR/common.sh" || exit 1

if ! acquire_lock; then
    echo "[INFO] Another hide sync is already running."
    exit 0
fi
trap 'release_lock' EXIT INT TERM

probe_nm_driver >/dev/null 2>&1 || true
cleanup_leaks
TARGETS="$(collect_targets)"
[ -z "$TARGETS" ] && exit 0

# Refresh NoMount module tree first unless caller batches it once (service.sh / action.sh)
[ "${SKIP_NM_RELOAD:-0}" != "1" ] && sync_nomount_module >/dev/null 2>&1 || true

printf '%s\n' "$TARGETS" | while IFS= read -r target; do
    [ -n "$target" ] || continue
    hide_target "$target"
done
