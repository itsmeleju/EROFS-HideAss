# 🚀 EROFS-HideAss
**⚡ Real-Time Path Hiding Module for Android**

*Hide unwanted paths. Protect your original files. Restore everything with ease.*

EROFS-HideAss is a real-time file and folder hiding module designed especially for Android devices **using EROFS (Read-Only Filesystem).**

Powered by **NoMount VFS + Zygisk/ReZygisk**, it helps hide selected paths from detection without modifying ROM files, rebuilding system img, or reflashing your ROM.

Whether you're dealing with EROFS read-only limitations or unwanted file detection causing integrity issues, EROFS-HideAss provides a unified and convenient solution.<br>
*Flashable on any KernelSU | Magisk Managers* <br>

  Developed with ❤️ by [NoobieThingZ.org](https://t.me/Bootloopzz)


### ✨ Features<br>
**⚡ Real-Time Hiding** – Apply path-hiding changes without requiring a reboot.<br>
**🛡️[NoMount VFS](https://github.com/maxsteeel/nomount)** – Uses NoMount-based VFS filesystem path handling (kernel level driver integration needed).<br>
**🔗 Zygisk / ReZygisk** – Supports supported Zygisk environments.<br>
**📂 Easy Path Management** – Configure paths using a simple hide.txt file.<br>
**💾 Backup Vault** – Keeps original files safe for restoration.<br>
**🔒 Strong Vault** – Dedicated storage for real-time hiding operations.<br>
**🧹 Leak Cleanup** – Includes mount-related cleanup routines.<br>
**🔍 System Diagnostics** – Detects EROFS, EXT4, F2FS and checks kernel hooks during installation.<br>
**🚫 No ROM Rebuilding** – Avoid to modify system images or reflash your ROM.<br>

### 📱 Compatibility<br>

|Platform | Support |
| --- | --- |
| KernelSU | ✅  Supported |
| Magisk | ⚠️ Not Tested |
| Magisk | ⚠️ Not Tested |

| Filesystem | Support |
| --- | --- |
| EXT4 | ✅ Supported |
| F2FS | ✅ Supported |
| EROFS | ✅ Supported |

> [!NOTE]
> Actual compatibility support depends on your device, kernel, root environment, and integrated hooks.

## 📁 Module Structure

EROFS-HideAss/<br>
├── module.prop<br>
├── update.json<br>
├── changelog.md<br>
├── customize.sh       (Flashing UI + system diagnostics)<br>
├── common.sh          (Core engine + vaults + leak cleaner)<br>
├── hide.sh            (Real-time hiding runner)<br>
├── hide.txt           (User-editable path list)<br>
├── post-fs-data.sh    (Pre-boot synchronization)<br>
├── service.sh         (Late-boot sync + process lock + cleanup)<br>
├── action.sh          (Instant live sync without reboot)<br>
└── uninstall.sh       (Full restoration + cleanup)<br>

### ⚙️ How It Works

**EROFS-HideAss** uses a unified system built around hide.sh and hide.txt.

          📦 Flash Module ZIP
                  │
                  ▼
          🔍 System Diagnostics
                  │
                  ▼
             📄 hide.txt
                  │
                  ▼
              hide.sh
                  │
                  ▼
             common.sh
                  │
          ┌───────┴────────┐
          ▼                ▼
       NoMount         Zygisk /
         VFS            ReZygisk
          │                │
          └───────┬────────┘
                  │
                  ▼
          🔒 Hiding Operations
                  │
                  ▼
            🧹 Leak Cleanup

📝 Path Configuration

* 📌 One path per line.
* 📂 Both files and folders can be listed.
* ✏️ Edit hide.txt to manage your selected paths.
*⚙️ hide.sh starts with an empty HIDE_PATHS=''.
* 🚫 No deprecated remove.sh logic is used.<br>

### 📥 Installation
1. Download the latest EROFS-HideAss ZIP.
2. Open your KernelSU or Magisk manager.
3. Flash the module ZIP.
4. Check the installation diagnostics.
5. Reboot if required.
6. Configure your desired paths in /data/adb/EROFS-HideAss/hide.txt <br>

> [!CAUTION]
> This module is intended for Android customization and filesystem management.
Compatibility may vary depending on your device, ROM, kernel and root implementation.
Always maintain an independent backup of important files.
Restoration depends on the integrity and availability of the original backups.
No universal guarantee of hiding effectiveness or zero-leak behavior is implied.
Use responsibly and only on devices you own or are authorized to modify.

#### ❤️ Credits & Support

Project: EROFS-HideAss <br>
Developers: [NoobieThingZ.org](https://t.me/Bootloopzz)

⭐ If you find this project useful, consider giving the repository a Star!

🐛 Found a bug? Feel free to open an issue in the GitHub repository.

<p align="center">

__🚀 EROFS-HideAss__

Hide Smart. Restore Easy. Mod Freely.<br>
Made with ❤️ for the Android Community.

*© NoobieThingZ.org*

</p>
