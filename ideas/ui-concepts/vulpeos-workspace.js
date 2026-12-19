"use strict";

const localIcons = "../../assets/ui/icons/standard/glyph/";
const report = {
  name: "отчёт_сверки.txt", size: "2 КБ",
  text: "Мастерская\nСверка архива за четверг\n\nБумажные накладные совпали с описью.\nОригиналы в папке у стойки.\nДо понедельника коробки не перемещать."
};
const existingFiles = [
  { name: "шаблон_сверки.txt", size: "1 КБ", text: "Дата / номер коробки / совпадение с описью." }
];
const remoteFolders = new Map([
  ["/home", [{ name: "archive", path: "/home/archive" }, { name: "desktop", path: "/home/desktop" }]],
  ["/home/archive", [report, { name: "черновик.txt", size: "1 КБ", text: "Черновик учёта. Итоговые данные в отчёте." }, { name: "old", path: "/home/archive/old" }]],
  ["/home/archive/old", [{ name: "опись_март.txt", size: "3 КБ", text: "Отчёт за март." }]],
  ["/home/desktop", []]
]);
const localFiles = new Map(existingFiles.map(file => [file.name, file]));
const apps = {
  files: { title: "Файлы", glyph: "files", render: renderLocalFiles },
  mail: { title: "Почта", glyph: "mail", render: renderMail },
  tasks: { title: "Задачи", glyph: "tasks", render: renderTasks },
  notes: { title: "Заметки", glyph: "file", render: renderNotebook },
  programs: { title: "Программы", glyph: "terminal", render: renderPrograms }
};
const work = {
  mode: "session", viewer: "screen", terminal: true, terminalWide: false, viewerExpanded: false,
  app: "", localVisible: false, localFolder: "desktop",
  connection: "guest", reason: "", remotePath: "/home/archive", terminalPath: "/home",
  selectedFile: report.name, remoteResult: "Выбран отчёт",
  explorer: true, document: null, clipboard: null, drag: null, attached: false, sent: false,
  widgets: ["defense", "watch"], collapsed: new Set()
};
const pane = { terminal: $("#terminal-window"), viewer: $("#viewer-window") };
const divider = $("#terminal-divider");
const terminalWidthToggle = $("#terminal-width-toggle");
const filesBody = $("#local-app-body");
const output = $("#output");
const input = $("#terminal-input");
const commands = [];
let commandIndex = 0;
let terminalDraft = "";
let noticeTimer;

function glyph(name, root = iconRoot) {
  const el = document.createElement("img");
  el.src = root + name + ".svg";
  el.alt = "";
  el.draggable = false;
  return el;
}

function action(parent, text, handler, className = "") {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = text;
  button.className = className;
  button.onclick = handler;
  parent.append(button);
  return button;
}

function toast(message) {
  const box = $("#notice");
  box.textContent = message;
  box.hidden = false;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { box.hidden = true; }, 2300);
}

function setPressed(button, pressed) {
  button.setAttribute("aria-pressed", String(pressed));
}

function isConnected() {
  return ["guest", "write", "critical"].includes(work.connection);
}

function updateLayout() {
  const local = work.mode === "desktop";
  for (const button of $$("[data-workspace]")) setPressed(button, button.dataset.workspace === work.mode);
  for (const button of $$("[data-viewer]")) setPressed(button, button.dataset.viewer === work.viewer);
  $("#remote-screen").hidden = work.viewer !== "screen";
  $("#map-window").hidden = work.viewer !== "map";
  $("#viewer-caption").textContent = work.viewer === "screen" ? "Рабочая станция" : "Известные узлы";
  $("#local-app").hidden = !local || !work.localVisible;
  pane.terminal.hidden = divider.hidden = !work.terminal;
  pane.viewer.hidden = local;
  pane.viewer.classList.toggle("expanded", work.viewerExpanded);
  workspace.dataset.terminal = !work.terminal ? "hidden" : work.terminalWide ? "wide" : "normal";
  const maximize = $('[data-pane="viewer"][data-action="max"]');
  maximize.textContent = work.viewerExpanded ? "❐" : "□";
  maximize.title = work.viewerExpanded ? "Восстановить окно сеанса" : "Развернуть окно сеанса";
  maximize.setAttribute("aria-label", maximize.title);
  setPressed(maximize, work.viewerExpanded);
  terminalWidthToggle.textContent = work.terminalWide ? "⇤" : "⇥";
  terminalWidthToggle.title = work.terminalWide ? "Вернуть ширину терминала" : "Расширить терминал";
  terminalWidthToggle.setAttribute("aria-label", terminalWidthToggle.title);
  setPressed(terminalWidthToggle, work.terminalWide);
  for (const button of $$("[data-task]")) {
    const task = button.dataset.task;
    const opened = task === "terminal" ? work.terminal : task === "local" ? local && work.localVisible : !local;
    button.dataset.state = opened ? "active" : "hidden";
    setPressed(button, opened);
  }
  $('[data-task="local"]').hidden = !work.app;
}

function showMode(mode) {
  work.mode = mode;
  updateLayout();
}

function showViewer(view) {
  work.viewer = view;
  showMode("session");
}

function animatePane(target, kind) {
  if (motion.matches) return;
  target.animate([
    { opacity: .48, transform: kind === "maximize" ? "scale(.99)" : "translateY(7px)" },
    { opacity: 1, transform: "none" }
  ], { duration: 175, easing: "ease-out" });
}

for (const button of $$("[data-workspace]")) button.onclick = () => showMode(button.dataset.workspace);
for (const button of $$("[data-viewer]")) button.onclick = () => showViewer(button.dataset.viewer);
for (const button of $$("[data-pane]")) {
  button.onclick = () => {
    const id = button.dataset.pane;
    if (button.dataset.action === "max") {
      work.viewerExpanded = !work.viewerExpanded;
      updateLayout();
      animatePane(pane.viewer, "maximize");
      return;
    }
    if (id === "terminal") work.terminal = false;
    else work.mode = "desktop";
    updateLayout();
    $('[data-task="' + (id === "terminal" ? "terminal" : "screen") + '"]').focus();
  };
}
$("#home-task").onclick = () => showMode("desktop");
$('[data-task="terminal"]').onclick = () => {
  work.terminal = true;
  updateLayout();
  animatePane(pane.terminal, "restore");
  input.focus();
};
$('[data-task="screen"]').onclick = () => {
  showViewer(work.viewer);
  animatePane(pane.viewer, "restore");
};

function widthRange() {
  const styles = getComputedStyle(workspace);
  const min = parseFloat(styles.getPropertyValue("--terminal-min"));
  const reserved = parseFloat(styles.getPropertyValue("--center-min")) + parseFloat(styles.getPropertyValue("--divider"));
  return { min, max: Math.max(min, workspace.clientWidth - reserved) };
}

function syncDivider() {
  const { min, max } = widthRange();
  const width = Math.round(pane.terminal.getBoundingClientRect().width);
  divider.setAttribute("aria-valuemin", String(min));
  divider.setAttribute("aria-valuemax", String(max));
  divider.setAttribute("aria-valuenow", String(Math.max(min, Math.min(width, max))));
}

function setTerminalWidth(width) {
  const { min, max } = widthRange();
  workspace.style.setProperty("--terminal-width", Math.round(Math.max(min, Math.min(width, max))) + "px");
  syncDivider();
}

let savedTerminalWidth = "";
terminalWidthToggle.onclick = () => {
  work.terminalWide = !work.terminalWide;
  if (work.terminalWide) {
    savedTerminalWidth = workspace.style.getPropertyValue("--terminal-width");
    setTerminalWidth(Math.max(workspace.clientWidth * .44, pane.terminal.getBoundingClientRect().width + 55));
  } else if (savedTerminalWidth) {
    workspace.style.setProperty("--terminal-width", savedTerminalWidth);
  } else {
    workspace.style.removeProperty("--terminal-width");
  }
  updateLayout();
};

function resizeTerminal(width) {
  work.terminalWide = false;
  setTerminalWidth(width);
  updateLayout();
}

divider.onpointerdown = event => {
  if (event.button !== 0) return;
  event.preventDefault();
  divider.focus();
  divider.setPointerCapture(event.pointerId);
  const start = event.clientX;
  const width = pane.terminal.getBoundingClientRect().width;
  const drag = new AbortController();
  const options = { signal: drag.signal };
  workspace.classList.add("resizing");
  document.addEventListener("pointermove", next => {
    if (next.pointerId === event.pointerId) resizeTerminal(width + next.clientX - start);
  }, options);
  for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) {
    document.addEventListener(type, next => {
      if (next.pointerId !== event.pointerId) return;
      workspace.classList.remove("resizing");
      drag.abort();
    }, options);
  }
};

divider.onkeydown = event => {
  const width = pane.terminal.getBoundingClientRect().width;
  const { min, max } = widthRange();
  const step = event.shiftKey ? 50 : 16;
  const widths = { ArrowLeft: width - step, ArrowRight: width + step, Home: min, End: max };
  if (!Object.hasOwn(widths, event.key)) return;
  event.preventDefault();
  resizeTerminal(widths[event.key]);
};

new ResizeObserver(syncDivider).observe(pane.terminal);

function printLine(message, tone = "") {
  const line = document.createElement("p");
  line.className = message ? tone : "space";
  line.textContent = message;
  output.append(line);
  $("#console").scrollTop = $("#console").scrollHeight;
}

function recordEvent(origin, label, result, tone = "ok") {
  printLine("[" + origin + "] " + label, "command");
  printLine(result, tone);
  $("#console-origin").textContent = "Источник: " + origin;
}

function setRemoteResult(result) {
  work.remoteResult = result;
  $("#remote-result").textContent = result;
}

function setConnection(connection, reason = "") {
  work.connection = connection;
  work.reason = reason;
  if (isConnected()) work.visited = true;
  if (!isConnected()) {
    work.document = null;
    work.clipboard = null;
    work.terminalPath = "/home";
  }
  if (connection === "locked") {
    work.explorer = false;
    work.remotePath = "/home";
    work.selectedFile = null;
  }
  renderConnection();
  renderDesktop();
  renderWidgets();
  renderTask();
}

function openTestSession() {
  $("#scenario").value = "guest";
  setConnection("guest");
  recordEvent("Сеанс", "Мастерская · mst-03", "Открыт гостевой доступ.");
  showViewer("screen");
}

function enterTestSession(origin) {
  if (work.connection !== "locked") {
    recordEvent(origin, "Вход", "Экран входа сейчас закрыт.", "muted");
    return;
  }
  $("#scenario").value = "guest";
  setConnection("guest");
  recordEvent(origin, "Вход · mst-03", "Гостевой доступ открыт.");
}

function endSession(origin, reason, hideViewer) {
  $("#scenario").value = "offline";
  setConnection("ended", reason);
  recordEvent(origin, "Сеанс · mst-03", reason, "warn");
  work.viewerExpanded = false;
  if (hideViewer) showMode("desktop");
  else showViewer("screen");
}

function renderConnection() {
  const locked = work.connection === "locked";
  const connected = isConnected();
  const status = {
    guest: "Гостевой доступ", locked: "Ожидает входа", write: "Доступ на запись",
    critical: "Критический трейс", ended: "Сеанс закрыт"
  }[work.connection];
  $(".session-strip").dataset.connection = work.connection;
  $("#session-status").textContent = status;
  $("#session-toggle").textContent = locked || connected ? "Завершить" : "Открыть сеанс";
  $("#remote-lock").hidden = !locked;
  $("#remote-offline").hidden = locked || connected;
  $("#remote-offline-title").textContent = work.reason || "Сеанс завершён";
  $("#remote-desktop").hidden = !connected;
  $("#terminal-prompt").textContent = (connected ? "mst-03" : "home") + ":" + work.terminalPath + "$";
  $("#console-scope").textContent = connected ? "Рабочая станция" : "Свой ПК";
  currentId = connected ? "work" : "home";
  byId.get("work").access = connected;
  if (selected.kind === "node" && ["relay", "home", "work"].includes(selected.id)) selectNode(currentId);
  else { drawMap(); renderInspector(); }
  renderRemote();
}

$("#scenario").onchange = event => {
  const value = event.target.value;
  if (value === "offline") endSession("Сеанс", "Связь потеряна", false);
  else {
    setConnection(value);
    recordEvent("Сеанс", "Мастерская · mst-03", $("#session-status").textContent, value === "critical" ? "warn" : "ok");
    showViewer("screen");
  }
};
$("#session-toggle").onclick = () => {
  if (work.connection === "locked" || isConnected()) endSession("Сеанс", "Сеанс завершён", true);
  else openTestSession();
};
$("#viewer-close").onclick = () => {
  if (isConnected() || work.connection === "locked") endSession("Сеанс", "Сеанс завершён", true);
  else showMode("desktop");
  $('[data-task="screen"]').focus();
};
$("#remote-reopen").onclick = openTestSession;
$("#remote-signin").onclick = () => enterTestSession("Экран Cirrus");

function getRemoteFile(name = work.selectedFile) {
  return remoteFolders.get(work.remotePath).find(file => file.name === name && !file.path);
}

function focusRemoteFile(name) {
  work.selectedFile = name;
  for (const row of $$("#remote-list .file-row")) setPressed(row, row.dataset.file === name);
  $("#remote-copy").disabled = !getRemoteFile();
}

function openRemote(target) {
  if (!isConnected()) return;
  if (target.path) {
    work.remotePath = target.path;
    work.selectedFile = null;
    work.document = null;
    setRemoteResult("Папка открыта в проводнике");
    renderRemote();
    return;
  }
  work.document = target;
  setRemoteResult("Файл открыт в Блокноте");
  recordEvent("Мышь", "Просмотр · " + target.name, "Открыт в Блокноте Cirrus.");
  renderRemote();
}

function copyFromRemote(file, origin = "Мышь") {
  if (!isConnected() || !file || file.path) return;
  const existed = localFiles.has(file.name);
  if (!existed) localFiles.set(file.name, file);
  const result = existed ? "Файл уже есть на своём столе." : "Сохранено в /home/desktop";
  setRemoteResult(result);
  recordEvent(origin, "Копия на свой стол · " + file.name, result);
  renderDesktop();
  renderTask();
  if (work.widgets.includes("transfers")) renderWidgets();
  if (work.localVisible) renderLocalApp();
  toast(file.name + " · " + result);
}

function copyToRemote(file, origin = "Мышь") {
  if (!isConnected() || !file || file.path) return;
  if (work.connection !== "write") {
    const result = "Для записи нужен доступ";
    setRemoteResult(result);
    recordEvent(origin, "Вставка · " + file.name, result, "warn");
    return;
  }
  const list = remoteFolders.get(work.remotePath);
  const existed = list.some(item => item.name === file.name);
  if (!existed) list.push({ ...file });
  const result = existed ? "В этой папке уже есть такой файл" : "Скопировано в " + work.remotePath;
  setRemoteResult(result);
  recordEvent(origin, "Вставка · " + file.name, result);
  renderRemote();
}

function writeAttempt(file) {
  const result = work.connection === "write" ? "В этом демо запись показана через вставку файла." : "Гостю доступно чтение.";
  setRemoteResult(result);
  recordEvent("Мышь", "Переименование · " + file.name, result, "warn");
}

function fileRow(file) {
  const row = document.createElement("button");
  row.type = "button";
  row.className = "file-row";
  row.dataset.file = file.name;
  row.append(glyph(file.path ? "files" : "file", localIcons));
  const title = document.createElement("span");
  title.textContent = file.name;
  const sizeLabel = document.createElement("small");
  sizeLabel.textContent = file.path ? "Папка" : file.size;
  row.append(title, sizeLabel);
  setPressed(row, file.name === work.selectedFile);
  row.onclick = () => focusRemoteFile(file.name);
  row.ondblclick = () => openRemote(file);
  row.onkeydown = event => {
    if (event.key !== "Enter") return;
    event.preventDefault();
    openRemote(file);
  };
  row.oncontextmenu = event => {
    event.preventDefault();
    focusRemoteFile(file.name);
    const actions = [["Открыть", () => openRemote(file)]];
    if (!file.path) actions.push(
      ["Копировать", () => {
        work.clipboard = { direction: "home", file };
        setRemoteResult("Файл в буфере сеанса");
        renderDesktop();
      }],
      ["Копировать на свой стол", () => copyFromRemote(file)],
      ["Переименовать", () => writeAttempt(file)]
    );
    if (work.clipboard?.direction === "remote") actions.push(["Вставить", pasteToRemote]);
    showMenu(event, actions);
  };
  if (!file.path) bindDrag(row, file, "home");
  return row;
}

function renderRemote() {
  $("#remote-explorer").hidden = !work.explorer;
  $("#remote-path").textContent = work.remotePath;
  $("#up-folder").disabled = work.remotePath === "/home";
  $("#remote-list").replaceChildren(...remoteFolders.get(work.remotePath).map(fileRow));
  $("#remote-result").textContent = work.remoteResult;
  $("#remote-copy").disabled = !getRemoteFile();
  $("#remote-editor").hidden = !work.document;
  if (work.document) {
    $("#remote-doc-title").textContent = work.document.name;
    $("#remote-doc-text").textContent = work.document.text;
  }
}

function pasteToRemote() {
  if (work.clipboard?.direction === "remote") copyToRemote(work.clipboard.file);
}

$("#remote-shortcut").onclick = () => { work.explorer = true; renderRemote(); };
$("#remote-explorer-close").onclick = () => { work.explorer = false; renderRemote(); $("#remote-shortcut").focus(); };
$("#remote-editor-close").onclick = () => { work.document = null; renderRemote(); };
$("#up-folder").onclick = () => openRemote({ path: work.remotePath.slice(0, work.remotePath.lastIndexOf("/")) || "/home" });
$("#remote-copy").onclick = () => copyFromRemote(getRemoteFile());
$("#remote-list").oncontextmenu = event => {
  if (event.target.closest(".file-row")) return;
  event.preventDefault();
  if (work.clipboard?.direction === "remote") showMenu(event, [["Вставить", pasteToRemote]]);
};
function showMenu(event, actions) {
  const menu = $("#file-menu");
  menu.replaceChildren();
  for (const [title, run] of actions) action(menu, title, () => { menu.hidden = true; run(); });
  menu.hidden = false;
  menu.style.left = Math.min(event.clientX, innerWidth - menu.offsetWidth - 4) + "px";
  menu.style.top = Math.min(event.clientY, innerHeight - menu.offsetHeight - 4) + "px";
  menu.querySelector("button").focus();
}

document.addEventListener("pointerdown", event => {
  if (!event.target.closest("#file-menu")) $("#file-menu").hidden = true;
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && !$("#file-menu").hidden) {
    $("#file-menu").hidden = true;
    event.preventDefault();
  }
});

function bindDrag(element, file, direction) {
  element.draggable = true;
  element.ondragstart = event => {
    if (!isConnected()) { event.preventDefault(); return; }
    work.drag = { file, direction };
    event.dataTransfer.setData("application/x-vulpeos-demo", "file");
    event.dataTransfer.effectAllowed = "copy";
  };
  element.ondragend = () => {
    work.drag = null;
    for (const target of $$(".drop-ready")) target.classList.remove("drop-ready");
  };
}

function bindDrop(element, direction, copy) {
  element.ondragover = event => {
    if (work.drag?.direction !== direction) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = "copy";
    element.classList.add("drop-ready");
  };
  element.ondragleave = event => {
    if (!element.contains(event.relatedTarget)) element.classList.remove("drop-ready");
  };
  element.ondrop = event => {
    element.classList.remove("drop-ready");
    if (work.drag?.direction !== direction) return;
    event.preventDefault();
    const { file } = work.drag;
    work.drag = null;
    copy(file, "Перетаскивание");
  };
}

function pasteToHome() {
  if (work.clipboard?.direction === "home") copyFromRemote(work.clipboard.file);
}

bindDrop($("#local-desktop"), "home", copyFromRemote);
bindDrop($("#remote-screen"), "remote", copyToRemote);
for (const button of $$("[data-workspace]")) {
  const goingHome = button.dataset.workspace === "desktop";
  const direction = goingHome ? "home" : "remote";
  button.title = goingHome ? "Перетащи сюда файл с экрана Cirrus" : "Перетащи сюда файл со своего стола";
  button.ondragover = event => {
    if (work.drag?.direction !== direction) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = "copy";
    button.classList.add("drop-ready");
  };
  button.ondragleave = () => button.classList.remove("drop-ready");
  button.ondrop = event => {
    button.classList.remove("drop-ready");
    if (work.drag?.direction !== direction) return;
    event.preventDefault();
    const { file } = work.drag;
    work.drag = null;
    if (goingHome) {
      copyFromRemote(file, "Перетаскивание");
      showMode("desktop");
    } else {
      copyToRemote(file, "Перетаскивание");
      showViewer("screen");
    }
  };
}
$("#local-desktop").oncontextmenu = event => {
  if (event.target.closest("#local-app")) return;
  event.preventDefault();
  if (work.clipboard?.direction === "home") showMenu(event, [["Вставить", pasteToHome]]);
};

function putInClipboard(file) {
  work.clipboard = { direction: "remote", file };
  renderDesktop();
  toast(file.name + " · скопировано в буфер сеанса");
}

function renderDesktop() {
  const panel = $("#desktop-icons");
  panel.replaceChildren();
  for (const [id, app] of Object.entries(apps)) {
    const shortcut = action(panel, app.title, () => openLocal(id));
    shortcut.prepend(glyph(app.glyph));
  }
  for (const file of localFiles.values()) {
    const item = action(panel, "", () => openLocal("files", file));
    item.title = file.name;
    item.append(glyph("file"));
    addText(item, "span", file.name, "desktop-file-name");
    bindDrag(item, file, "remote");
    item.oncontextmenu = event => {
      event.preventDefault();
      event.stopPropagation();
      showMenu(event, [["Открыть", () => openLocal("files", file)], ["Копировать", () => putInClipboard(file)]]);
    };
  }
  $("#desktop-paste").disabled = work.clipboard?.direction !== "home";
}

$("#desktop-paste").onclick = pasteToHome;

function paintLocalWallpaper() {
  const wallpaper = $("#local-wallpaper");
  const width = wallpaper.clientWidth;
  const height = wallpaper.clientHeight;
  if (!width || !height) return;
  const ratio = Math.min(devicePixelRatio, 2);
  wallpaper.width = Math.round(width * ratio);
  wallpaper.height = Math.round(height * ratio);
  const paint = wallpaper.getContext("2d");
  paint.scale(ratio, ratio);
  const glow = paint.createRadialGradient(width * .75, height * .28, 0, width * .75, height * .28, width * .65);
  glow.addColorStop(0, "#485746");
  glow.addColorStop(.5, "#2a3b31");
  glow.addColorStop(1, "#17221d");
  paint.fillStyle = glow;
  paint.fillRect(0, 0, width, height);
  for (let band = 0; band < 21; band++) {
    paint.beginPath();
    const baseline = height * (.48 + band * .037);
    for (let x = 0; x <= width + 8; x += 8) {
      const fraction = x / width;
      const wave = Math.sin(fraction * 9 + band * .12) * height * .07;
      const fold = Math.sin(fraction * 3.5 - band * .055) * height * .16;
      if (x === 0) paint.moveTo(x, baseline + wave + fold);
      else paint.lineTo(x, baseline + wave + fold);
    }
    paint.strokeStyle = band % 5 === 0 ? "#becaa649" : "#aec6a22c";
    paint.stroke();
  }
}

new ResizeObserver(paintLocalWallpaper).observe($("#local-desktop"));

function openLocal(id, file) {
  work.app = id;
  work.localVisible = true;
  if (id === "files") {
    work.localDocument = file || null;
    if (file) work.localFolder = "desktop";
  }
  showMode("desktop");
  renderLocalApp();
  animatePane($("#local-app"), "restore");
}

function renderLocalApp() {
  if (!work.app) return;
  const app = apps[work.app];
  $("#local-app-title").textContent = app.title;
  $("#local-app-icon").src = iconRoot + app.glyph + ".svg";
  $("#task-local-icon").src = iconRoot + app.glyph + ".svg";
  $("#task-local-title").textContent = app.title;
  filesBody.replaceChildren();
  app.render(filesBody);
}

function hideLocal(close) {
  work.localVisible = false;
  if (close) work.app = "";
  $("#local-app").classList.remove("expanded");
  updateLayout();
  if (close) $("#home-task").focus();
  else $('[data-task="local"]').focus();
}

$("#local-min").onclick = () => hideLocal(false);
$("#local-expand").onclick = () => {
  const expanded = $("#local-app").classList.toggle("expanded");
  $("#local-expand").textContent = expanded ? "❐" : "□";
  $("#local-expand").setAttribute("aria-pressed", String(expanded));
  animatePane($("#local-app"), "maximize");
};
$("#local-close").onclick = () => hideLocal(true);
$('[data-task="local"]').onclick = () => {
  if (!work.app) return;
  work.localVisible = true;
  showMode("desktop");
  animatePane($("#local-app"), "restore");
};

function addText(parent, tag, text, className = "") {
  const element = document.createElement(tag);
  element.className = className;
  element.textContent = text;
  parent.append(element);
  return element;
}

function renderLocalFiles(parent) {
  const toolbar = addText(parent, "div", "", "local-list");
  for (const [id, label] of [["desktop", "Рабочий стол"], ["downloads", "Загрузки"]]) {
    const button = action(toolbar, label, () => {
      work.localFolder = id;
      work.localDocument = null;
      renderLocalApp();
    }, "action");
    setPressed(button, work.localFolder === id);
  }
  addText(parent, "p", "/home/" + work.localFolder, "local-crumb");
  if (work.localFolder === "downloads") {
    addText(parent, "p", "Загрузок нет");
    return;
  }
  for (const file of localFiles.values()) {
    const row = action(parent, file.name, () => { work.localDocument = file; renderLocalApp(); }, "local-file");
    row.prepend(glyph("file"));
    addText(row, "small", file.size);
    bindDrag(row, file, "remote");
    row.oncontextmenu = event => {
      event.preventDefault();
      showMenu(event, [["Копировать", () => putInClipboard(file)]]);
    };
  }
  if (work.localDocument) {
    const file = work.localDocument;
    const preview = addText(parent, "section", "", "local-box");
    addText(preview, "h3", file.name);
    addText(preview, "pre", file.text);
    action(preview, "Копировать в буфер сеанса", () => putInClipboard(file), "action");
  }
}

function renderMail(parent) {
  addText(parent, "p", "Входящие · Мастерская");
  addText(parent, "h2", "Сверка архива");
  addText(parent, "p", "Забери итоговый отчёт и пришли его ответом. Черновики оставь в архиве.");
  const target = addText(parent, "div", "", "local-list");
  addText(target, "code", "mst-03");
  action(target, "В стикер", () => {
    const sticker = $("#sticker");
    const lead = "Мастерская · mst-03";
    if (!sticker.value.includes(lead)) sticker.value = (lead + "\n" + sticker.value).slice(0, sticker.maxLength);
    sticker.focus();
  }, "action");
  const box = addText(parent, "div", "", "local-box");
  addText(box, "h3", work.sent ? "Ответ отправлен" : "Ответить");
  addText(box, "p", work.attached ? "Вложение: " + report.name : "Вложений пока нет.");
  const controls = addText(box, "div", "", "local-actions");
  if (!work.sent) {
    const attach = action(controls, work.attached ? "Убрать вложение" : "Прикрепить отчёт", () => {
      work.attached = !work.attached;
      renderLocalApp();
    }, "action");
    attach.disabled = !localFiles.has(report.name);
    const send = action(controls, "Отправить ответ", () => {
      work.sent = true;
      renderTask();
      renderLocalApp();
      toast("Ответ отправлен · Сверка архива");
    }, "action primary");
    send.disabled = !work.attached;
  }
}

function taskSteps() {
  return [
    ["Открыть рабочую станцию", work.visited],
    ["Скопировать итоговый отчёт", localFiles.has(report.name)],
    ["Ответить письмом с отчётом", work.sent]
  ];
}

function renderTask() {
  const steps = taskSteps();
  $("#task-current").textContent = steps.find(([, done]) => !done)?.[0] || "Отчёт отправлен";
  const markers = $("#task-steps");
  markers.replaceChildren();
  steps.forEach(([label, done]) => {
    const mark = document.createElement("div");
    mark.classList.toggle("done", Boolean(done));
    mark.title = label;
    markers.append(mark);
  });
  markers.setAttribute("aria-label", "Выполнено " + steps.filter(([, done]) => done).length + " из 3");
}

function renderTasks(parent) {
  addText(parent, "h2", "Сверка архива");
  const list = addText(parent, "ul", "", "local-checklist");
  for (const [label, done] of taskSteps()) {
    const item = addText(list, "li", "");
    addText(item, "span", done ? "✓" : "○");
    addText(item, "div", label);
  }
  action(parent, "Открыть письмо", () => openLocal("mail"), "action");
}

function renderNotebook(parent) {
  addText(parent, "h2", "Заметки героя");
  const indexed = addText(parent, "div", "", "local-box");
  addText(indexed, "h3", "Два окна, один сеанс");
  addText(indexed, "p", "Проводник открывает папки сам по себе. Путь в терминале от этого не меняется.");
  const scratch = addText(parent, "div", "", "local-box");
  addText(scratch, "h3", "Стикер на столе");
  addText(scratch, "p", "Короткая временная запись для текущей работы.");
  action(scratch, "Перейти к стикеру", () => $("#sticker").focus(), "action");
}

function renderPrograms(parent) {
  addText(parent, "h2", "Программы");
  const grid = addText(parent, "div", "", "local-box");
  for (const [id, program] of Object.entries(programs)) {
    const row = action(grid, program.title, () => openWidgetPicker(id), "local-file");
    row.prepend(glyph(program.icon));
    addText(row, "small", work.widgets.includes(id) ? "На панели" : "Открыть карточку");
  }
  const games = addText(parent, "div", "", "local-box");
  addText(games, "h3", "Passhound · Gridrunner");
  addText(games, "p", "Игровые окна программ с собственной графикой.");
}

$("#open-tasks").onclick = () => openLocal("tasks");
$("#focus-sticker").onclick = () => $("#sticker").focus();
const programs = {
  defense: { title: "Защита узла", icon: "node_unknown", render(body) {
    addText(body, "p", "Рабочая станция · mst-03");
    addText(body, "div", work.connection === "write" ? "Доступ на запись" :
      isConnected() ? "Доступ ограничен" : "Сеанс закрыт", "card-state");
  }},
  watch: { title: "Наблюдение", icon: "time_day", render(body) {
    addText(body, "p", "mst-03 · данные за 3 дня");
    const table = addText(body, "table", "", "schedule-table");
    table.setAttribute("aria-label", "Образец расписания рабочей станции");
    const header = table.insertRow();
    addText(header, "th", "");
    for (const hour of ["06", "09", "12", "15", "18", "21", "00"]) addText(header, "th", hour);
    const observations = ["0111000", "0111100", "0011100"];
    ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"].forEach((day, index) => {
      const row = table.insertRow();
      addText(row, "th", day);
      for (let hour = 0; hour < 7; hour++) {
        const cell = row.insertCell();
        const value = observations[index]?.[hour];
        cell.className = value === "1" ? "online" : value === "0" ? "offline" : "";
        cell.title = day + " · " + (value === "1" ? "в сети" : value === "0" ? "не в сети" : "нет данных");
        cell.setAttribute("aria-label", cell.title);
      }
    });
  }},
  transfers: { title: "Передача файлов", icon: "files", render(body) {
    addText(body, "p", localFiles.has(report.name) ? "Последняя копия · " + report.name : "Нет активных передач");
  }},
  passhound: { title: "Passhound", icon: "terminal", render(body) {
    addText(body, "p", isConnected() ? "Рабочая станция · mst-03" : "Сеанс закрыт");
    const open = action(body, "Открыть окно", () => $("#program-preview").showModal(), "action");
    open.disabled = !isConnected();
  }}
};
let draggingWidget = null;

function moveWidget(id, targetId) {
  if (!targetId || id === targetId) return;
  const from = work.widgets.indexOf(id);
  const to = work.widgets.indexOf(targetId);
  [work.widgets[from], work.widgets[to]] = [work.widgets[to], work.widgets[from]];
  renderWidgets();
}

function renderWidgets() {
  const critical = work.connection === "critical";
  const tracing = isConnected();
  const card = $("#trace-card");
  card.hidden = !tracing;
  card.classList.toggle("critical", critical);
  $("#trace-caption").textContent = critical ? "Осталось мало времени" : "Мониторинг активен";
  const meter = $(".trace-meter");
  meter.setAttribute("aria-valuenow", critical ? "14" : "67");
  meter.firstElementChild.style.width = critical ? "14%" : "67%";
  $(".trace-alert").hidden = !critical;
  const list = $("#program-widgets");
  list.replaceChildren();
  for (const id of work.widgets) {
    const program = programs[id];
    const card = addText(list, "article", "", "card program-card");
    card.dataset.widget = id;
    const head = addText(card, "header", "");
    const grip = action(head, "⠿", () => moveWidget(id, work.widgets.find(item => item !== id)), "grip");
    grip.dataset.widgetAction = "move";
    grip.draggable = true;
    grip.title = "Перетащить карточку. Клик меняет порядок.";
    grip.setAttribute("aria-label", "Переместить · " + program.title);
    grip.ondragstart = event => {
      draggingWidget = id;
      event.dataTransfer.setData("application/x-vulpeos-widget", id);
      event.dataTransfer.effectAllowed = "move";
    };
    grip.ondragend = () => {
      draggingWidget = null;
      for (const target of $$(".drag-target")) target.classList.remove("drag-target");
    };
    card.ondragover = event => {
      if (!draggingWidget || draggingWidget === id) return;
      event.preventDefault();
      card.classList.add("drag-target");
    };
    card.ondragleave = event => {
      if (!card.contains(event.relatedTarget)) card.classList.remove("drag-target");
    };
    card.ondrop = event => {
      if (!draggingWidget) return;
      event.preventDefault();
      const moved = draggingWidget;
      draggingWidget = null;
      moveWidget(moved, id);
    };
    addText(head, "h3", program.title);
    const body = addText(card, "div", "", "card-content");
    program.render(body);
    body.hidden = work.collapsed.has(id);
    const collapse = action(head, body.hidden ? "+" : "−", () => {
      if (body.hidden) work.collapsed.delete(id);
      else work.collapsed.add(id);
      body.hidden = !body.hidden;
      collapse.textContent = body.hidden ? "+" : "−";
      collapse.setAttribute("aria-expanded", String(!body.hidden));
    });
    collapse.setAttribute("aria-label", "Свернуть или развернуть · " + program.title);
    collapse.setAttribute("aria-expanded", String(!body.hidden));
    const close = action(head, "×", () => {
      work.widgets = work.widgets.filter(item => item !== id);
      work.collapsed.delete(id);
      renderWidgets();
      $("#choose-widget").focus();
      if (work.app === "programs" && work.localVisible) renderLocalApp();
    });
    close.setAttribute("aria-label", "Закрыть · " + program.title);
  }
}

function openWidgetPicker(preferred) {
  const dialog = $("#widget-picker");
  const list = $("#widget-options");
  list.replaceChildren();
  const full = work.widgets.length >= 2;
  addText(list, "p", full ? "Оба места заняты. Закрой одну из карточек на панели." : "Свободное место для программы есть.");
  const ordered = preferred ? [preferred, ...Object.keys(programs).filter(id => id !== preferred)] : Object.keys(programs);
  for (const id of ordered) {
    const included = work.widgets.includes(id);
    const button = action(list, programs[id].title + (included ? " · на панели" : ""), () => {
      work.widgets.push(id);
      dialog.close();
      renderWidgets();
      if (work.app === "programs" && work.localVisible) renderLocalApp();
    }, "action");
    button.disabled = full || included;
  }
  dialog.showModal();
}

$("#choose-widget").onclick = () => openWidgetPicker();

const terminalActions = {
  help() {
    printLine("status   состояние сеанса");
    printLine("files    список в текущей папке");
    printLine("archive  открыть архив в консоли");
    printLine("copy     скопировать отчёт из архива");
    printLine("view     показать экран сеанса");
    printLine("map      показать карту");
    printLine("enter    подтвердить вход в демо");
    printLine("close    завершить сеанс");
    printLine("clear    очистить экран");
  },
  status() { printLine($("#session-status").textContent, "ok"); },
  files() {
    const names = isConnected() ? remoteFolders.get(work.terminalPath).map(file => file.name) : [...localFiles.keys()];
    printLine(names.join("\n") || "Папка пуста.");
  },
  archive() {
    if (!isConnected()) {
      printLine("Сеанс не открыт.", "warn");
      return;
    }
    work.terminalPath = "/home/archive";
    $("#terminal-prompt").textContent = "mst-03:/home/archive$";
    printLine("Текущий путь: /home/archive");
  },
  copy() {
    if (!isConnected() || work.terminalPath !== "/home/archive") {
      printLine("В текущей папке отчёта нет.", "warn");
      return;
    }
    copyFromRemote(report, "Терминал");
  },
  view() { showViewer("screen"); },
  map() { showViewer("map"); },
  enter() { enterTestSession("Терминал"); },
  close() { if (isConnected() || work.connection === "locked") endSession("Терминал", "Сеанс завершён", true); },
  clear() { output.replaceChildren(); }
};

$("#terminal-form").onsubmit = event => {
  event.preventDefault();
  const command = input.value.trim().toLowerCase();
  if (!command) return;
  const prompt = $("#terminal-prompt").textContent;
  commands.push(command);
  commandIndex = commands.length;
  terminalDraft = "";
  input.value = "";
  printLine(prompt + " " + command, "command");
  $("#console-origin").textContent = "Источник: терминал";
  if (Object.hasOwn(terminalActions, command)) terminalActions[command]();
  else printLine("Такого действия в макете нет. Справка: help.", "error");
};

input.onkeydown = event => {
  if (event.key === "ArrowUp" || event.key === "ArrowDown") {
    event.preventDefault();
    if (commandIndex === commands.length) terminalDraft = input.value;
    commandIndex = Math.max(0, Math.min(commands.length, commandIndex + (event.key === "ArrowUp" ? -1 : 1)));
    input.value = commandIndex === commands.length ? terminalDraft : commands[commandIndex];
    input.setSelectionRange(input.value.length, input.value.length);
  } else if (event.key === "Tab" && input.value.trim()) {
    const matches = Object.keys(terminalActions).filter(command => command.startsWith(input.value.trim().toLowerCase()));
    if (matches.length === 1 && matches[0] !== input.value) {
      event.preventDefault();
      input.value = matches[0];
    }
  }
};
$("#console").onclick = () => { if (!getSelection()?.toString()) input.focus(); };

printLine("VulpeOS 4.08 (tty1)", "command");
printLine("ядро 6.1.0-17-hardened", "muted");
printLine("");
printLine("[Сеанс] Мастерская · mst-03", "command");
printLine("Гостевой доступ открыт.", "ok");
printLine("Экран Cirrus подключён.");
printLine("");
printLine("Проводник: /home/archive", "muted");
printLine("Путь терминала: /home", "muted");
printLine("");
printLine("Справка по терминалу: help", "muted");
setConnection(work.connection);
updateLayout();
