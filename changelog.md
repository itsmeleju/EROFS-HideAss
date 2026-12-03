## v1.1.0
- Deprecated remove.sh; unified into hide.sh + user-editable hide.txt
- Moved vaults to /data/adb/EROFS-HideAss/backup_vault/ and strong_vault/
- Added flashing partition filesystem (EROFS/EXT4/F2FS) & kernel hook diagnostics
- Real-time hiding via NoMount VFS & Zygisk/ReZygisk with zero /proc/mounts leaks
