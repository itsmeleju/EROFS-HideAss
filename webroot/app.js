// EROFS-HideAss v2.1.1 — Lightweight KernelSU / Magisk WebUI Bridge
const API = "/data/adb/modules/EROFS-HideAss/webui_api.sh";
const TG_URL = "https://t.me/Bootloopzz";
const GH_URL = "https://github.com/itsmeleju/EROFS-HideAss";
const UPDATE_URL = "https://raw.githubusercontent.com/itsmeleju/EROFS-HideAss/main/update.json";
const CHANGELOG_URL = "https://raw.githubusercontent.com/itsmeleju/EROFS-HideAss/main/changelog.md";
const ZIP_URL = "https://github.com/itsmeleju/EROFS-HideAss/releases/latest/download/EROFS-HideAss.zip";
const BACKUP_DIR = "/data/adb/EROFS-HideAss/backup_vault";

const LOCAL_VERSION = "v2.1.1";
const LOCAL_VC = 211;

let stagedItems = [];
let latestZipUrl = ZIP_URL;
let currentStatus = null;
const busyKeys = new Set();
let toastTimer = null;

function shQ(s) {
  return "'" + String(s).replace(/'/g, "'\\''") + "'";
}

let cbSeq = 0;
function execRoot(cmd) {
  return new Promise((resolve) => {
    if (typeof ksu !== "undefined" && typeof ksu.exec === "function") {
      const cbName = "__erofs_cb_" + Date.now() + "_" + (++cbSeq);
      let done = false;
      const finish = (errno, stdout, stderr) => {
        if (done) return;
        done = true;
        try { delete window[cbName]; } catch (_) {}
        resolve({ errno: Number(errno) || 0, stdout: stdout || "", stderr: stderr || "" });
      };
      window[cbName] = finish;
      try {
        const ret = ksu.exec(cmd, "{}", cbName);
        if (typeof ret === "object" && ret && typeof ret.then === "function") {
          ret.then((r) => finish(r.errno, r.stdout, r.stderr)).catch((e) => finish(1, "", String(e)));
        }
      } catch (_) {
        try {
          ksu.exec(cmd, "{}", finish);
        } catch (err) {
          finish(1, "", String(err));
        }
      }
      setTimeout(() => finish(1, "", "Command timed out."), 20000);
      return;
    }
    if (cmd.includes(" status")) {
      resolve({
        errno: 0,
        stdout: JSON.stringify({
          state: "green",
          version: LOCAL_VERSION,
          versionCode: LOCAL_VC,
          nomountReady: true,
          nomountInstalled: true,
          nomountVersion: "Version: 24",
          nomountModVer: "2.4.0",
          nomountModuleActive: true,
          nomountStagedFiles: 1,
          zygiskRunning: true,
          zygiskDaemonAlive: true,
          zygiskName: "rezygisk",
          zygiskVersion: "v1.0.0",
          hideCount: 2,
          overlayCount: 0,
          mountLeaks: 0,
          backupCount: 2,
          strongCount: 1,
          backupDir: BACKUP_DIR,
          hidePaths: [
            { path: "/system/etc/init/cloudy.rc", status: "active" },
            { path: "/data/recovery", status: "hidden" }
          ],
          overlays: []
        }),
        stderr: ""
      });
    } else if (cmd.includes(" list_vault")) {
      resolve({ errno: 0, stdout: JSON.stringify({ backup: [], strong: [] }), stderr: "" });
    } else if (cmd.includes(" local_changelog")) {
      resolve({ errno: 0, stdout: "## v2.1.1\n- Preview mode (open inside KernelSU/Magisk WebUI).", stderr: "" });
    } else {
      resolve({ errno: 0, stdout: "[PREVIEW] " + cmd, stderr: "" });
    }
  });
}

const el = (id) => document.getElementById(id);

function escHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  }[c]));
}

function logConsole(line) {
  const out = el("consoleOut");
  if (!out) return;
  const ts = new Date().toLocaleTimeString([], { hour12: false });
  out.textContent += "\n[" + ts + "] " + line;
  out.scrollTop = out.scrollHeight;
}

function showToast(msg, type = "") {
  const t = el("toast");
  if (!t) return;
  t.textContent = msg;
  t.className = "toast" + (type ? " toast-" + type : "");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.add("hidden"), 2300);
}

// Lightweight touch/click ripple (transform/opacity only)
document.addEventListener("pointerdown", (e) => {
  const host = e.target.closest(".ripple-host");
  if (!host || host.disabled) return;
  const rect = host.getBoundingClientRect();
  const size = Math.max(rect.width, rect.height);
  const span = document.createElement("span");
  span.className = "ripple";
  span.style.width = span.style.height = size + "px";
  span.style.left = (e.clientX - rect.left - size / 2) + "px";
  span.style.top = (e.clientY - rect.top - size / 2) + "px";
  host.appendChild(span);
  span.addEventListener("animationend", () => span.remove(), { once: true });
}, { passive: true });

// Anti-multiclick wrapper: disables button, renders spinner, flashes ok/err on finish
async function withButtonLock(btn, busyText, fn, lockKey = null) {
  const key = lockKey || (btn ? btn.id : "");
  if (key && busyKeys.has(key)) return undefined;
  if (key) busyKeys.add(key);

  const origHTML = btn ? btn.innerHTML : "";
  const isTextBtn = btn && btn.classList.contains("btn");
  if (btn) {
    btn.disabled = true;
    btn.classList.remove("flash-ok", "flash-err");
    if (isTextBtn && busyText) {
      btn.innerHTML = '<span class="btn-spinner" aria-hidden="true"></span><span>' + escHtml(busyText) + '</span>';
    }
  }

  let ok = true;
  let result;
  try {
    result = await fn();
    if (result === false) ok = false;
  } catch (err) {
    ok = false;
    logConsole("[ERROR] " + (err && err.message ? err.message : String(err)));
  } finally {
    if (btn) {
      if (isTextBtn && busyText) btn.innerHTML = origHTML;
      btn.disabled = false;
      btn.classList.add(ok ? "flash-ok" : "flash-err");
      setTimeout(() => btn.classList.remove("flash-ok", "flash-err"), 420);
    }
    if (key) busyKeys.delete(key);
  }
  return result;
}

function fmtBytes(bytes) {
  if (!bytes && bytes !== 0) return "";
  if (bytes < 1024) return bytes + " B";
  if (bytes < 1048576) return (bytes / 1024).toFixed(1) + " KB";
  return (bytes / 1048576).toFixed(2) + " MB";
}

function setDot(id, color) {
  const d = el(id);
  if (!d) return;
  d.classList.remove("dot-green", "dot-orange", "dot-red");
  d.classList.add(color === "green" ? "dot-green" : (color === "red" ? "dot-red" : "dot-orange"));
}

function setTagBadge(id, text, cls) {
  const t = el(id);
  if (!t) return;
  t.textContent = text;
  t.className = "tag " + cls;
}

document.querySelectorAll(".nav-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    const tab = btn.dataset.tab;
    document.querySelectorAll(".nav-btn").forEach((b) => b.classList.toggle("active", b === btn));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.toggle("active", p.id === "tab-" + tab));
    if (tab === "home") refreshStatus(false);
  });
});

async function refreshStatus(showSpin = false) {
  const icon = el("refreshIcon");
  const btn = el("btnRefresh");
  if (showSpin) {
    if (btn) btn.disabled = true;
    if (icon) icon.classList.add("spinning");
  }

  try {
    const res = await execRoot("sh " + shQ(API) + " status");
    if (res.errno !== 0 || !res.stdout.trim()) {
      el("modStateText").textContent = "Error Reading State";
      el("modStateDesc").textContent = res.stderr || "Ensure root WebUI permissions are granted.";
      setDot("statusDot", "red");
      return false;
    }

    let data;
    try {
      data = JSON.parse(res.stdout.trim());
    } catch (e) {
      el("modStateText").textContent = "Parse Error";
      el("modStateDesc").textContent = res.stdout.slice(0, 120);
      setDot("statusDot", "red");
      return false;
    }
    currentStatus = data;

    el("topVer").textContent = data.version || LOCAL_VERSION;
    el("curVerLbl").textContent = data.version || LOCAL_VERSION;
    el("curVcLbl").textContent = data.versionCode || LOCAL_VC;
    el("clCurVer").textContent = data.version || LOCAL_VERSION;

    setDot("statusDot", data.state);
    const totalCfg = (data.hideCount || 0) + (data.overlayCount || 0);
    if (data.state === "green") {
      el("topSubtitle").textContent = "Active • Real-Time";
      el("modStateText").textContent = "Active & Running";
      el("modStateDesc").textContent = "Protecting paths in real time with zero mount leaks.";
    } else if (data.state === "orange") {
      if (data.mountLeaks > 0) {
        el("topSubtitle").textContent = "Leak Warning";
        el("modStateText").textContent = "Mount Leak Detected";
        el("modStateDesc").textContent = "Run Sync Now in HIDE tab to scrub stray mount entries.";
      } else if (!data.nomountReady && data.nomountInstalled && totalCfg > 0) {
        el("topSubtitle").textContent = "Driver Pending";
        el("modStateText").textContent = "Waiting for NoMount";
        el("modStateDesc").textContent = "Paths are saved, but NoMount CLI isn't responding yet. Check NoMount app or reboot.";
      } else {
        el("topSubtitle").textContent = "Running • Idle";
        el("modStateText").textContent = "Running (Not Configured)";
        el("modStateDesc").textContent = "Module is ready. Add paths or overlays in the HIDE tab.";
      }
    } else {
      el("topSubtitle").textContent = "Missing Modules";
      el("modStateText").textContent = "Dependencies Missing";
      el("modStateDesc").textContent = "Install NoMount + ReZygisk (links in ABOUT tab), then reboot.";
    }

    setDot("zygDot", data.zygiskRunning ? "green" : "red");
    el("zygState").textContent = data.zygiskRunning ? "Running" : "Missing";
    const zShortVer = data.zygiskVersion ? String(data.zygiskVersion).split(" ")[0] : "";
    el("zygMeta").textContent = data.zygiskRunning
      ? (data.zygiskName + (zShortVer ? " • " + zShortVer : ""))
      : "Not installed";

    setDot("nmDot", data.nomountReady ? "green" : (data.nomountInstalled ? "orange" : "red"));
    el("nmState").textContent = data.nomountReady ? "Running" : (data.nomountInstalled ? "Stopped" : "Missing");
    const nmDetails = [];
    if (data.nomountVersion) nmDetails.push(data.nomountVersion);
    if (data.nomountModVer && !String(data.nomountVersion || "").includes(data.nomountModVer)) {
      nmDetails.push("Mod " + data.nomountModVer);
    }
    el("nmMeta").textContent = nmDetails.join(" • ") || "—";

    const nmModLine = el("nmModLine");
    if (data.nomountReady && data.nomountStagedFiles > 0) {
      nmModLine.textContent = (data.nomountModuleActive ? "NM Tab: Loaded (" : "NM Staged (") + data.nomountStagedFiles + " files)";
      nmModLine.classList.remove("hidden");
    } else if (data.nomountReady) {
      nmModLine.textContent = "NM Rules Mode (0 EROFS files)";
      nmModLine.classList.remove("hidden");
    } else {
      nmModLine.classList.add("hidden");
    }

    if (data.nomountReady) setTagBadge("aboutNmBadge", "Active", "tag-ok");
    else if (data.nomountInstalled) setTagBadge("aboutNmBadge", "Stopped", "tag-warn");
    else setTagBadge("aboutNmBadge", "Missing", "tag-err");

    if (data.zygiskRunning) setTagBadge("aboutZygBadge", data.zygiskName, "tag-ok");
    else setTagBadge("aboutZygBadge", "Missing", "tag-err");

    el("kpiHide").textContent = data.hideCount;
    el("kpiOvl").textContent = data.overlayCount;
    el("kpiLeak").textContent = data.mountLeaks;
    el("vaultPath").textContent = data.backupDir || BACKUP_DIR;
    el("vaultBackupBadge").textContent = data.backupCount + " backup";
    el("vaultStrongBadge").textContent = data.strongCount + " strong";

    const total = data.hidePaths.length + data.overlays.length;
    el("activeCountMini").textContent = total + " total";
    const homeList = el("homePathList");
    if (total === 0) {
      homeList.innerHTML = '<div class="mini muted">No paths hidden or overlaid yet.</div>';
    } else {
      let html = "";
      data.hidePaths.forEach((item) => {
        html += '<div class="mini-item"><span class="tag tag-hide">HIDE</span><span>' + escHtml(item.path) + "</span></div>";
      });
      data.overlays.forEach((item) => {
        html += '<div class="mini-item"><span class="tag tag-ovl">OVL</span><span>' + escHtml(item.target) + " (" + escHtml(item.name) + ")</span></div>";
      });
      homeList.innerHTML = html;
    }

    const hideList = el("hideList");
    if (data.hidePaths.length === 0) {
      hideList.innerHTML = '<div class="mini muted">No hidden paths configured.</div>';
    } else {
      hideList.innerHTML = data.hidePaths.map((item) =>
        '<div class="list-row">' +
          '<div class="min0"><div class="list-path">' + escHtml(item.path) + '</div>' +
          '<div class="mini">' + (item.status === "hidden" ? "Hidden (/data)" : (item.status === "active" ? "Active (NoMount)" : "Pending")) + '</div></div>' +
          '<button class="del-x ripple-host" data-unhide="' + escHtml(item.path) + '" title="Unhide &amp; restore">&times;</button>' +
        '</div>'
      ).join("");
      hideList.querySelectorAll("[data-unhide]").forEach((b) => {
        b.addEventListener("click", () => {
          withButtonLock(b, "", () => removeHidePath(b.dataset.unhide), "unhide:" + b.dataset.unhide);
        });
      });
    }

    const ovlList = el("overlayList");
    if (data.overlays.length === 0) {
      ovlList.innerHTML = '<div class="mini muted">No file overlays configured.</div>';
    } else {
      ovlList.innerHTML = data.overlays.map((item) =>
        '<div class="list-row">' +
          '<div class="min0"><div class="list-path">' + escHtml(item.target) + '</div>' +
          '<div class="mini">' + escHtml(item.name) + " • mode " + escHtml(item.mode) + " • " + escHtml(item.status) + '</div></div>' +
          '<button class="del-x ripple-host" data-del-ovl="' + escHtml(item.target) + '" title="Remove overlay">&times;</button>' +
        '</div>'
      ).join("");
      ovlList.querySelectorAll("[data-del-ovl]").forEach((b) => {
        b.addEventListener("click", () => {
          withButtonLock(b, "", () => removeOverlay(b.dataset.delOvl), "delovl:" + b.dataset.delOvl);
        });
      });
    }
    return true;
  } finally {
    if (showSpin) {
      setTimeout(() => {
        if (icon) icon.classList.remove("spinning");
        if (btn) btn.disabled = false;
      }, 280);
    }
  }
}

async function openVaultModal() {
  execRoot("sh " + shQ(API) + " open_vault");
  const res = await execRoot("sh " + shQ(API) + " list_vault");
  let data = { backup: [], strong: [] };
  try { data = JSON.parse(res.stdout.trim()); } catch (_) {}

  const renderArr = (arr) => arr.length === 0
    ? '<div class="mini muted">Empty</div>'
    : arr.map((x) => '<div class="list-row"><span class="list-path">' + escHtml(x.name) + '</span><span class="mini">' + escHtml(x.type) + '</span></div>').join("");

  el("modalBackupList").innerHTML = renderArr(data.backup || []);
  el("modalStrongList").innerHTML = renderArr(data.strong || []);
  el("vaultModal").classList.remove("hidden");
  return true;
}

async function addHidePath() {
  const inp = el("hidePathInput");
  const path = inp.value.trim();
  if (!path.startsWith("/")) {
    logConsole("[ERROR] Enter an absolute path starting with '/' (e.g. /data/recovery)");
    showToast("Path must start with '/'", "err");
    return false;
  }
  logConsole(">> Hiding path: " + path);
  const res = await execRoot("sh " + shQ(API) + " hide_add " + shQ(path));
  if (res.stdout.trim()) logConsole(res.stdout.trim());
  if (res.stderr.trim()) logConsole("[STDERR] " + res.stderr.trim());
  inp.value = "";
  await refreshStatus(false);
  if (res.errno === 0) {
    showToast("Hide rule updated", "ok");
    return true;
  }
  showToast("Hide failed — check console", "err");
  return false;
}

async function removeHidePath(path) {
  logConsole(">> Restoring hidden path: " + path);
  const res = await execRoot("sh " + shQ(API) + " hide_del " + shQ(path));
  if (res.stdout.trim()) logConsole(res.stdout.trim());
  if (res.stderr.trim()) logConsole("[STDERR] " + res.stderr.trim());
  await refreshStatus(false);
  showToast(res.errno === 0 ? "Path restored" : "Restore failed", res.errno === 0 ? "ok" : "err");
  return res.errno === 0;
}

async function syncHideNow() {
  logConsole(">> Running full live sync...");
  const res = await execRoot("sh " + shQ(API) + " hide_sync");
  if (res.stdout.trim()) logConsole(res.stdout.trim());
  if (res.stderr.trim()) logConsole("[STDERR] " + res.stderr.trim());
  await refreshStatus(false);
  showToast(res.errno === 0 ? "Sync complete" : "Sync error", res.errno === 0 ? "ok" : "err");
  return res.errno === 0;
}

function renderStaged() {
  const box = el("stagedQueue");
  const saveBtn = el("btnSaveOverlays");
  const batchBox = el("batchDirBox");
  saveBtn.disabled = stagedItems.length === 0;
  batchBox.classList.toggle("hidden", stagedItems.length < 2);

  if (stagedItems.length === 0) {
    box.innerHTML = "";
    return;
  }

  box.innerHTML = stagedItems.map((it) =>
    '<div class="staged-item">' +
      '<div class="staged-head">' +
        '<span class="staged-name">' + escHtml(it.name) + (it.size ? ' <span class="mini">(' + fmtBytes(it.size) + ')</span>' : '') + '</span>' +
        '<button class="del-x ripple-host" data-rm-stage="' + escHtml(it.id) + '" title="Remove">&times;</button>' +
      '</div>' +
      '<input class="input full" data-stage-tgt="' + escHtml(it.id) + '" type="text" placeholder="Target path (e.g. /system/etc/' + escHtml(it.name) + ')" value="' + escHtml(it.target) + '" autocapitalize="off" spellcheck="false">' +
    '</div>'
  ).join("");

  box.querySelectorAll("[data-rm-stage]").forEach((b) => {
    b.addEventListener("click", () => {
      stagedItems = stagedItems.filter((x) => x.id !== b.dataset.rmStage);
      renderStaged();
    });
  });
  box.querySelectorAll("[data-stage-tgt]").forEach((inp) => {
    inp.addEventListener("input", () => {
      const item = stagedItems.find((x) => x.id === inp.dataset.stageTgt);
      if (item) item.target = inp.value.trim();
    });
  });
}

function fileToBase64(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const res = String(reader.result || "");
      const idx = res.indexOf(",");
      resolve(idx >= 0 ? res.slice(idx + 1) : res);
    };
    reader.onerror = () => reject(reader.error || new Error("Read failed"));
    reader.readAsDataURL(file);
  });
}

async function saveAllOverlays() {
  if (stagedItems.length === 0) return false;

  for (const it of stagedItems) {
    if (!it.target || !it.target.startsWith("/")) {
      logConsole("[ERROR] Missing valid target path for: " + it.name);
      showToast("Fill target path for " + it.name, "err");
      return false;
    }
  }

  logConsole(">> Saving " + stagedItems.length + " overlay file(s)...");
  const progWrap = el("uploadProgWrap");
  const progBar = el("uploadProgBar");
  const progLbl = el("uploadProgLabel");
  progWrap.classList.remove("hidden");
  progBar.style.width = "0%";

  let okCount = 0;
  const remaining = [];

  for (let idx = 0; idx < stagedItems.length; idx++) {
    const it = stagedItems[idx];
    logConsole("   • Input: " + it.name + " -> " + it.target);
    progLbl.textContent = "Processing " + (idx + 1) + "/" + stagedItems.length + ": " + it.name;

    if (it.kind === "path") {
      const r = await execRoot("sh " + shQ(API) + " overlay_add_path " + shQ(it.srcPath) + " " + shQ(it.target) + " " + shQ(it.name));
      if (r.stdout.trim()) logConsole(r.stdout.trim());
      if (r.stderr.trim()) logConsole("[STDERR] " + r.stderr.trim());
      progBar.style.width = Math.round(((idx + 1) / stagedItems.length) * 100) + "%";
      if (r.errno === 0) okCount++; else remaining.push(it);
    } else {
      try {
        const b64 = await fileToBase64(it.file);
        const uid = "ovl_" + Date.now() + "_" + Math.floor(Math.random() * 9999);
        const st = await execRoot("sh " + shQ(API) + " upload_start " + shQ(uid));
        if (st.errno !== 0) throw new Error(st.stderr || "upload_start failed");

        const CHUNK = 24000;
        const totalChunks = Math.max(1, Math.ceil(b64.length / CHUNK));
        for (let i = 0; i < totalChunks; i++) {
          const slice = b64.slice(i * CHUNK, (i + 1) * CHUNK);
          const cr = await execRoot("sh " + shQ(API) + " upload_chunk " + shQ(uid) + " " + shQ(slice));
          if (cr.errno !== 0) throw new Error("Chunk " + (i + 1) + "/" + totalChunks + " failed");
          const overall = ((idx + (i + 1) / totalChunks) / stagedItems.length) * 100;
          progBar.style.width = Math.round(overall) + "%";
        }
        const cm = await execRoot("sh " + shQ(API) + " upload_commit " + shQ(uid) + " " + shQ(it.target) + " " + shQ(it.name));
        if (cm.stdout.trim()) logConsole(cm.stdout.trim());
        if (cm.stderr.trim()) logConsole("[STDERR] " + cm.stderr.trim());
        if (cm.errno === 0) okCount++; else remaining.push(it);
      } catch (err) {
        logConsole("[ERROR] Upload failed (" + it.name + "): " + err.message);
        remaining.push(it);
      }
    }
  }

  setTimeout(() => progWrap.classList.add("hidden"), 700);
  stagedItems = remaining;
  renderStaged();
  await refreshStatus(false);

  if (okCount > 0) {
    logConsole("[DONE] " + okCount + " overlay(s) saved. Reboot device for safe full execution.");
    el("btnRebootNow").classList.remove("hidden");
    showToast(okCount + " overlay(s) saved!", "ok");
    return remaining.length === 0;
  }
  showToast("Overlay save failed", "err");
  return false;
}

async function removeOverlay(target) {
  logConsole(">> Removing overlay: " + target);
  const res = await execRoot("sh " + shQ(API) + " overlay_del " + shQ(target));
  if (res.stdout.trim()) logConsole(res.stdout.trim());
  if (res.stderr.trim()) logConsole("[STDERR] " + res.stderr.trim());
  await refreshStatus(false);
  showToast(res.errno === 0 ? "Overlay removed" : "Remove failed", res.errno === 0 ? "ok" : "err");
  return res.errno === 0;
}

async function loadLocalChangelog() {
  const res = await execRoot("sh " + shQ(API) + " local_changelog");
  el("localChangelog").textContent = res.stdout.trim() || "No local changelog found.";
}

async function checkUpdates() {
  const st = el("updateStatus");
  st.textContent = "Checking GitHub for latest release...";

  let remote = null;
  let remoteCl = "";

  try {
    const r = await fetch(UPDATE_URL, { cache: "no-store" });
    if (r.ok) {
      remote = await r.json();
      const rc = await fetch(CHANGELOG_URL, { cache: "no-store" });
      if (rc.ok) remoteCl = await rc.text();
    }
  } catch (_) {}

  if (!remote) {
    const res = await execRoot("sh " + shQ(API) + " check_update");
    try {
      const parsed = JSON.parse(res.stdout.trim());
      if (parsed.ok && parsed.update) {
        remote = parsed.update;
        remoteCl = parsed.remoteChangelog || "";
      }
    } catch (_) {}
  }

  if (!remote || !remote.version) {
    st.textContent = "Could not reach GitHub. Check your internet connection.";
    showToast("Update check failed", "err");
    return false;
  }

  const curVc = (currentStatus && Number(currentStatus.versionCode)) || LOCAL_VC;
  const newVc = Number(remote.versionCode) || 0;
  latestZipUrl = remote.zipUrl || ZIP_URL;

  el("clNewVer").textContent = remote.version;
  el("remoteChangelog").textContent = remoteCl.trim() || "No release notes provided.";
  el("remoteClBox").classList.remove("hidden");

  if (newVc > curVc) {
    st.innerHTML = '<strong style="color:#60a5fa">Update available: ' + escHtml(remote.version) + '</strong> (code ' + newVc + ')';
    el("btnDownloadUpdate").classList.remove("hidden");
    showToast("Update " + remote.version + " available", "ok");
  } else {
    st.innerHTML = '<strong style="color:#4ade80">You are up to date</strong> (' + escHtml(remote.version) + ').';
    el("btnDownloadUpdate").classList.add("hidden");
    showToast("Up to date", "ok");
  }
  return true;
}

function openExternal(url) {
  execRoot("sh " + shQ(API) + " open_url " + shQ(url));
  try { window.open(url, "_blank"); } catch (_) {}
  showToast("Opening link...");
}

document.addEventListener("DOMContentLoaded", () => {
  el("btnRefresh").addEventListener("click", () => refreshStatus(true));
  el("btnOpenVault").addEventListener("click", (e) => withButtonLock(e.currentTarget, "Opening…", openVaultModal));
  el("btnCloseVault").addEventListener("click", () => el("vaultModal").classList.add("hidden"));
  el("vaultModal").addEventListener("click", (e) => {
    if (e.target === el("vaultModal")) el("vaultModal").classList.add("hidden");
  });
  el("btnCopyVaultPath").addEventListener("click", (e) => {
    const b = e.currentTarget;
    navigator.clipboard?.writeText(BACKUP_DIR).catch(() => {});
    showToast("Backup path copied", "ok");
    b.classList.add("flash-ok");
    setTimeout(() => b.classList.remove("flash-ok"), 420);
  });

  el("btnAddHide").addEventListener("click", (e) => withButtonLock(e.currentTarget, "Hiding…", addHidePath));
  el("hidePathInput").addEventListener("keydown", (e) => {
    if (e.key === "Enter") withButtonLock(el("btnAddHide"), "Hiding…", addHidePath);
  });
  el("btnSyncHide").addEventListener("click", (e) => withButtonLock(e.currentTarget, "Syncing…", syncHideNow));

  el("btnPickFiles").addEventListener("click", () => el("ovlFilePicker").click());
  el("ovlFilePicker").addEventListener("change", (e) => {
    const picked = Array.from(e.target.files || []);
    picked.forEach((file) => {
      stagedItems.push({
        id: "f_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7),
        kind: "file",
        file,
        name: file.name,
        size: file.size,
        target: ""
      });
      logConsole("[QUEUED] Selected file: " + file.name + " (" + fmtBytes(file.size) + ")");
    });
    if (picked.length > 0) showToast(picked.length + " file(s) staged");
    e.target.value = "";
    renderStaged();
  });

  el("btnToggleManualPath").addEventListener("click", () => {
    el("manualPathBox").classList.toggle("hidden");
  });
  el("btnStageManual").addEventListener("click", () => {
    const src = el("manualSrcPath").value.trim();
    const tgt = el("manualTgtPath").value.trim();
    if (!src.startsWith("/") || !tgt.startsWith("/")) {
      logConsole("[ERROR] Both source and target paths must start with '/'.");
      showToast("Use absolute '/' paths", "err");
      return;
    }
    const name = src.split("/").pop() || "file";
    stagedItems.push({
      id: "p_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7),
      kind: "path",
      srcPath: src,
      name,
      size: 0,
      target: tgt
    });
    logConsole("[QUEUED] Manual path: " + src + " -> " + tgt);
    el("manualSrcPath").value = "";
    el("manualTgtPath").value = "";
    showToast("Staged " + name, "ok");
    renderStaged();
  });

  el("btnApplyBatchDir").addEventListener("click", () => {
    const base = el("batchBaseDir").value.trim().replace(/\/+$/, "");
    if (!base.startsWith("/")) {
      logConsole("[ERROR] Batch dir must start with '/' (e.g. /system/etc)");
      showToast("Batch dir must start with '/'", "err");
      return;
    }
    stagedItems.forEach((it) => { it.target = base + "/" + it.name; });
    renderStaged();
    logConsole("[INFO] Filled target dir for all staged files: " + base + "/<file>");
    showToast("Target paths filled", "ok");
  });

  el("btnSaveOverlays").addEventListener("click", (e) => withButtonLock(e.currentTarget, "Saving…", saveAllOverlays));

  el("btnRebootNow").addEventListener("click", () => el("rebootModal").classList.remove("hidden"));
  el("btnCancelReboot").addEventListener("click", () => el("rebootModal").classList.add("hidden"));
  el("rebootModal").addEventListener("click", (e) => {
    if (e.target === el("rebootModal")) el("rebootModal").classList.add("hidden");
  });
  el("btnConfirmReboot").addEventListener("click", (e) => {
    withButtonLock(e.currentTarget, "Rebooting…", async () => {
      logConsole("[REBOOT] Sending reboot command...");
      await execRoot("sh " + shQ(API) + " reboot");
      return true;
    });
  });

  el("btnClearLog").addEventListener("click", () => {
    el("consoleOut").textContent = "[CLEARED]";
    showToast("Console cleared");
  });
  el("btnCopyLog").addEventListener("click", () => {
    navigator.clipboard?.writeText(el("consoleOut").textContent).catch(() => {});
    logConsole("[COPIED] Console output copied to clipboard.");
    showToast("Console copied", "ok");
  });

  document.querySelectorAll("[data-open-url]").forEach((b) => {
    b.addEventListener("click", () => openExternal(b.dataset.openUrl));
  });
  el("btnTelegram").addEventListener("click", () => openExternal(TG_URL));
  el("btnGithub").addEventListener("click", () => openExternal(GH_URL));
  el("btnCheckUpdate").addEventListener("click", (e) => withButtonLock(e.currentTarget, "Checking…", checkUpdates));
  el("btnDownloadUpdate").addEventListener("click", () => openExternal(latestZipUrl));

  refreshStatus(false);
  loadLocalChangelog();
});
