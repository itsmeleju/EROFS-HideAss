#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/common.sh

MODDIR="/data/adb/modules/EROFS-HideAss"
BASE_DIR="/data/adb/EROFS-HideAss"
BACKUP_VAULT="$BASE_DIR/backup_vault"
STRONG_VAULT="$BASE_DIR/strong_vault"
MANIFEST="$BASE_DIR/state.manifest"
HIDE_TXT="$BASE_DIR/hide.txt"

mkdir -p "$BACKUP_VAULT" "$STRONG_VAULT"
chmod 0700 "$BASE_DIR" "$BACKUP_VAULT" "$STRONG_VAULT" 2>/dev/null || true
[ -f "$MANIFEST" ] || : > "$MANIFEST"

# Ensure hide.txt exists and stays linked inside MODDIR
if [ ! -f "$HIDE_TXT" ]; then
    if [ -f "$MODDIR/hide.txt" ] && [ ! -L "$MODDIR/hide.txt" ]; then
        mv -f "$MODDIR/hide.txt" "$HIDE_TXT"
    else
        : > "$HIDE_TXT"
    fi
fi
if [ ! -L "$MODDIR/hide.txt" ]; then
    rm -f "$MODDIR/hide.txt" 2>/dev/null || true
    ln -sf "$HIDE_TXT" "$MODDIR/hide.txt" 2>/dev/null || true
fi

# Check NoMount & Zygisk/ReZygisk dependencies
check_deps() {
    HAS_NOMOUNT=0
    HAS_ZYGISK=0
    ZYGISK_NAME="None"

    if command -v nm >/dev/null 2>&1 || [ -c /dev/nomount ]; then
        HAS_NOMOUNT=1
    fi

    for zmod in /data/adb/modules/rezygisk /data/adb/modules/zygisksu /data/adb/modules/*zygisk*; do
        if [ -d "$zmod" ] && [ ! -f "$zmod/disable" ] && [ ! -f "$zmod/remove" ]; then
            HAS_ZYGISK=1
            ZYGISK_NAME="$(basename "$zmod")"
            break
        fi
    done

    export HAS_NOMOUNT HAS_ZYGISK ZYGISK_NAME
}

# Clean up any detectable mount leaks, legacy folders, or temp artifacts
cleanup_leaks() {
    # Remove legacy directory from older builds if present
    [ -d /data/EROFS-HideAss ] && rm -rf /data/EROFS-HideAss 2>/dev/null || true

    # Scrub any stale probe files inside vaults
    find "$BASE_DIR" -name ".rw_probe_*" -delete 2>/dev/null || true

    # Unmount any accidental bind-mounts referencing our vault or tracked targets
    awk '$0 ~ /EROFS-HideAss|strong_vault|backup_vault/ {print $2}' /proc/mounts 2>/dev/null | while IFS= read -r mpt; do
        [ -n "$mpt" ] && umount -l "$mpt" 2>/dev/null || true
    done

    # Harden NoMount against isolated detector processes
    if command -v nm >/dev/null 2>&1; then
        nm uid block_isolated on >/dev/null 2>&1 || true
    fi
}

# Generate opaque random token
gen_token() {
    tr -dc 'a-z0-9' </dev/urandom 2>/dev/null | head -c 8 || echo "9x7k2m4q"
}

# Backup original file/folder to /data/adb/EROFS-HideAss/backup_vault/
backup_to_vault() {
    src="$1"
    [ -e "$src" ] || [ -L "$src" ] || return 1

    # Skip if already backed up
    grep -q "^${src}|" "$MANIFEST" 2>/dev/null && return 0

    safe_name="$(printf '%s' "$src" | sed 's|/|__|g')"
    tok="$(gen_token)"
    bpath="$BACKUP_VAULT/${safe_name}.${tok}"

    se_ctx="$(ls -Zd "$src" 2>/dev/null | awk '{print $1}')"
    [ -z "$se_ctx" ] && se_ctx="u:object_r:system_file:s0"

    if cp -af "$src" "$bpath" 2>/dev/null; then
        printf '%s|%s|%s\n' "$src" "$bpath" "$se_ctx" >> "$MANIFEST"
        return 0
    fi
    return 1
}

# Apply real-time NoMount VFS hiding using strong_vault nodes (zero /proc/mounts footprint)
apply_vfs_hide() {
    target="$1"
    command -v nm >/dev/null 2>&1 || return 1

    nm rule del "$target" >/dev/null 2>&1 || true

    # Primary: Kernel VFS whiteout (returns pure ENOENT immediately in real time)
    if nm rule add --whiteout "$target" >/dev/null 2>&1; then
        return 0
    fi

    # Fallback: Redirect to isolated empty node inside strong_vault
    tok="$(gen_token)"
    if [ -d "$target" ]; then
        sv_dir="$STRONG_VAULT/.opq_${tok}"
        mkdir -p "$sv_dir"
        nm rule add --opaque "$target" "$sv_dir" >/dev/null 2>&1
    else
        sv_file="$STRONG_VAULT/.void_${tok}"
        : > "$sv_file"
        nm rule add "$target" "$sv_file" >/dev/null 2>&1
    fi
}

# Collect combined paths from hide.txt and HIDE_PATHS (strips CR, spaces, comments)
collect_targets() {
    txt_paths=""
    if [ -f "$HIDE_TXT" ]; then
        txt_paths="$(tr -d '\r' < "$HIDE_TXT" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/$||' | grep -v '^#' | sed '/^$/d')"
    fi

    inline_paths="$(printf '%s\n' "${HIDE_PATHS:-}" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|/$||' | grep -v '^#' | sed '/^$/d')"

    printf '%s\n%s\n' "$txt_paths" "$inline_paths" | sed '/^$/d' | awk '!seen[$0]++'
}

# Sync manifest: restore any path removed by user from hide.txt / HIDE_PATHS
sync_unhidden_targets() {
    ACTIVE_LIST="$(collect_targets)"
    [ -s "$MANIFEST" ] || return 0

    TMP_MANIFEST="$MANIFEST.tmp"
    : > "$TMP_MANIFEST"

    while IFS='|' read -r orig_path bpath se_ctx; do
        [ -z "$orig_path" ] && continue
        if printf '%s\n' "$ACTIVE_LIST" | grep -Fxq "$orig_path"; then
            printf '%s|%s|%s\n' "$orig_path" "$bpath" "$se_ctx" >> "$TMP_MANIFEST"
        else
            command -v nm >/dev/null 2>&1 && nm rule del "$orig_path" >/dev/null 2>&1 || true
            umount -l "$orig_path" 2>/dev/null || true

            # Clean matching strong_vault quarantine copy if present
            safe_name="$(printf '%s' "$orig_path" | sed 's|/|__|g')"
            rm -rf "$STRONG_VAULT/${safe_name}."* 2>/dev/null || true

            # Restore original from backup_vault
            if [ -e "$bpath" ] || [ -L "$bpath" ]; then
                rm -rf "$orig_path" 2>/dev/null || true
                mkdir -p "$(dirname "$orig_path")" 2>/dev/null || true
                cp -af "$bpath" "$orig_path" 2>/dev/null || true
                chcon "$se_ctx" "$orig_path" 2>/dev/null || true
            fi
            rm -rf "$bpath"
            echo "↩️ Restored: $orig_path"
        fi
    done < "$MANIFEST"
    mv "$TMP_MANIFEST" "$MANIFEST"
}

# Real-time hide handler
hide_target() {
    target="${1%/}"
    [ -z "$target" ] && return 1

    # Already hidden & tracked in manifest
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        if grep -q "^${target}|" "$MANIFEST" 2>/dev/null; then
            apply_vfs_hide "$target" >/dev/null 2>&1 || true
            echo "✅ Hidden (Active): $target"
        else
            echo "⚠️ Not found: $target"
            echo "   👉 Check spelling in hide.txt"
        fi
        return 0
    fi

    # 1. Backup original into /data/adb/EROFS-HideAss/backup_vault/
    if ! backup_to_vault "$target"; then
        echo "❌ Backup failed: $target"
        echo "   👉 Check /data free space & root permissions."
        return 1
    fi

    # 2. Apply real-time hide by partition type
    case "$target" in
        /data/*)
            # Move/quarantine into strong_vault + apply VFS whiteout (instant, zero reboot)
            safe_name="$(printf '%s' "$target" | sed 's|/|__|g')"
            sv_quarantine="$STRONG_VAULT/${safe_name}.$(gen_token)"
            mv -f "$target" "$sv_quarantine" 2>/dev/null || rm -rf "$target" 2>/dev/null
            apply_vfs_hide "$target" >/dev/null 2>&1 || true

            if [ ! -e "$target" ]; then
                echo "🛡️ Hidden live (/data): $target"
            else
                echo "❌ Failed to hide /data path: $target"
                echo "   👉 Close apps locking this file and tap Action again."
            fi
            ;;
        *)
            # Read-only EROFS partitions (/system, /vendor, /product, /prism, /odm, /system_ext)
            # Real-time VFS whiteout via NoMount (zero /proc/mounts leak, no reboot required)
            if apply_vfs_hide "$target"; then
                echo "🛡️ Hidden live (EROFS VFS): $target"
            else
                echo "❌ NoMount VFS hook failed: $target"
                echo "   👉 Ensure NoMount module is enabled & reboot once."
            fi
            ;;
    esac
}
