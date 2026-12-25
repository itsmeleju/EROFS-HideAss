#!/system/bin/sh
# /data/adb/modules/EROFS-HideAss/customize.sh

SKIPUNZIP=0

log_ui() {
    if command -v ui_print >/dev/null 2>&1; then
        ui_print "$1"
    else
        echo "$1"
    fi
}

BASE_DIR="/data/adb/EROFS-HideAss"
BACKUP_VAULT="$BASE_DIR/backup_vault"
STRONG_VAULT="$BASE_DIR/strong_vault"
OVERLAY_DIR="$BASE_DIR/overlay_files"

log_ui "=========================================="
log_ui "  EROFS-HideAss  |  v2.1.1"
log_ui "  Created by NoobieThingZ.org"
log_ui "=========================================="

# 1. Partition & Filesystem Check
log_ui "[1/3] Checking Mounted Partitions..."
PARTS="/ /system /system_root /system_ext /product /vendor /odm /prism /optics /vendor_dlkm /system_dlkm /data"
FOUND_ANY=0

for mp in $PARTS; do
    line="$(awk -v m="$mp" '$2 == m {print $3, $4; exit}' /proc/mounts 2>/dev/null)"
    if [ -n "$line" ]; then
        fstype="$(printf '%s' "$line" | awk '{print $1}')"
        opts="$(printf '%s' "$line" | awk '{print $2}' | cut -d',' -f1)"
        log_ui "   * $mp -> $fstype ($opts)"
        FOUND_ANY=1
    fi
done
[ "$FOUND_ANY" -eq 0 ] && log_ui "   ! Could not read /proc/mounts details."

# 2. Initialize Persistent Vaults, Permissions & Live Driver Probe
log_ui "[2/3] Checking Kernel Hooks & Modules..."
log_ui "   * Kernel: $(uname -r 2>/dev/null || echo unknown)"

if grep -qw "erofs" /proc/filesystems 2>/dev/null; then
    log_ui "   [OK] EROFS kernel driver: Supported"
else
    log_ui "   [INFO] EROFS kernel driver: Not active"
fi

if grep -qw "overlay" /proc/filesystems 2>/dev/null; then
    log_ui "   [OK] OverlayFS / Mount NS: Supported"
else
    log_ui "   [WARN] OverlayFS not listed in /proc/filesystems"
fi

mkdir -p "$BACKUP_VAULT" "$STRONG_VAULT" "$OVERLAY_DIR"
chmod 0700 "$BASE_DIR" "$BACKUP_VAULT" "$STRONG_VAULT"
chmod 0755 "$OVERLAY_DIR"

# Preserve existing hide.txt & overlay.manifest across module updates
if [ ! -f "$BASE_DIR/hide.txt" ]; then
    cp -f "$MODPATH/hide.txt" "$BASE_DIR/hide.txt"
fi
rm -f "$MODPATH/hide.txt"
ln -sf "$BASE_DIR/hide.txt" "$MODPATH/hide.txt"
: > "$MODPATH/skip_mount"

[ -f "$BASE_DIR/state.manifest" ] || : > "$BASE_DIR/state.manifest"
[ -f "$BASE_DIR/overlay.manifest" ] || : > "$BASE_DIR/overlay.manifest"
chmod 0600 "$BASE_DIR/hide.txt" "$BASE_DIR/state.manifest" "$BASE_DIR/overlay.manifest" 2>/dev/null || true

set_perm_recursive "$MODPATH" 0 0 0755 0755
[ -d "$MODPATH/webroot" ] && set_perm_recursive "$MODPATH/webroot" 0 0 0755 0644
chmod 0644 "$MODPATH/module.prop" "$MODPATH/changelog.md" "$MODPATH/skip_mount" 2>/dev/null || true

# Use common.sh live probe (NoMount v2.4.0+ Built-in does not require /dev/nomount)
if [ -f "$MODPATH/common.sh" ]; then
    . "$MODPATH/common.sh" >/dev/null 2>&1 || true
    check_deps
    if [ "$HAS_ZYGISK" -eq 1 ]; then
        log_ui "   [OK] Zygisk engine: $ZYGISK_NAME $ZYGISK_VER"
    else
        log_ui "   [WARN] ReZygisk / Zygisk not active!"
    fi
    if [ "$NM_READY" -eq 1 ]; then
        log_ui "   [OK] NoMount VFS driver: Active ($NM_VER)"
    elif [ "$HAS_NOMOUNT" -eq 1 ]; then
        log_ui "   [WARN] NoMount installed ($NM_MOD_VER), driver not responding yet"
    else
        log_ui "   [WARN] NoMount module not detected!"
    fi
    dedupe_vaults >/dev/null 2>&1 || true
fi

# 3. Finish Setup
log_ui "[3/3] Vaults & WebUI Ready (skip_mount enabled)."
log_ui "=========================================="
log_ui "[DONE] Installed EROFS-HideAss v2.1.1"
log_ui "Open WebUI after reboot to manage Hide & Overlay."
log_ui "Please reboot your device once."
log_ui "=========================================="
