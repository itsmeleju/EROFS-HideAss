#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/uninstall.sh

MODDIR="/data/adb/modules/EROFS-HideAss"
BASE_DIR="/data/adb/EROFS-HideAss"
MANIFEST="$BASE_DIR/state.manifest"

echo "=========================================="
echo "  EROFS-HideAss :: Full Restoration"
echo "=========================================="

NM_BIN=""
for p in "$(command -v nm 2>/dev/null)"          /data/adb/modules/nomount/system/bin/nm          /data/adb/modules/nomount/bin/nm          /data/adb/modules/nomount/nm          /data/adb/ksu/bin/nm          /data/adb/ap/bin/nm; do
    if [ -n "$p" ] && [ -x "$p" ]; then
        NM_BIN="$p"
        break
    fi
done

if [ -n "$NM_BIN" ]; then
    "$NM_BIN" module unload "$MODDIR" >/dev/null 2>&1 || true
fi
if [ -f "$MODDIR/overlay.sh" ]; then
    sh "$MODDIR/overlay.sh" clear 2>/dev/null || true
elif [ -s "$BASE_DIR/overlay.manifest" ]; then
    while IFS='|' read -r sf tgt sc md on; do
        [ -z "$tgt" ] && continue
        [ -n "$NM_BIN" ] && "$NM_BIN" rule del "$tgt" >/dev/null 2>&1 || true
    done < "$BASE_DIR/overlay.manifest"
fi

if [ -f "$MANIFEST" ]; then
    while IFS='|' read -r orig_path bpath se_ctx; do
        [ -z "$orig_path" ] && continue
        [ -n "$NM_BIN" ] && "$NM_BIN" rule del "$orig_path" >/dev/null 2>&1 || true
        umount -l "$orig_path" 2>/dev/null || true

        if [ -e "$bpath" ] || [ -L "$bpath" ]; then
            rm -rf "$orig_path" 2>/dev/null || true
            mkdir -p "$(dirname "$orig_path")" 2>/dev/null || true
            cp -af "$bpath" "$orig_path" 2>/dev/null || true
            chcon "$se_ctx" "$orig_path" 2>/dev/null || true
        fi

        if [ -e "$orig_path" ] || [ -L "$orig_path" ]; then
            echo "[OK] Restored: $orig_path"
        else
            echo "[WARN] Could not verify: $orig_path"
        fi
    done < "$MANIFEST"
fi

rm -rf "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" 2>/dev/null || true
rm -rf "$BASE_DIR" /data/EROFS-HideAss
echo "------------------------------------------"
echo "[DONE] Vaults wiped & files restored."
echo "Please reboot to finalize uninstall."
echo "=========================================="
