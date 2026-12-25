#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/webui_api.sh
# Fast API bridge invoked by WebUI via ksu.exec (caches nm rule list / module list once per call)

MODDIR="/data/adb/modules/EROFS-HideAss"
BASE_DIR="/data/adb/EROFS-HideAss"
OVL_MANIFEST="$BASE_DIR/overlay.manifest"
UPLOAD_TMP="$BASE_DIR/.uploads"
mkdir -p "$UPLOAD_TMP"
chmod 0700 "$UPLOAD_TMP" 2>/dev/null || true

. "$MODDIR/common.sh" || exit 1

json_esc() {
    printf '%s' "$1" | tr -d '\r' | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN{ORS=""} { if (NR > 1) printf " "; printf "%s", $0 }'
}

json_esc_ml() {
    printf '%s' "$1" | tr -d '\r' | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN{ORS=""} { if (NR > 1) printf "\\n"; printf "%s", $0 }'
}

cmd_status() {
    check_deps
    dedupe_manifest
    HIDE_TARGETS="$(collect_targets)"
    HIDE_COUNT="$(printf '%s\n' "$HIDE_TARGETS" | sed '/^$/d' | wc -l | tr -d ' ')"
    [ -z "$HIDE_COUNT" ] && HIDE_COUNT=0
    OVL_COUNT="$(awk -F'|' 'NF>=4 && $2!="" {c++} END{print c+0}' "$OVL_MANIFEST" 2>/dev/null)"
    [ -z "$OVL_COUNT" ] && OVL_COUNT=0
    LEAKS="$(count_mount_leaks)"
    BACKUP_CNT="$(ls -1A "$BACKUP_VAULT" 2>/dev/null | wc -l | tr -d ' ')"
    [ -z "$BACKUP_CNT" ] && BACKUP_CNT=0
    STRONG_CNT="$(ls -1A "$STRONG_VAULT" 2>/dev/null | grep -vE '^\.void_node$|^\.opq_dir$' | wc -l | tr -d ' ')"
    [ -z "$STRONG_CNT" ] && STRONG_CNT=0

    STAGED_CNT="$(find "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" \( -type f -o -type c \) 2>/dev/null | wc -l | tr -d ' ')"
    [ -z "$STAGED_CNT" ] && STAGED_CNT=0

    NM_RULES_CACHE=""
    NM_MOD_LOADED="false"
    if [ "$NM_READY" -eq 1 ] && [ -n "$NM_BIN" ]; then
        NM_RULES_CACHE="$("$NM_BIN" rule list 2>/dev/null || true)"
        if "$NM_BIN" module list 2>/dev/null | grep -Fq "EROFS-HideAss"; then
            NM_MOD_LOADED="true"
        fi
    fi

    MOD_VER="$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
    MOD_VC="$(grep '^versionCode=' "$MODDIR/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
    [ -z "$MOD_VER" ] && MOD_VER="v2.1.1"
    case "$MOD_VC" in ""|*[!0-9]*) MOD_VC="211" ;; esac

    STATE="green"
    if [ "$HAS_NOMOUNT" -eq 0 ] && [ "$HAS_ZYGISK" -eq 0 ]; then
        STATE="red"
    elif [ "$HIDE_COUNT" -eq 0 ] && [ "$OVL_COUNT" -eq 0 ]; then
        STATE="orange"
    elif [ "$NM_READY" -eq 0 ] && [ "$HAS_NOMOUNT" -eq 1 ]; then
        STATE="orange"
    elif [ "$LEAKS" -gt 0 ]; then
        STATE="orange"
    fi

    printf '{'
    printf '"state":"%s",' "$STATE"
    printf '"version":"%s",' "$(json_esc "$MOD_VER")"
    printf '"versionCode":%s,' "$MOD_VC"
    printf '"nomountReady":%s,' "$([ "$NM_READY" -eq 1 ] && echo true || echo false)"
    printf '"nomountInstalled":%s,' "$([ "$HAS_NOMOUNT" -eq 1 ] && echo true || echo false)"
    printf '"nomountVersion":"%s",' "$(json_esc "$NM_VER")"
    printf '"nomountModVer":"%s",' "$(json_esc "$NM_MOD_VER")"
    printf '"nomountModuleActive":%s,' "$NM_MOD_LOADED"
    printf '"nomountStagedFiles":%s,' "$STAGED_CNT"
    printf '"zygiskRunning":%s,' "$([ "$HAS_ZYGISK" -eq 1 ] && echo true || echo false)"
    printf '"zygiskDaemonAlive":%s,' "$([ "$ZYGISK_PID_OK" -eq 1 ] && echo true || echo false)"
    printf '"zygiskName":"%s",' "$(json_esc "$ZYGISK_NAME")"
    printf '"zygiskVersion":"%s",' "$(json_esc "$ZYGISK_VER")"
    printf '"hideCount":%s,' "$HIDE_COUNT"
    printf '"overlayCount":%s,' "$OVL_COUNT"
    printf '"mountLeaks":%s,' "$LEAKS"
    printf '"backupCount":%s,' "$BACKUP_CNT"
    printf '"strongCount":%s,' "$STRONG_CNT"
    printf '"backupDir":"%s",' "$(json_esc "$BACKUP_VAULT")"
    printf '"hidePaths":['
    first=1
    printf '%s\n' "$HIDE_TARGETS" | while IFS= read -r p; do
        [ -z "$p" ] && continue
        [ "$first" -eq 0 ] && printf ','
        first=0
        st="pending"
        if [ ! -e "$p" ] && [ ! -L "$p" ]; then
            st="hidden"
        elif cache_has_rule "$NM_RULES_CACHE" "$p"; then
            st="active"
        fi
        printf '{"path":"%s","status":"%s"}' "$(json_esc "$p")" "$st"
    done
    printf '],"overlays":['
    first=1
    if [ -s "$OVL_MANIFEST" ]; then
        while IFS='|' read -r sf tgt sc md on; do
            [ -z "$tgt" ] && continue
            [ "$first" -eq 0 ] && printf ','
            first=0
            st="staged"
            if cache_has_rule "$NM_RULES_CACHE" "$tgt"; then
                st="active"
            fi
            printf '{"target":"%s","name":"%s","mode":"%s","status":"%s"}' \
                "$(json_esc "$tgt")" "$(json_esc "$on")" "$(json_esc "$md")" "$st"
        done < "$OVL_MANIFEST"
    fi
    printf ']}\n'
}

cmd_list_vault() {
    printf '{"backup":['
    first=1
    ls -1A "$BACKUP_VAULT" 2>/dev/null | while IFS= read -r item; do
        [ -z "$item" ] && continue
        [ "$first" -eq 0 ] && printf ','
        first=0
        kind="file"
        [ -d "$BACKUP_VAULT/$item" ] && kind="dir"
        printf '{"name":"%s","type":"%s"}' "$(json_esc "$item")" "$kind"
    done
    printf '],"strong":['
    first=1
    ls -1A "$STRONG_VAULT" 2>/dev/null | grep -vE '^\.void_node$|^\.opq_dir$' | while IFS= read -r item; do
        [ -z "$item" ] && continue
        [ "$first" -eq 0 ] && printf ','
        first=0
        kind="file"
        [ -d "$STRONG_VAULT/$item" ] && kind="dir"
        printf '{"name":"%s","type":"%s"}' "$(json_esc "$item")" "$kind"
    done
    printf ']}\n'
}

cmd_hide_add() {
    target="$(normalize_path "$1" 2>/dev/null || true)"
    if [ -z "$target" ] || ! is_valid_target "$target"; then
        echo "[ERROR] Invalid or protected path: $1"
        return 1
    fi
    if collect_targets | grep -Fxq "$target"; then
        echo "[INFO] Path already in hide list: $target"
    else
        printf '%s\n' "$target" >> "$HIDE_TXT"
        chmod 0600 "$HIDE_TXT" 2>/dev/null || true
        echo "[ADDED] Added to hide.txt: $target"
    fi
    probe_nm_driver >/dev/null 2>&1 || true
    cleanup_leaks
    sync_nomount_module >/dev/null 2>&1 || true
    hide_target "$target"
}

cmd_hide_del() {
    target="$(normalize_path "$1" 2>/dev/null || true)"
    if [ -z "$target" ]; then
        echo "[ERROR] Invalid path: $1"
        return 1
    fi
    if [ -f "$HIDE_TXT" ]; then
        tmp="$HIDE_TXT.tmp"
        tr -d '\r' < "$HIDE_TXT" | awk -v t="$target" '{
            line=$0; gsub(/^[ \t]+|[ \t]+$/, "", line); sub(/\/+$/, "", line);
            if (line != t) print $0
        }' > "$tmp" && mv -f "$tmp" "$HIDE_TXT"
        chmod 0600 "$HIDE_TXT" 2>/dev/null || true
    fi
    probe_nm_driver >/dev/null 2>&1 || true
    sync_unhidden_targets
    echo "[OK] Removed from hide list: $target"
}

cmd_open_vault() {
    am start -a android.intent.action.VIEW -d "file://$BACKUP_VAULT" -t "resource/folder" >/dev/null 2>&1 && {
        echo "[OK] Opened $BACKUP_VAULT"
        return 0
    }
    echo "[INFO] Path: $BACKUP_VAULT"
}

cmd_local_changelog() {
    if [ -f "$MODDIR/changelog.md" ]; then
        cat "$MODDIR/changelog.md"
    else
        echo "No local changelog found."
    fi
}

cmd_check_update() {
    url="https://raw.githubusercontent.com/itsmeleju/EROFS-HideAss/main/update.json"
    cl_url="https://raw.githubusercontent.com/itsmeleju/EROFS-HideAss/main/changelog.md"
    data=""
    cl=""
    if command -v curl >/dev/null 2>&1; then
        data="$(curl -fsSL --max-time 8 "$url" 2>/dev/null || true)"
        cl="$(curl -fsSL --max-time 8 "$cl_url" 2>/dev/null || true)"
    elif command -v wget >/dev/null 2>&1; then
        data="$(wget -qO- -T 8 "$url" 2>/dev/null || true)"
        cl="$(wget -qO- -T 8 "$cl_url" 2>/dev/null || true)"
    fi
    if [ -z "$data" ] || ! printf '%s' "$data" | grep -q '"version"'; then
        echo '{"ok":false,"error":"Could not reach GitHub (offline or curl/wget missing)"}'
        return 0
    fi
    printf '{"ok":true,"update":%s,"remoteChangelog":"%s"}\n' "$data" "$(json_esc_ml "$cl")"
}

cmd_upload_start() {
    id="$(printf '%s' "$1" | sed 's/[^A-Za-z0-9_-]//g')"
    : > "$UPLOAD_TMP/${id}.b64"
    echo "[UPLOAD] Prepared buffer: $id"
}

cmd_upload_chunk() {
    id="$(printf '%s' "$1" | sed 's/[^A-Za-z0-9_-]//g')"
    printf '%s' "$2" >> "$UPLOAD_TMP/${id}.b64"
}

cmd_upload_commit() {
    id="$(printf '%s' "$1" | sed 's/[^A-Za-z0-9_-]//g')"
    target="$2"
    orig_name="$3"
    b64f="$UPLOAD_TMP/${id}.b64"
    rawf="$UPLOAD_TMP/${id}.bin"
    if [ ! -f "$b64f" ]; then
        echo "[ERROR] Upload buffer missing for $orig_name"
        return 1
    fi
    if ! base64 -d < "$b64f" > "$rawf" 2>/dev/null; then
        rm -f "$b64f" "$rawf"
        echo "[ERROR] Base64 decode failed for $orig_name"
        return 1
    fi
    sh "$MODDIR/overlay.sh" add "$rawf" "$target" "$orig_name"
    rc=$?
    rm -f "$b64f" "$rawf"
    return $rc
}

case "${1:-}" in
    status) cmd_status ;;
    list_vault) cmd_list_vault ;;
    hide_add) shift; cmd_hide_add "$1" ;;
    hide_del) shift; cmd_hide_del "$1" ;;
    hide_sync)
        probe_nm_driver >/dev/null 2>&1 || true
        cleanup_leaks
        SKIP_NM_RELOAD=1 sync_unhidden_targets
        sync_nomount_module >/dev/null 2>&1 || true
        SKIP_NM_RELOAD=1 sh "$MODDIR/hide.sh"
        [ -s "$OVL_MANIFEST" ] && SKIP_NM_RELOAD=1 sh "$MODDIR/overlay.sh" apply
        echo "[OK] Full sync complete."
        ;;
    overlay_add_path)
        shift
        sh "$MODDIR/overlay.sh" add "$1" "$2" "$3"
        ;;
    overlay_del)
        shift
        sh "$MODDIR/overlay.sh" del "$1"
        ;;
    overlay_apply)
        sh "$MODDIR/overlay.sh" apply
        ;;
    upload_start) shift; cmd_upload_start "$1" ;;
    upload_chunk) shift; cmd_upload_chunk "$1" "$2" ;;
    upload_commit) shift; cmd_upload_commit "$1" "$2" "$3" ;;
    open_vault) cmd_open_vault ;;
    local_changelog) cmd_local_changelog ;;
    check_update) cmd_check_update ;;
    reboot)
        echo "[REBOOT] Rebooting device..."
        svc power reboot >/dev/null 2>&1 || reboot >/dev/null 2>&1
        ;;
    open_url)
        shift
        am start -a android.intent.action.VIEW -d "$1" >/dev/null 2>&1 || echo "[INFO] Open: $1"
        ;;
    *)
        echo "Usage: webui_api.sh {status|list_vault|hide_add|hide_del|hide_sync|overlay_add_path|overlay_del|overlay_apply|upload_start|upload_chunk|upload_commit|open_vault|local_changelog|check_update|reboot|open_url}"
        exit 1
        ;;
esac
