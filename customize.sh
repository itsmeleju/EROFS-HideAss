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

log_ui "=========================================="
log_ui "  🛡️  EROFS-HideAss  |  v1.1.0"
log_ui "  👤  Created by NoobieThingZ.org"
log_ui "  👤  follow us on https://t.me/Bootloopzz"
log_ui "=========================================="

# 1. Partition & Filesystem Check
log_ui "💾 [1/3] Checking Mounted Partitions..."
PARTS="/ /system /system_root /system_ext /product /vendor /odm /prism /optics /vendor_dlkm /system_dlkm /data"
FOUND_ANY=0

for mp in $PARTS; do
    line="$(awk -v m="$mp" '$2 == m {print $3, $4; exit}' /proc/mounts 2>/dev/null)"
    if [ -n "$line" ]; then
        fstype="$(printf '%s' "$line" | awk '{print $1}')"
        opts="$(printf '%s' "$line" | awk '{print $2}' | cut -d',' -f1)"
        log_ui "   • $mp -> $fstype ($opts)"
        FOUND_ANY=1
    fi
done

if [ "$FOUND_ANY" -eq 0 ]; then
    log_ui "   ⚠️ Could not read /proc/mounts details."
fi

# 2. Kernel Hooks & Module Configs Check
log_ui "🧬 [2/3] Checking Kernel Hooks & Configs..."
KVER="$(uname -r 2>/dev/null || echo unknown)"
log_ui "   • Kernel: $KVER"

# Check kernel filesystem & namespace support
if grep -qw "erofs" /proc/filesystems 2>/dev/null; then
    log_ui "   ✅ EROFS kernel driver: Supported"
else
    log_ui "   ℹ️ EROFS kernel driver: Not active"
fi

if grep -qw "overlay" /proc/filesystems 2>/dev/null; then
    log_ui "   ✅ OverlayFS / Mount NS: Supported"
else
    log_ui "   ⚠️ OverlayFS: Not listed in /proc/filesystems"
fi

# Check KernelSU / Zygisk / ReZygisk hooks
if [ -d /data/adb/ksu ] || grep -qi "ksu_" /proc/kallsyms 2>/dev/null; then
    log_ui "   ✅ KernelSU hooks: Detected"
else
    log_ui "   ℹ️ KernelSU hooks: Standard/Magisk environment"
fi

ZYG_FOUND=0
for z in /data/adb/modules/rezygisk /data/adb/modules/zygisksu /data/adb/modules/*zygisk*; do
    if [ -d "$z" ] && [ ! -f "$z/disable" ] && [ ! -f "$z/remove" ]; then
        log_ui "   ✅ Zygisk engine: $(basename "$z")"
        ZYG_FOUND=1
        break
    fi
done
[ "$ZYG_FOUND" -eq 0 ] && log_ui "   ⚠️ Warning: Zygisk or ReZygisk not active!"

# Check NoMount driver
if command -v nm >/dev/null 2>&1 || [ -c /dev/nomount ] || [ -d /data/adb/modules/nomount ]; then
    log_ui "   ✅ NoMount VFS driver: Detected"
else
    log_ui "   ⚠️ Warning: NoMount module not found!"
fi

# 3. Initialize Vaults & Persistent hide.txt
log_ui "📁 [3/3] Setting up Vaults & Permissions..."
mkdir -p "$BACKUP_VAULT" "$STRONG_VAULT"
chmod 0700 "$BASE_DIR" "$BACKUP_VAULT" "$STRONG_VAULT"

# Preserve existing hide.txt across updates; link inside MODPATH for easy editing
if [ ! -f "$BASE_DIR/hide.txt" ]; then
    cp -f "$MODPATH/hide.txt" "$BASE_DIR/hide.txt"
fi
rm -f "$MODPATH/hide.txt"
ln -sf "$BASE_DIR/hide.txt" "$MODPATH/hide.txt"

set_perm_recursive "$MODPATH" 0 0 0755 0755

log_ui "=========================================="
log_ui "✅ Installation Complete!"
log_ui "🔄 Please reboot your device once."
log_ui "=========================================="
