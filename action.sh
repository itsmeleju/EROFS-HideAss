#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/action.sh

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss

echo "=========================================="
echo "  🛡️  EROFS-HideAss :: Live Action"
echo "=========================================="

. "$MODDIR/common.sh" || {
    echo "❌ [ERROR] Missing common.sh"
    echo "👉 Re-flash EROFS-HideAss.zip & reboot."
    exit 1
}

check_deps
echo "🔌 NoMount: $([ "$HAS_NOMOUNT" -eq 1 ] && echo "✅ Active" || echo "❌ Missing") | Zygisk: $([ "$HAS_ZYGISK" -eq 1 ] && echo "✅ $ZYGISK_NAME" || echo "❌ Missing")"

if [ "$HAS_NOMOUNT" -eq 0 ] && [ "$HAS_ZYGISK" -eq 0 ]; then
    echo "------------------------------------------"
    echo "❌ [ERROR] NoMount & Zygisk/ReZygisk missing!"
    echo "👉 Install NoMount + Zygisk/ReZygisk, then reboot."
    exit 1
fi

# Clean any stray mounts or temps
cleanup_leaks

# Sync any paths user deleted from hide.txt
sync_unhidden_targets

# Check if both hide.txt and HIDE_PATHS are empty
TARGETS="$(collect_targets)"
if [ -z "$TARGETS" ]; then
    echo "------------------------------------------"
    echo "⚠️ [EMPTY LIST] No paths configured yet!"
    echo "📋 To-Do Guide:"
    echo "   1. Open: /data/adb/modules/EROFS-HideAss/hide.txt"
    echo "   2. Add one file or folder path per line."
    echo "   3. Tap Action again to hide instantly (no reboot)."
    echo "=========================================="
    exit 0
fi

echo "------------------------------------------"
echo "🚀 Applying real-time hide rules..."
sh "$MODDIR/hide.sh"

# Final leak verification
LEAKS="$(grep -cE 'EROFS-HideAss|strong_vault|backup_vault' /proc/mounts 2>/dev/null || echo 0)"
echo "------------------------------------------"
echo "🔒 Mount Leaks: $LEAKS (0 = Undetected)"
echo "⚡ Status: Active NOW in real time (no reboot needed)."
echo "👉 Edit hide.txt anytime & tap Action to update."
echo "=========================================="
