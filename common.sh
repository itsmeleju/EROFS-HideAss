#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/common.sh
# Core Hide Engine + NoMount v2.4.0+ Built-in/Module Driver Bridge

MODDIR="/data/adb/modules/EROFS-HideAss"
BASE_DIR="/data/adb/EROFS-HideAss"
BACKUP_VAULT="$BASE_DIR/backup_vault"
STRONG_VAULT="$BASE_DIR/strong_vault"
OVERLAY_DIR="$BASE_DIR/overlay_files"
OVL_MANIFEST="$BASE_DIR/overlay.manifest"
MANIFEST="$BASE_DIR/state.manifest"
HIDE_TXT="$BASE_DIR/hide.txt"
ZYGISK_SIG_FILE="$BASE_DIR/.last_zygisk_sig"
VOID_FILE="$STRONG_VAULT/.void_node"
OPQ_DIR="$STRONG_VAULT/.opq_dir"
LOCK_FILE="$BASE_DIR/.hide.lock"

# Ensure core dirs and strict private permissions (prevents app probing)
[ -d "$BACKUP_VAULT" ] || mkdir -p "$BACKUP_VAULT"
[ -d "$STRONG_VAULT" ] || mkdir -p "$STRONG_VAULT"
[ -d "$OVERLAY_DIR" ] || mkdir -p "$OVERLAY_DIR"
chmod 0700 "$BASE_DIR" "$BACKUP_VAULT" "$STRONG_VAULT" 2>/dev/null || true
chmod 0755 "$OVERLAY_DIR" 2>/dev/null || true

[ -f "$MANIFEST" ] || { : > "$MANIFEST"; chmod 0600 "$MANIFEST" 2>/dev/null || true; }
[ -f "$OVL_MANIFEST" ] || { : > "$OVL_MANIFEST"; chmod 0600 "$OVL_MANIFEST" 2>/dev/null || true; }
if [ ! -f "$VOID_FILE" ]; then
    : > "$VOID_FILE"
    chmod 0644 "$VOID_FILE" 2>/dev/null || true
    chcon u:object_r:system_file:s0 "$VOID_FILE" 2>/dev/null || true
fi
if [ ! -d "$OPQ_DIR" ]; then
    mkdir -p "$OPQ_DIR"
    chmod 0755 "$OPQ_DIR" 2>/dev/null || true
    chcon u:object_r:system_file:s0 "$OPQ_DIR" 2>/dev/null || true
fi

# Keep skip_mount present so KSU/Magisk skips mounting $MODDIR/system (avoids /proc/mounts leaks)
if [ -d "$MODDIR" ] && [ ! -f "$MODDIR/skip_mount" ]; then
    : > "$MODDIR/skip_mount" 2>/dev/null || true
    chmod 0644 "$MODDIR/skip_mount" 2>/dev/null || true
fi

# Keep hide.txt persistent across updates & linked in MODDIR
if [ ! -f "$HIDE_TXT" ]; then
    if [ -f "$MODDIR/hide.txt" ] && [ ! -L "$MODDIR/hide.txt" ]; then
        mv -f "$MODDIR/hide.txt" "$HIDE_TXT"
    else
        : > "$HIDE_TXT"
    fi
    chmod 0600 "$HIDE_TXT" 2>/dev/null || true
fi
if [ ! -L "$MODDIR/hide.txt" ] && [ -d "$MODDIR" ]; then
    rm -f "$MODDIR/hide.txt" 2>/dev/null || true
    ln -sf "$HIDE_TXT" "$MODDIR/hide.txt" 2>/dev/null || true
fi

# Internal cached state (per shell invocation)
_NM_BIN_CACHED=""
_NM_PROBED=0
NM_BIN=""
NM_READY=0
NM_VER="Stopped"
NM_MOD_VER=""
HAS_NOMOUNT=0
HAS_ZYGISK=0
ZYGISK_NAME="None"
ZYGISK_VER=""
ZYGISK_VC=""
ZYGISK_PID_OK=0

# Locate NoMount CLI reliably across minimal boot PATH & custom installs
find_nm() {
    if [ -n "$_NM_BIN_CACHED" ] && [ -x "$_NM_BIN_CACHED" ]; then
        printf '%s\n' "$_NM_BIN_CACHED"
        return 0
    fi
    if command -v nm >/dev/null 2>&1; then
        _NM_BIN_CACHED="$(command -v nm)"
        printf '%s\n' "$_NM_BIN_CACHED"
        return 0
    fi
    for p in /data/adb/modules/nomount/system/bin/nm              /data/adb/modules/nomount/bin/nm              /data/adb/modules/nomount/nm              /data/adb/modules/nomount/system/xbin/nm              /data/adb/nomount/nm              /data/adb/ksu/bin/nm              /data/adb/ap/bin/nm              /data/adb/magisk/nm              /system/bin/nm              /system/xbin/nm              /vendor/bin/nm              /data/adb/modules/*nomount*/system/bin/nm              /data/adb/modules/*nomount*/bin/nm              /data/adb/modules/*nomount*/nm; do
        if [ -x "$p" ]; then
            _NM_BIN_CACHED="$p"
            printf '%s\n' "$p"
            return 0
        fi
    done
    return 1
}

# Filter out multi-line CLI help dumps when reporting errors
short_nm_err() {
    printf '%s' "$1" | tr -d '\r' | grep -viE 'Module Commands:|UID Commands:|General Commands:|nm rule add|nm module |nm uid |paths must be supplied' | head -n 1 | cut -c1-120
}

# Probe the live NoMount driver directly via CLI (supports v2.4.0+ Built-in WITHOUT /dev/nomount!)
probe_nm_driver() {
    NM_READY=0
    NM_VER="Stopped"
    NM_MOD_VER=""
    HAS_NOMOUNT=0
    NM_BIN="$(find_nm 2>/dev/null || true)"

    for nm_mod in /data/adb/modules/nomount /data/adb/modules/*nomount*; do
        if [ -d "$nm_mod" ] && [ ! -f "$nm_mod/disable" ] && [ ! -f "$nm_mod/remove" ]; then
            HAS_NOMOUNT=1
            if [ -f "$nm_mod/module.prop" ]; then
                NM_MOD_VER="$(grep '^version=' "$nm_mod/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
            fi
            break
        fi
    done

    if [ -n "$NM_BIN" ]; then
        HAS_NOMOUNT=1
        # 1. Primary probe: `nm version` (works for built-in kernel drivers & LKM without /dev/nomount)
        vout="$("$NM_BIN" version 2>&1)"
        vrc=$?
        vline="$(printf '%s\n' "$vout" | tr -d '\r' | sed '/^$/d' | head -n 1)"
        if [ "$vrc" -eq 0 ] && [ -n "$vline" ] && ! printf '%s' "$vline" | grep -qiE 'usage:|unknown|not found|not loaded|pending|failed|error|denied|cannot open'; then
            NM_READY=1
            NM_VER="$vline"
            _NM_PROBED=1
            return 0
        fi

        # 2. Secondary probe: `nm -v`
        vout="$("$NM_BIN" -v 2>&1)"
        vrc=$?
        vline="$(printf '%s\n' "$vout" | tr -d '\r' | sed '/^$/d' | head -n 1)"
        if [ "$vrc" -eq 0 ] && [ -n "$vline" ] && ! printf '%s' "$vline" | grep -qiE 'usage:|unknown|not found|not loaded|pending|failed|error|denied|cannot open'; then
            NM_READY=1
            NM_VER="$vline"
            _NM_PROBED=1
            return 0
        fi

        # 3. Tertiary probe: `nm rule list` (confirms driver control channel responds)
        rlout="$("$NM_BIN" rule list 2>&1)"
        rlrc=$?
        if [ "$rlrc" -eq 0 ] && ! printf '%s' "$rlout" | grep -qiE 'usage:|not found|not loaded|failed|error|denied|cannot open'; then
            NM_READY=1
            [ -n "$NM_MOD_VER" ] && NM_VER="Active (Mod $NM_MOD_VER)" || NM_VER="Active"
            _NM_PROBED=1
            return 0
        fi

        # 4. Legacy char device fallback
        if [ -c /dev/nomount ]; then
            NM_READY=1
            NM_VER="Active (/dev/nomount)"
            _NM_PROBED=1
            return 0
        fi

        [ -n "$NM_MOD_VER" ] && NM_VER="Driver not responding (Mod $NM_MOD_VER)" || NM_VER="Driver not responding"
    elif [ -c /dev/nomount ]; then
        HAS_NOMOUNT=1
        NM_VER="Driver present, nm CLI missing"
    elif [ "$HAS_NOMOUNT" -eq 1 ]; then
        [ -n "$NM_MOD_VER" ] && NM_VER="Mod $NM_MOD_VER (nm CLI missing)" || NM_VER="nm CLI missing"
    fi

    _NM_PROBED=1
    return 1
}

# Check NoMount & Zygisk/ReZygisk live status
check_deps() {
    HAS_ZYGISK=0
    ZYGISK_NAME="None"
    ZYGISK_VER=""
    ZYGISK_VC=""
    ZYGISK_PID_OK=0

    probe_nm_driver >/dev/null 2>&1 || true

    for zmod in /data/adb/modules/rezygisk /data/adb/modules/zygisksu /data/adb/modules/*zygisk*; do
        if [ -d "$zmod" ] && [ ! -f "$zmod/disable" ] && [ ! -f "$zmod/remove" ]; then
            HAS_ZYGISK=1
            ZYGISK_NAME="$(basename "$zmod")"
            if [ -f "$zmod/module.prop" ]; then
                ZYGISK_VER="$(grep '^version=' "$zmod/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
                ZYGISK_VC="$(grep '^versionCode=' "$zmod/module.prop" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r')"
            fi
            break
        fi
    done

    if [ "$HAS_ZYGISK" -eq 1 ]; then
        if pidof rezygiskd >/dev/null 2>&1 || pidof zygiskd >/dev/null 2>&1 || pgrep -f 'rezygisk|zygiskd' >/dev/null 2>&1; then
            ZYGISK_PID_OK=1
        fi
    fi

    export HAS_NOMOUNT NM_READY NM_BIN NM_VER NM_MOD_VER HAS_ZYGISK ZYGISK_NAME ZYGISK_VER ZYGISK_VC ZYGISK_PID_OK
}

# Detect if Zygisk/ReZygisk was updated or swapped since last run
check_zygisk_update() {
    check_deps
    curr_sig="${ZYGISK_NAME}|${ZYGISK_VER}|${ZYGISK_VC}"
    prev_sig=""
    [ -f "$ZYGISK_SIG_FILE" ] && prev_sig="$(cat "$ZYGISK_SIG_FILE" 2>/dev/null | tr -d '\r')"
    if [ "$curr_sig" != "$prev_sig" ]; then
        printf '%s\n' "$curr_sig" > "$ZYGISK_SIG_FILE"
        chmod 0600 "$ZYGISK_SIG_FILE" 2>/dev/null || true
        return 0
    fi
    return 1
}

normalize_path() {
    p="$(printf '%s' "$1" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    case "$p" in
        /*) ;;
        *) return 1 ;;
    esac
    p="$(printf '%s' "$p" | sed 's|//*|/|g')"
    [ "$p" != "/" ] && p="${p%/}"
    [ "$p" = "/" ] && return 1
    printf '%s\n' "$p"
}

path_prefix() {
    printf '%s' "$1" | sed 's|/|__|g; s|[^A-Za-z0-9._-]|_|g'
}

path_hash() {
    if command -v sha256sum >/dev/null 2>&1; then
        printf '%s' "$1" | sha256sum | cut -c1-8
    elif command -v md5sum >/dev/null 2>&1; then
        printf '%s' "$1" | md5sum | cut -c1-8
    elif command -v cksum >/dev/null 2>&1; then
        printf '%s' "$1" | cksum | awk '{printf "%08x", $1}'
    else
        printf '%s' "$1" | sed 's/[^A-Za-z0-9]/x/g' | cut -c1-8
    fi
}

vault_slot_name() {
    printf '%s.%s\n' "$(path_prefix "$1")" "$(path_hash "$1")"
}

is_valid_target() {
    case "$1" in
        /*) ;;
        *) return 1 ;;
    esac
    case "$1" in
        /|/data|/data/adb|/data/adb/EROFS-HideAss|/data/adb/EROFS-HideAss/*|/data/adb/modules/EROFS-HideAss|/data/adb/modules/EROFS-HideAss/*)
            return 1 ;;
        */../*|*/..|*/./*|*/.)
            return 1 ;;
    esac
    return 0
}

acquire_lock() {
    if [ -f "$LOCK_FILE" ]; then
        old_pid="$(cat "$LOCK_FILE" 2>/dev/null)"
        if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
            return 1
        fi
    fi
    echo "$$" > "$LOCK_FILE"
    chmod 0600 "$LOCK_FILE" 2>/dev/null || true
    return 0
}

release_lock() {
    rm -f "$LOCK_FILE" 2>/dev/null || true
}

# Check mount leaks across BOTH /proc/mounts and /proc/self/mountinfo
count_mount_leaks() {
    awk '
        FILENAME == "/proc/mounts" {
            if ($0 ~ /EROFS-HideAss|strong_vault|backup_vault|overlay_files/) m[$2]=1
            next
        }
        FILENAME == "/proc/self/mountinfo" {
            if ($0 ~ /EROFS-HideAss|strong_vault|backup_vault|overlay_files/) m[$5]=1
        }
        END {
            c=0; for (k in m) c++; print c
        }
    ' /proc/mounts /proc/self/mountinfo 2>/dev/null || echo 0
}

# Exact virtual-path match against cached `nm rule list` (prevents /hosts matching /hosts.bak)
cache_has_rule() {
    cache="$1"
    target="$2"
    [ -z "$cache" ] && return 1
    printf '%s\n' "$cache" | awk -v t="$target" '
        BEGIN { found = 0 }
        {
            n = split($0, parts, /[ 	",{}]+/)
            for (i = 1; i <= n; i++) {
                if (parts[i] == t) { found = 1; exit }
            }
        }
        END { exit !found }
    '
}

# Fast single-pass deduplication of legacy random-extension entries
dedupe_vaults() {
    for f in "$STRONG_VAULT"/.void_* "$STRONG_VAULT"/.opq_*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "$f" in
            "$VOID_FILE"|"$OPQ_DIR") continue ;;
            *) rm -rf "$f" 2>/dev/null || true ;;
        esac
    done
    [ -f "$VOID_FILE" ] || { : > "$VOID_FILE"; chmod 0644 "$VOID_FILE" 2>/dev/null || true; }
    [ -d "$OPQ_DIR" ] || { mkdir -p "$OPQ_DIR"; chmod 0755 "$OPQ_DIR" 2>/dev/null || true; }

    has_dup_s="$(ls -1A "$STRONG_VAULT" 2>/dev/null | grep -E '^__' | sed 's/\.[^.]*$//' | sort | uniq -d | head -n 1)"
    if [ -n "$has_dup_s" ]; then
        prefixes="$(ls -1A "$STRONG_VAULT" 2>/dev/null | grep -E '^__' | sed 's/\.[^.]*$//' | grep -v '^$' | awk '!seen[$0]++')"
        printf '%s\n' "$prefixes" | while IFS= read -r pfx; do
            [ -z "$pfx" ] && continue
            canon=""
            if [ -s "$MANIFEST" ]; then
                while IFS='|' read -r orig_p bp sc; do
                    [ -z "$orig_p" ] && continue
                    if [ "$(path_prefix "$orig_p")" = "$pfx" ]; then
                        canon="$(vault_slot_name "$orig_p")"
                        break
                    fi
                done < "$MANIFEST"
            fi
            newest="$(ls -1td "$STRONG_VAULT/${pfx}."* 2>/dev/null | head -n 1)"
            [ -z "$newest" ] && continue
            ls -1d "$STRONG_VAULT/${pfx}."* 2>/dev/null | while IFS= read -r entry; do
                [ -z "$entry" ] && continue
                [ "$entry" != "$newest" ] && rm -rf "$entry" 2>/dev/null || true
            done
            if [ -n "$canon" ] && [ "$newest" != "$STRONG_VAULT/$canon" ] && [ -e "$newest" ]; then
                rm -rf "$STRONG_VAULT/$canon" 2>/dev/null || true
                mv -f "$newest" "$STRONG_VAULT/$canon" 2>/dev/null || true
            fi
        done
    fi

    has_dup_b="$(ls -1A "$BACKUP_VAULT" 2>/dev/null | grep -E '^__' | sed 's/\.[^.]*$//' | sort | uniq -d | head -n 1)"
    if [ -n "$has_dup_b" ]; then
        bprefixes="$(ls -1A "$BACKUP_VAULT" 2>/dev/null | grep -E '^__' | sed 's/\.[^.]*$//' | grep -v '^$' | awk '!seen[$0]++')"
        printf '%s\n' "$bprefixes" | while IFS= read -r pfx; do
            [ -z "$pfx" ] && continue
            keep=""
            if [ -s "$MANIFEST" ]; then
                while IFS='|' read -r orig_p bp sc; do
                    [ -z "$orig_p" ] && continue
                    if [ "$(path_prefix "$orig_p")" = "$pfx" ] && [ -e "$bp" ]; then
                        keep="$bp"
                        break
                    fi
                done < "$MANIFEST"
            fi
            [ -z "$keep" ] && keep="$(ls -1trd "$BACKUP_VAULT/${pfx}."* 2>/dev/null | head -n 1)"
            [ -z "$keep" ] && continue
            ls -1d "$BACKUP_VAULT/${pfx}."* 2>/dev/null | while IFS= read -r entry; do
                [ -z "$entry" ] && continue
                [ "$entry" != "$keep" ] && rm -rf "$entry" 2>/dev/null || true
            done
        done
    fi
}

cleanup_leaks() {
    [ -d /data/EROFS-HideAss ] && rm -rf /data/EROFS-HideAss 2>/dev/null || true
    rm -f "$BASE_DIR"/.rw_probe_* "$BACKUP_VAULT"/.rw_probe_* "$STRONG_VAULT"/.rw_probe_* 2>/dev/null || true
    if [ -d "$BASE_DIR/.uploads" ]; then
        find "$BASE_DIR/.uploads" -type f -mmin +10 -delete 2>/dev/null || true
    fi

    if [ -d "$MODDIR" ] && [ ! -f "$MODDIR/skip_mount" ]; then
        : > "$MODDIR/skip_mount" 2>/dev/null || true
        chmod 0644 "$MODDIR/skip_mount" 2>/dev/null || true
    fi

    awk '
        FILENAME=="/proc/mounts" && $0 ~ /EROFS-HideAss|strong_vault|backup_vault|overlay_files/ { print $2 }
        FILENAME=="/proc/self/mountinfo" && $0 ~ /EROFS-HideAss|strong_vault|backup_vault|overlay_files/ { print $5 }
    ' /proc/mounts /proc/self/mountinfo 2>/dev/null | awk '!seen[$0]++' | while IFS= read -r mpt; do
        [ -n "$mpt" ] && umount -l "$mpt" 2>/dev/null || true
    done

    chmod 0600 "$HIDE_TXT" "$MANIFEST" "$OVL_MANIFEST" 2>/dev/null || true
    dedupe_vaults

    # Harden NoMount against isolated detector processes
    [ "$_NM_PROBED" -eq 0 ] && probe_nm_driver >/dev/null 2>&1 || true
    if [ -n "$NM_BIN" ] && [ "$NM_READY" -eq 1 ]; then
        "$NM_BIN" uid block_isolated on >/dev/null 2>&1 || true
    fi
}

dedupe_manifest() {
    [ -s "$MANIFEST" ] || return 0
    tmp="$MANIFEST.dedupe"
    awk -F'|' 'NF>=3 && $1!="" && !seen[$1]++' "$MANIFEST" > "$tmp" 2>/dev/null && mv -f "$tmp" "$MANIFEST"
    chmod 0600 "$MANIFEST" 2>/dev/null || true
}

backup_to_vault() {
    src="$1"
    [ -e "$src" ] || [ -L "$src" ] || return 1

    dedupe_manifest
    existing_bp="$(awk -F'|' -v p="$src" '$1==p {print $2; exit}' "$MANIFEST" 2>/dev/null)"
    if [ -n "$existing_bp" ] && { [ -e "$existing_bp" ] || [ -L "$existing_bp" ]; }; then
        return 0
    fi

    slot="$(vault_slot_name "$src")"
    pfx="$(path_prefix "$src")"
    bpath="$BACKUP_VAULT/$slot"

    if [ ! -e "$bpath" ] && [ ! -L "$bpath" ]; then
        rm -rf "$BACKUP_VAULT/${pfx}."* 2>/dev/null || true
    fi

    se_ctx="$(ls -Zd "$src" 2>/dev/null | awk '{print $1}')"
    [ -z "$se_ctx" ] && se_ctx="u:object_r:system_file:s0"

    if [ -e "$bpath" ] || [ -L "$bpath" ] || cp -af "$src" "$bpath" 2>/dev/null; then
        tmp="$MANIFEST.tmp"
        awk -F'|' -v p="$src" '$1!=p' "$MANIFEST" > "$tmp" 2>/dev/null || : > "$tmp"
        printf '%s|%s|%s\n' "$src" "$bpath" "$se_ctx" >> "$tmp"
        mv -f "$tmp" "$MANIFEST"
        chmod 0600 "$MANIFEST" 2>/dev/null || true
        return 0
    fi
    return 1
}

is_nm_rule_active() {
    target="$1"
    [ "$_NM_PROBED" -eq 0 ] && probe_nm_driver >/dev/null 2>&1 || true
    [ -n "$NM_BIN" ] && [ "$NM_READY" -eq 1 ] || return 1
    rl="$("$NM_BIN" rule list 2>/dev/null || true)"
    cache_has_rule "$rl" "$target"
}

# Apply real-time NoMount VFS hiding via `nm rule add` (no /dev/nomount gate!)
apply_vfs_hide() {
    target="$1"
    [ "$_NM_PROBED" -eq 0 ] && probe_nm_driver >/dev/null 2>&1 || true
    [ -n "$NM_BIN" ] || { echo "[ERROR] nm CLI not found"; return 1; }

    "$NM_BIN" rule del "$target" >/dev/null 2>&1 || true

    werr="$("$NM_BIN" rule add --whiteout "$target" 2>&1)"
    if [ $? -eq 0 ]; then
        return 0
    fi

    [ -f "$VOID_FILE" ] || { : > "$VOID_FILE"; chmod 0644 "$VOID_FILE" 2>/dev/null || true; }
    [ -d "$OPQ_DIR" ] || { mkdir -p "$OPQ_DIR"; chmod 0755 "$OPQ_DIR" 2>/dev/null || true; }
    if [ -d "$target" ]; then
        ferr="$("$NM_BIN" rule add --opaque "$target" "$OPQ_DIR" 2>&1)"
    else
        ferr="$("$NM_BIN" rule add "$target" "$VOID_FILE" 2>&1)"
    fi
    if [ $? -eq 0 ]; then
        return 0
    fi

    msg="$(short_nm_err "$werr")"
    [ -z "$msg" ] && msg="$(short_nm_err "$ferr")"
    [ -n "$msg" ] && echo "   -> nm: $msg"
    return 1
}

# Stage partition whiteouts (c 0,0) & overlay hardlinks under $MODDIR/<part>/
# for NoMount's Modules tab (`nm module load`), guarded by $MODDIR/skip_mount.
sync_nomount_module() {
    [ -d "$MODDIR" ] || return 0
    [ -f "$MODDIR/skip_mount" ] || { : > "$MODDIR/skip_mount" 2>/dev/null || true; }

    rm -rf "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" 2>/dev/null || true

    HIDE_ALL="$(collect_targets)"
    if [ -n "$HIDE_ALL" ]; then
        printf '%s\n' "$HIDE_ALL" | while IFS= read -r hp; do
            [ -z "$hp" ] && continue
            case "$hp" in
                /system/*|/vendor/*|/product/*|/odm/*|/system_ext/*)
                    dst="$MODDIR$hp"
                    mkdir -p "$(dirname "$dst")" 2>/dev/null || continue
                    rm -rf "$dst" 2>/dev/null || true
                    if mknod "$dst" c 0 0 2>/dev/null && [ -c "$dst" ]; then
                        chmod 0000 "$dst" 2>/dev/null || true
                    else
                        rm -f "$dst" 2>/dev/null || true
                    fi
                    ;;
            esac
        done
    fi

    if [ -s "$OVL_MANIFEST" ]; then
        while IFS='|' read -r sf tgt sc md on; do
            [ -z "$tgt" ] || [ ! -f "$sf" ] && continue
            case "$tgt" in
                /system/*|/vendor/*|/product/*|/odm/*|/system_ext/*)
                    dst="$MODDIR$tgt"
                    mkdir -p "$(dirname "$dst")" 2>/dev/null || continue
                    rm -rf "$dst" 2>/dev/null || true
                    ln -f "$sf" "$dst" 2>/dev/null || cp -pf "$sf" "$dst" 2>/dev/null || continue
                    chmod "$md" "$dst" 2>/dev/null || true
                    chcon "$sc" "$dst" 2>/dev/null || true
                    ;;
            esac
        done < "$OVL_MANIFEST"
    fi

    for pdir in system vendor product odm system_ext; do
        [ -d "$MODDIR/$pdir" ] && find "$MODDIR/$pdir" -type d -empty -delete 2>/dev/null || true
    done

    staged="$(find "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" "$MODDIR/system_ext" \( -type f -o -type c \) 2>/dev/null | wc -l | tr -d ' ')"
    [ -z "$staged" ] && staged=0

    [ "$_NM_PROBED" -eq 0 ] && probe_nm_driver >/dev/null 2>&1 || true
    if [ -n "$NM_BIN" ] && [ "$NM_READY" -eq 1 ]; then
        "$NM_BIN" module unload "$MODDIR" >/dev/null 2>&1 || true
        if [ "$staged" -gt 0 ]; then
            "$NM_BIN" module load "$MODDIR" >/dev/null 2>&1 || true
        fi
    fi
    return 0
}

# Fast single-pass awk target collector from hide.txt + inline HIDE_PATHS
collect_targets() {
    {
        [ -f "$HIDE_TXT" ] && cat "$HIDE_TXT"
        printf '\n%s\n' "${HIDE_PATHS:-}"
    } | awk '
        {
            sub(/\r$/, "")
            gsub(/^[ \t]+|[ \t]+$/, "")
            if ($0 == "" || $0 ~ /^#/) next
            if ($0 !~ /^\//) next
            gsub(/\/+/, "/")
            if ($0 != "/") sub(/\/+$/, "")
            if ($0 == "/") next
            if (!seen[$0]++) print $0
        }
    '
}

sync_unhidden_targets() {
    ACTIVE_LIST="$(collect_targets)"
    dedupe_manifest
    [ -s "$MANIFEST" ] || return 0

    [ "$_NM_PROBED" -eq 0 ] && probe_nm_driver >/dev/null 2>&1 || true
    TMP_MANIFEST="$MANIFEST.tmp"
    : > "$TMP_MANIFEST"
    reverted=0

    while IFS='|' read -r orig_path bpath se_ctx; do
        [ -z "$orig_path" ] && continue
        if printf '%s\n' "$ACTIVE_LIST" | grep -Fxq "$orig_path"; then
            printf '%s|%s|%s\n' "$orig_path" "$bpath" "$se_ctx" >> "$TMP_MANIFEST"
        else
            [ -n "$NM_BIN" ] && "$NM_BIN" rule del "$orig_path" >/dev/null 2>&1 || true
            umount -l "$orig_path" 2>/dev/null || true

            pfx="$(path_prefix "$orig_path")"
            rm -rf "$STRONG_VAULT/${pfx}."* 2>/dev/null || true

            if [ -e "$bpath" ] || [ -L "$bpath" ]; then
                rm -rf "$orig_path" 2>/dev/null || true
                mkdir -p "$(dirname "$orig_path")" 2>/dev/null || true
                cp -af "$bpath" "$orig_path" 2>/dev/null || true
                chcon "$se_ctx" "$orig_path" 2>/dev/null || true
            fi
            rm -rf "$bpath" "$BACKUP_VAULT/${pfx}."* 2>/dev/null || true
            echo "[RESTORED] $orig_path"
            reverted=1
        fi
    done < "$MANIFEST"
    mv -f "$TMP_MANIFEST" "$MANIFEST"
    chmod 0600 "$MANIFEST" 2>/dev/null || true
    [ "$reverted" -eq 1 ] && [ "${SKIP_NM_RELOAD:-0}" != "1" ] && sync_nomount_module >/dev/null 2>&1 || true
}

hide_target() {
    target="$(normalize_path "$1" 2>/dev/null || true)"
    if [ -z "$target" ] || ! is_valid_target "$target"; then
        echo "[SKIP] Invalid or protected path: $1"
        return 1
    fi

    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        if awk -F'|' -v p="$target" '$1==p {found=1} END{exit !found}' "$MANIFEST" 2>/dev/null; then
            apply_vfs_hide "$target" >/dev/null 2>&1 || true
            echo "[ACTIVE] Already hidden: $target"
        else
            echo "[WARN] Path not found: $target"
        fi
        return 0
    fi

    if ! backup_to_vault "$target"; then
        echo "[ERROR] Backup failed: $target"
        return 1
    fi

    case "$target" in
        /data/*)
            pfx="$(path_prefix "$target")"
            slot="$(vault_slot_name "$target")"
            sv_quarantine="$STRONG_VAULT/$slot"

            rm -rf "$STRONG_VAULT/${pfx}."* 2>/dev/null || true
            mv -f "$target" "$sv_quarantine" 2>/dev/null || rm -rf "$target" 2>/dev/null
            apply_vfs_hide "$target" >/dev/null 2>&1 || true

            if [ ! -e "$target" ] && [ ! -L "$target" ]; then
                echo "[HIDDEN] /data quarantined (single slot): $target"
            else
                echo "[ERROR] Could not hide /data target (in use?): $target"
                return 1
            fi
            ;;
        *)
            if apply_vfs_hide "$target"; then
                echo "[HIDDEN] EROFS NoMount whiteout active: $target"
            else
                echo "[ERROR] NoMount rule failed: $target"
                return 1
            fi
            ;;
    esac
}
