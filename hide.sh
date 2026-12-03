#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/hide.sh
# Keep HIDE_PATHS empty by default; edit hide.txt instead!

HIDE_PATHS=''

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss
. "$MODDIR/common.sh" || exit 1

TARGETS="$(collect_targets)"
[ -z "$TARGETS" ] && exit 0

printf '%s\n' "$TARGETS" | while IFS= read -r target; do
    [ -n "$target" ] || continue
    hide_target "$target"
done
