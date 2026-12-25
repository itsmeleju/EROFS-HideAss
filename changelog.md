## v2.1.1-beta.1 (Testing Pre-Release)
> Testing build from the `testing` branch targeting NoMount v2.4.0+ Built-in compatibility.

- Fixed NoMount v2.4.0 Built-in driver detection (no longer requires `/dev/nomount`; probes `nm version`, `-v`, and `rule list` directly)
- Fixed file overlays getting stuck on "driver pending" and added NoMount module registration (`nm module load` + `skip_mount`) so staged EROFS rules can appear in NoMount's Modules tab
- Sped up boot (`service.sh`), sync (`hide.sh` / `action.sh`), and WebUI status polling via cached `nm` queries, single `nm module load` pass, and single-pass `awk` path parsing
- Hardened leak protection across `/proc/mounts` and `/proc/self/mountinfo` for ReZygisk and isolated detector processes
- Added WebUI anti-multiclick button locks, spinners, touch ripple, toast notifications, custom reboot modal, upload progress bar, and cleaner text wrapping
- Added Required Modules download links (NoMount & ReZygisk) and quick setup order in the ABOUT tab
