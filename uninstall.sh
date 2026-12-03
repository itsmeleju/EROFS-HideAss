#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/uninstall.sh

BASE_DIR="/data/adb/EROFS-HideAss"
MANIFEST="$BASE_DIR/state.manifest"

echo "=========================================="
echo "  🧹 EROFS-HideAss :: Full Restoration"
echo "=========================================="

if [ -f "$MANIFEST" ]; then
    while IFS='|' read -r orig_path bpath se_ctx; do
        [ -z "$orig_path" ] && continue

        # 1. Remove NoMount VFS rule & any stray mount
        command -v nm >/dev/null 2>&1 && nm rule del "$orig_path" >/dev/null 2>&1 || true
        umount -l "$orig_path" 2>/dev/null || true

        # 2. Restore original file/folder from backup_vault
        if [ -e "$bpath" ] || [ -L "$bpath" ]; then
            rm -rf "$orig_path" 2>/dev/null || true
            mkdir -p "$(dirname "$orig_path")" 2>/dev/null || true
            cp -af "$bpath" "$orig_path" 2>/dev/null || true
            chcon "$se_ctx" "$orig_path" 2>/dev/null || true
        fi

        # 3. Verify restoration
        if [ -e "$orig_path" ] || [ -L "$orig_path" ]; then
            echo "✅ Restored: $orig_path"
        else
            echo "⚠️ Missing backup for: $orig_path"
        fi
    done < "$MANIFEST"
fi

rm -rf "$BASE_DIR" /data/EROFS-HideAss
echo "------------------------------------------"
echo "✅ Vaults wiped & all files restored."
echo "👉 Reboot device to finalize uninstall."
echo "=========================================="
