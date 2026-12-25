#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/overlay.sh
# Standalone File Overlay Engine for R/O EROFS via NoMount v2.4.0+ VFS.
# Completely separate from hide.sh / common.sh hiding logic.

MODDIR="/data/adb/modules/EROFS-HideAss"
BASE_DIR="/data/adb/EROFS-HideAss"
OVERLAY_DIR="$BASE_DIR/overlay_files"
OVL_MANIFEST="$BASE_DIR/overlay.manifest"
HIDE_TXT="$BASE_DIR/hide.txt"

mkdir -p "$OVERLAY_DIR"
chmod 0755 "$OVERLAY_DIR" 2>/dev/null || true
[ -f "$OVL_MANIFEST" ] || { : > "$OVL_MANIFEST"; chmod 0600 "$OVL_MANIFEST" 2>/dev/null || true; }

_OVL_NM=""
ovl_find_nm() {
    if [ -n "$_OVL_NM" ] && [ -x "$_OVL_NM" ]; then
        printf '%s\n' "$_OVL_NM"
        return 0
    fi
    if command -v nm >/dev/null 2>&1; then
        _OVL_NM="$(command -v nm)"
        printf '%s\n' "$_OVL_NM"
        return 0
    fi
    for p in /data/adb/modules/nomount/system/bin/nm              /data/adb/modules/nomount/bin/nm              /data/adb/modules/nomount/nm              /data/adb/modules/nomount/system/xbin/nm              /data/adb/nomount/nm              /data/adb/ksu/bin/nm              /data/adb/ap/bin/nm              /data/adb/magisk/nm              /system/bin/nm              /system/xbin/nm              /vendor/bin/nm              /data/adb/modules/*nomount*/system/bin/nm              /data/adb/modules/*nomount*/bin/nm              /data/adb/modules/*nomount*/nm; do
        if [ -x "$p" ]; then
            _OVL_NM="$p"
            printf '%s\n' "$p"
            return 0
        fi
    done
    return 1
}

ovl_short_err() {
    printf '%s' "$1" | tr -d '\r' | grep -viE 'Module Commands:|UID Commands:|General Commands:|nm rule add|nm module |nm uid |paths must be supplied' | head -n 1 | cut -c1-120
}

# Works with NoMount v2.4.0+ Built-in WITHOUT requiring /dev/nomount!
ovl_nm_ready() {
    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    [ -n "$nm_bin" ] || return 1

    out="$("$nm_bin" version 2>&1)"
    rc=$?
    line="$(printf '%s\n' "$out" | tr -d '\r' | sed '/^$/d' | head -n 1)"
    if [ "$rc" -eq 0 ] && [ -n "$line" ] && ! printf '%s' "$line" | grep -qiE 'usage:|unknown|not found|not loaded|pending|failed|error|denied|cannot open'; then
        return 0
    fi

    out="$("$nm_bin" -v 2>&1)"
    rc=$?
    line="$(printf '%s\n' "$out" | tr -d '\r' | sed '/^$/d' | head -n 1)"
    if [ "$rc" -eq 0 ] && [ -n "$line" ] && ! printf '%s' "$line" | grep -qiE 'usage:|unknown|not found|not loaded|pending|failed|error|denied|cannot open'; then
        return 0
    fi

    rl="$("$nm_bin" rule list 2>&1)"
    if [ $? -eq 0 ] && ! printf '%s' "$rl" | grep -qiE 'usage:|not found|not loaded|failed|error|denied|cannot open'; then
        return 0
    fi

    [ -c /dev/nomount ] && return 0
    return 1
}

ovl_norm() {
    p="$(printf '%s' "$1" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    case "$p" in
        /*) ;;
        *) return 1 ;;
    esac
    p="$(printf '%s' "$p" | sed 's|//*|/|g')"
    [ "$p" != "/" ] && p="${p%/}"
    case "$p" in
        /|/data/adb/EROFS-HideAss|/data/adb/EROFS-HideAss/*|/data/adb/modules/EROFS-HideAss|/data/adb/modules/EROFS-HideAss/*|*/../*|*/..|*/./*|*/.)
            return 1 ;;
    esac
    printf '%s\n' "$p"
}

ovl_hash() {
    if command -v sha256sum >/dev/null 2>&1; then
        printf '%s' "$1" | sha256sum | cut -c1-10
    elif command -v md5sum >/dev/null 2>&1; then
        printf '%s' "$1" | md5sum | cut -c1-10
    elif command -v cksum >/dev/null 2>&1; then
        printf '%s' "$1" | cksum | awk '{printf "%010x", $1}'
    else
        printf '%s' "$1" | sed 's/[^A-Za-z0-9]/x/g' | cut -c1-10
    fi
}

ovl_dedupe_manifest() {
    [ -s "$OVL_MANIFEST" ] || return 0
    tmp="$OVL_MANIFEST.tmp"
    awk -F'|' 'NF>=4 && $2!="" && !seen[$2]++' "$OVL_MANIFEST" > "$tmp" 2>/dev/null && mv -f "$tmp" "$OVL_MANIFEST"
    chmod 0600 "$OVL_MANIFEST" 2>/dev/null || true
}

ovl_stage_moddir() {
    stored_file="$1"
    target="$2"
    mode="$3"
    se_ctx="$4"
    [ -d "$MODDIR" ] || return 0
    [ -f "$MODDIR/skip_mount" ] || { : > "$MODDIR/skip_mount" 2>/dev/null || true; }
    case "$target" in
        /system/*|/vendor/*|/product/*|/odm/*|/system_ext/*)
            dst="$MODDIR$target"
            mkdir -p "$(dirname "$dst")" 2>/dev/null || return 0
            rm -rf "$dst" 2>/dev/null || true
            ln -f "$stored_file" "$dst" 2>/dev/null || cp -pf "$stored_file" "$dst" 2>/dev/null || return 0
            chmod "$mode" "$dst" 2>/dev/null || true
            chcon "$se_ctx" "$dst" 2>/dev/null || true
            ;;
    esac
}

ovl_unstage_moddir() {
    target="$1"
    case "$target" in
        /system/*|/vendor/*|/product/*|/odm/*|/system_ext/*)
            rm -f "$MODDIR$target" 2>/dev/null || true
            d="$(dirname "$MODDIR$target")"
            while [ "$d" != "$MODDIR" ] && [ -d "$d" ]; do
                rmdir "$d" 2>/dev/null || break
                d="$(dirname "$d")"
            done
            ;;
    esac
}

ovl_reload_nm_module() {
    [ "${SKIP_NM_RELOAD:-0}" = "1" ] && return 0
    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    [ -n "$nm_bin" ] && ovl_nm_ready || return 0
    "$nm_bin" module unload "$MODDIR" >/dev/null 2>&1 || true
    staged="$(find "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" \( -type f -o -type c \) 2>/dev/null | wc -l | tr -d ' ')"
    [ -z "$staged" ] && staged=0
    if [ "$staged" -gt 0 ]; then
        "$nm_bin" module load "$MODDIR" >/dev/null 2>&1 || true
    fi
}

ovl_add() {
    src_in="$1"
    target_in="$2"
    orig_name="${3:-$(basename "$src_in")}"

    if [ ! -f "$src_in" ]; then
        echo "[ERROR] Source file not found: $src_in"
        return 1
    fi

    target="$(ovl_norm "$target_in" 2>/dev/null || true)"
    if [ -z "$target" ]; then
        echo "[ERROR] Invalid target path: $target_in"
        return 1
    fi

    if [ -f "$HIDE_TXT" ] && tr -d '\r' < "$HIDE_TXT" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/$||' | grep -Fxq "$target"; then
        echo "[WARN] $target is also in Hide list. Remove it from Hide to prevent conflicts."
    fi

    mode="644"
    se_ctx="u:object_r:system_file:s0"
    if [ -e "$target" ]; then
        detected_mode="$(stat -c '%a' "$target" 2>/dev/null | tr -d '\r')"
        [ -n "$detected_mode" ] && mode="$detected_mode"
        detected_ctx="$(ls -Zd "$target" 2>/dev/null | awk '{print $1}')"
        [ -n "$detected_ctx" ] && [ "$detected_ctx" != "?" ] && se_ctx="$detected_ctx"
    fi

    slot_id="$(ovl_hash "$target")"
    safe_base="$(printf '%s' "$orig_name" | sed 's|[^A-Za-z0-9._-]|_|g' | cut -c1-48)"
    [ -z "$safe_base" ] && safe_base="overlay_bin"
    stored_file="$OVERLAY_DIR/${slot_id}_${safe_base}"

    rm -f "$OVERLAY_DIR/${slot_id}_"* 2>/dev/null || true
    cp -f "$src_in" "$stored_file" || {
        echo "[ERROR] Failed copying file to overlay storage: $orig_name"
        return 1
    }
    chmod "$mode" "$stored_file" 2>/dev/null || chmod 0644 "$stored_file" 2>/dev/null || true
    chcon "$se_ctx" "$stored_file" 2>/dev/null || true

    tmp="$OVL_MANIFEST.tmp"
    awk -F'|' -v t="$target" '$2!=t' "$OVL_MANIFEST" > "$tmp" 2>/dev/null || : > "$tmp"
    printf '%s|%s|%s|%s|%s\n' "$stored_file" "$target" "$se_ctx" "$mode" "$safe_base" >> "$tmp"
    mv -f "$tmp" "$OVL_MANIFEST"
    chmod 0600 "$OVL_MANIFEST" 2>/dev/null || true

    ovl_stage_moddir "$stored_file" "$target" "$mode" "$se_ctx"
    echo "[SAVED] $orig_name -> $target (mode:$mode)"

    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    if [ -n "$nm_bin" ] && ovl_nm_ready; then
        ovl_reload_nm_module
        "$nm_bin" rule del "$target" >/dev/null 2>&1 || true
        oerr="$("$nm_bin" rule add "$target" "$stored_file" 2>&1)"
        if [ $? -eq 0 ]; then
            echo "[OVERLAY] NoMount rule applied live: $target"
            echo "[INFO] Reboot device for safe full init/system execution."
        else
            emsg="$(ovl_short_err "$oerr")"
            echo "[WARN] Saved for reboot, NoMount rejected live rule: ${emsg:-check target path}"
        fi
    else
        echo "[WARN] NoMount driver not responding. Overlay saved — reboot or check NoMount."
    fi
    return 0
}

ovl_del() {
    target="$(ovl_norm "$1" 2>/dev/null || true)"
    if [ -z "$target" ]; then
        echo "[ERROR] Invalid target path: $1"
        return 1
    fi

    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    [ -n "$nm_bin" ] && "$nm_bin" rule del "$target" >/dev/null 2>&1 || true

    slot_id="$(ovl_hash "$target")"
    rm -f "$OVERLAY_DIR/${slot_id}_"* 2>/dev/null || true
    ovl_unstage_moddir "$target"

    if [ -s "$OVL_MANIFEST" ]; then
        tmp="$OVL_MANIFEST.tmp"
        awk -F'|' -v t="$target" '$2!=t' "$OVL_MANIFEST" > "$tmp" 2>/dev/null || : > "$tmp"
        mv -f "$tmp" "$OVL_MANIFEST"
        chmod 0600 "$OVL_MANIFEST" 2>/dev/null || true
    fi
    ovl_reload_nm_module
    echo "[REMOVED] Overlay cleared: $target (reboot to refresh cached apps/init)"
}

ovl_apply_all() {
    ovl_dedupe_manifest
    [ -s "$OVL_MANIFEST" ] || return 0

    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    if [ -z "$nm_bin" ] || ! ovl_nm_ready; then
        echo "[WARN] NoMount driver not ready; overlays will apply once active."
        return 1
    fi

    while IFS='|' read -r stored_file target se_ctx mode orig_name; do
        [ -z "$target" ] || [ ! -f "$stored_file" ] && continue
        chmod "$mode" "$stored_file" 2>/dev/null || true
        chcon "$se_ctx" "$stored_file" 2>/dev/null || true
        ovl_stage_moddir "$stored_file" "$target" "$mode" "$se_ctx"
    done < "$OVL_MANIFEST"
    ovl_reload_nm_module

    count=0
    while IFS='|' read -r stored_file target se_ctx mode orig_name; do
        [ -z "$target" ] && continue
        if [ ! -f "$stored_file" ]; then
            echo "[ERROR] Missing overlay payload for $target ($stored_file)"
            continue
        fi
        "$nm_bin" rule del "$target" >/dev/null 2>&1 || true
        oerr="$("$nm_bin" rule add "$target" "$stored_file" 2>&1)"
        if [ $? -eq 0 ]; then
            echo "[OVERLAY] Active: $orig_name -> $target"
            count=$((count + 1))
        else
            emsg="$(ovl_short_err "$oerr")"
            echo "[ERROR] NoMount rule failed: $target (${emsg:-unknown error})"
        fi
    done < "$OVL_MANIFEST"
    [ "$count" -gt 0 ] && echo "[OK] $count overlay rule(s) active."
    return 0
}

ovl_clear_all() {
    nm_bin="$(ovl_find_nm 2>/dev/null || true)"
    if [ -n "$nm_bin" ]; then
        "$nm_bin" module unload "$MODDIR" >/dev/null 2>&1 || true
    fi
    if [ -s "$OVL_MANIFEST" ]; then
        while IFS='|' read -r stored_file target se_ctx mode orig_name; do
            [ -z "$target" ] && continue
            [ -n "$nm_bin" ] && "$nm_bin" rule del "$target" >/dev/null 2>&1 || true
            ovl_unstage_moddir "$target"
            echo "[CLEARED] Overlay removed: $target"
        done < "$OVL_MANIFEST"
    fi
    rm -rf "$OVERLAY_DIR" "$OVL_MANIFEST" 2>/dev/null || true
}

case "${1:-apply}" in
    add) shift; ovl_add "$@" ;;
    del|remove) shift; ovl_del "$@" ;;
    apply|"") ovl_apply_all ;;
    clear) ovl_clear_all ;;
    *)
        echo "Usage: overlay.sh {apply|add <src> <target> [name]|del <target>|clear}"
        exit 1
        ;;
esac
