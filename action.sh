#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/action.sh

MODDIR=${0%/*}
[ -n "$MODDIR" ] || MODDIR=/data/adb/modules/EROFS-HideAss

echo "=========================================="
echo "  EROFS-HideAss v2.1.1 :: Action Sync"
echo "=========================================="

. "$MODDIR/common.sh" || {
    echo "[ERROR] Missing common.sh -> Re-flash module."
    exit 1
}

check_deps
echo "NoMount: $([ "$NM_READY" -eq 1 ] && echo "Active ($NM_VER)" || echo "$NM_VER")"
echo "Zygisk : $([ "$HAS_ZYGISK" -eq 1 ] && echo "Active ($ZYGISK_NAME $ZYGISK_VER)" || echo "Missing")"

if [ "$HAS_NOMOUNT" -eq 0 ] && [ "$HAS_ZYGISK" -eq 0 ]; then
    echo "------------------------------------------"
    echo "[ERROR] Install NoMount + ReZygisk/Zygisk & reboot."
    exit 1
fi

cleanup_leaks
SKIP_NM_RELOAD=1 sync_unhidden_targets

TARGETS="$(collect_targets)"
OVL_COUNT="$(awk -F'|' 'NF>=4 && $2!="" {c++} END{print c+0}' "$OVL_MANIFEST" 2>/dev/null)"
[ -z "$OVL_COUNT" ] && OVL_COUNT=0

echo "------------------------------------------"
if [ -z "$TARGETS" ] && [ "$OVL_COUNT" -eq 0 ]; then
    echo "[IDLE] No hide or overlay paths configured yet."
    echo "-> Open EROFS-HideAss WebUI (recommended) or edit hide.txt."
else
    # Single module tree sync + reload before explicit rules
    sync_nomount_module >/dev/null 2>&1 || true
    if [ -n "$TARGETS" ]; then
        echo "[HIDE] Syncing hide rules..."
        SKIP_NM_RELOAD=1 sh "$MODDIR/hide.sh"
    fi
    if [ "$OVL_COUNT" -gt 0 ] && [ -f "$MODDIR/overlay.sh" ]; then
        echo "[OVERLAY] Syncing overlay rules..."
        SKIP_NM_RELOAD=1 sh "$MODDIR/overlay.sh" apply
    fi
fi

LEAKS="$(count_mount_leaks)"
STAGED_MOD="$(find "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" \( -type f -o -type c \) 2>/dev/null | wc -l | tr -d ' ')"
[ -z "$STAGED_MOD" ] && STAGED_MOD=0
echo "------------------------------------------"
echo "Mount Leaks: $LEAKS | Overlays: $OVL_COUNT | NoMount Staged: $STAGED_MOD"
echo "Tip: Open WebUI for Hide, Overlay, Downloads & Updates."
echo "=========================================="
