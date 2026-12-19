"use strict";

const $ = (selector, parent = document) => parent.querySelector(selector);
const workspace = $("#workspace");
const windowLayer = $("#windows");
const menu = $("#start-menu");
const icons = "../../assets/ui/icons/standard/glyph/";
const apps = {
  mail: { title: "Почта", icon: "mail", size: [710, 470], min: [440, 280], render: renderMail },
  files: { title: "Файлы", icon: "files", size: [540, 355], min: [300, 240], render: renderFiles },
  tasks: { title: "Задачи", icon: "tasks", size: [430, 340], min: [310, 245], render: renderTasks },
  messenger: { title: "Сообщения", icon: "messenger", size: [520, 345], min: [360, 260], render: renderChat },
  bank: { title: "Банк", icon: "bank", size: [430, 370], min: [310, 250], render: renderBank },
  terminal: { title: "Терминал", icon: "terminal", size: [670, 370], min: [320, 240], render: renderTerminal },
  map: { title: "Карта сети", icon: "netmap", size: [440, 320], min: [280, 210], render: renderMap },
  work: { title: "Работа", icon: "work", unavailable: "Поиск работы пока недоступен" },
  group: { title: "Сайт группы", icon: "group", unavailable: "Доступ появится после вступления в группу" },
  editor: { title: "Блокнот", icon: "file", size: [460, 320], min: [300, 240], render: renderEditor }
};

const themes = [
  { name: "Standard", file: "standard", paper: "#fffdf8", panel: "#f5f1e9", title: "#ede7dc", line: "#e0d8cd", accent: "#a64725", wash: "#f7e6d9", sky: ["#6b9791", "#d1c8a5"], sun: "#fff0ba", hills: ["#b4b092", "#819d86", "#5e877a", "#396b62", "#254e4a", "#1d3b39"] },
  { name: "Glass", file: "glass", paper: "#f8fdff", panel: "#eaf5fc", title: "#dfeef7", line: "#cfdfeb", accent: "#235788", wash: "#dfedf9", sky: ["#3d669b", "#85c9d8"], sun: "#d6ffff", hills: ["#83b4cc", "#679dbb", "#4c88aa", "#3e759c", "#2a587e", "#204363"] },
  { name: "Pixel Cat", file: "pixel-cat", paper: "#fff9fa", panel: "#f6e9ef", title: "#eedde9", line: "#e7d7e1", accent: "#863756", wash: "#f7e1eb", sky: ["#84677e", "#f0b6ad"], sun: "#ffdfbd", hills: ["#d09a9f", "#ac7e95", "#926d87", "#755a79", "#604d6e", "#483b59"] },
  { name: "Carbon", file: "carbon", paper: "#302e2e", panel: "#393637", title: "#373333", line: "#575153", ink: "#f0e9e5", muted: "#c4b8b7", accent: "#fbb39b", wash: "#59433f", contrast: "#352420", sky: ["#2f3036", "#6d4e4d"], sun: "#b06250", hills: ["#5c4a4b", "#484146", "#3c373e", "#322e35", "#29262d", "#201e25"] },
  { name: "Aurora", file: "aurora", paper: "#202c3c", panel: "#24374a", title: "#2e3c50", line: "#42546b", ink: "#e9f4ff", muted: "#b5c9da", accent: "#91dfd8", wash: "#35505b", contrast: "#182e33", sky: ["#37395f", "#72bbaa"], sun: "#bbf4cd", hills: ["#569994", "#4d7d88", "#456785", "#3d5275", "#324266", "#293452"] },
  { name: "Retro", file: "retro", paper: "#fffdf9", panel: "#e2e0d8", title: "#d6d5cc", line: "#c2c0b8", accent: "#253580", wash: "#dae3f2", radius: "2px", sky: ["#2e7471", "#2e7471"], sun: "#a0c7a4", hills: ["#4e9691", "#438985", "#367c78", "#2d6d6a", "#265f5d", "#215554"] }
];

// Small raster sprites stay sharp at integer scales and require no extra assets.
const spriteCache = new Map();
function sprite(id, rows, palette) {
  if (!spriteCache.has(id)) {
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(...rows.map(row => row.length));
    canvas.height = rows.length;
    const painter = canvas.getContext("2d");
    rows.forEach((row, y) => [...row].forEach((pixel, x) => {
      if (!palette[pixel]) return;
      painter.fillStyle = palette[pixel];
      painter.fillRect(x, y, 1, 1);
    }));
    spriteCache.set(id, canvas.toDataURL());
  }
  return spriteCache.get(id);
}

const retroPalette = {
  o: "#343647", w: "#fff9e2", g: "#a4a9b3", b: "#466bac", c: "#91cde0",
  y: "#f1c052", d: "#bc7e36", r: "#ac4d61", t: "#418978"
};
const retroIcons = {
  files: ["............", ".oooo.......", ".oyyo.......", ".oyyooooooo.", ".owwwwwwwyo.", ".oyyyyyyydo.", ".oyyyyyyydo.", ".oyyyyyyydo.", ".oddddddddo.", ".oooooooooo.", "............", "............"],
  mail: ["............", "............", ".oooooooooo.", ".owccccccwo.", ".oowccccwoo.", ".ocowccwoco.", ".ocbowwobco.", ".occbboocco.", ".occbbbbcco.", ".oooooooooo.", "............", "............"],
  tasks: ["............", "...oooo.....", "..ooyyooo...", "..oggggwo...", "..owwwwwo...", "..owtwwwo...", "..owttbwo...", "..owwwwwo...", "..owbgbwo...", "..ogggggo...", "..ooooooo...", "............"],
  messenger: ["............", ".oooooooooo.", ".owccccccbo.", ".occcccccbo.", ".ococococbo.", ".occcccccbo.", ".ocbbbbbboo.", ".obo.ooooo..", ".oo.........", "............", "............", "............"],
  bank: ["............", ".....oo.....", "....oyyo....", "..ooyyydoo..", ".oooooooooo.", "...owowoo...", "...owowoo...", "...owowoo...", "..oooooooo..", ".oddddddddo.", ".oooooooooo.", "............"],
  terminal: ["............", ".oooooooooo.", ".owwwwwwwgo.", ".owbbbbbbgo.", ".owbwbbbbgo.", ".owbbwbwbgo.", ".owbwbbbbgo.", ".owgggggggo.", ".oooooooooo.", "....oggo....", "...oooooo...", "............"],
  netmap: ["............", "...ooo......", "...oco......", "...ooo.ooo..", "....tttoco..", ".....t.ooo..", "....tttt....", "...ooo......", "...oco......", "...ooo......", "............", "............"],
  work: ["............", "....oooo....", "....oyyo....", ".oooooooooo.", ".owyyyyyydo.", ".oyyyyyyydo.", ".odddowdddo.", ".oyyyowyydo.", ".oddddddddo.", ".oooooooooo.", "............", "............"],
  group: ["............", "...oooooo...", "..otccccbo..", ".otccooccbo.", ".otcoccboco.", ".otccooocbo.", ".otbbbbbbbo.", "..otbbbbbo..", "...oooooo...", "............", "............", "............"],
  file: ["............", "..ooooo.....", "..owwgoo....", "..owwgwoo...", "..owwgggo...", "..owwwwgo...", "..owbbogo...", "..owwwwgo...", "..owbbogo...", "..ogggggo...", "..ooooooo...", "............"],
  start: ["............", ".....oo.....", "....oyyo....", "...oyyydo...", "..oyoddydo..", ".oydooyyddo.", ".oyddooyddo.", "..oddyydoo..", "...oddyo....", "....ooo.....", "............", "............"]
};

const catPalette = { o: "#654753", p: "#dc8d79", f: "#efad76", h: "#ffd199", w: "#fff0d9", e: "#513843" };
const catRows = [
  "........................",
  "..oo....oo..............",
  "..opo..opo..............",
  "..opoooofo..............",
  "..offhhffo..............",
  "..ohhhhhho..............",
  "..ohehheho..............",
  "..ohhwhhhooo............",
  "...owwwhffhfo...........",
  "....owffhffhfo..........",
  "....owffffhhffo.........",
  "....owffffffffoo........",
  "...owwowwofffooo........",
  "...ooooooooooooo........"
];
const tailFrames = [
  ["....ooo", "...ofo.", "...ofo.", "..ofo..", "oofo...", "ooo...."],
  [".......", ".......", ".....oo", "....ofo", "ooofoo.", "oooo..."]
];

function placeCat(window) {
  const cat = document.createElement("span");
  cat.className = "pixel-cat";
  cat.setAttribute("aria-hidden", "true");
  const blink = catRows.map(row => row.replaceAll("e", "h"));
  blink[7] = blink[7].slice(0, 4) + "ehhe" + blink[7].slice(8);
  for (const [part, rows] of [
    ["body", catRows], ["blink", blink], ["tail-up", tailFrames[0]], ["tail-down", tailFrames[1]]
  ]) {
    const layer = document.createElement("img");
    layer.className = "cat-" + part;
    layer.src = sprite("cat-" + part, rows, catPalette);
    layer.alt = "";
    layer.draggable = false;
    cat.append(layer);
  }
  window.append(cat);
}

const attachments = [
  { name: "programma.bin", size: "40 КБ", icon: "terminal" },
  { name: "instrukciya.txt", size: "1 КБ", icon: "file", text: "Установочный комплект.\n\nПолучатель: рабочие места клиента.\nПапка назначения: /home/work." }
];

const letters = [
  { id: "job", from: "Диспетчер", address: "dispatch@autsors.local", time: "09:42", subject: "Установка ПО", summary: "Тикет №1 · Установка ПО", body: "Добрый день! Нужно разложить установочный комплект по рабочим местам клиента. Сохрани оба файла из письма. Подробности — в инструкции." },
  { id: "welcome", from: "Служба почты", address: "mail@cirrus.local", time: "08:10", subject: "Почтовый ящик готов", summary: "Почтовый ящик готов", body: "Адрес подтверждён. Теперь ты можешь получать и отправлять письма." },
  { id: "bill", from: "Расчётный центр", address: "billing@cirrus.local", time: "Вчера", subject: "Выставлен счёт", summary: "Счёт за интернет", body: "Выставлен новый счёт за интернет. Посмотреть сумму и срок можно в приложении «Банк»." }
];

const messages = [
  { from: "Джейн", incoming: "Ключ на кухне, под кружкой.", reply: "Нашёл, спасибо." },
  { from: "Мама", incoming: "Ты уже дома?", reply: "Да, разбираю вещи." }
];

const state = {
  read: new Set(["job", "bill"]),
  saved: new Set(),
  paid: false,
  replies: new Set(),
  theme: themes[0],
  pendingTheme: null,
  mode: "on",
  notes: "Посмотреть письмо с подработкой."
};
const windows = new Map();
const positions = new Map();
let active = null;
let zIndex = 1;
let roomFocus;
let noticeTimer;

function iconSource(name) {
  if (state.theme.file === "retro" && retroIcons[name]) {
    return sprite("retro-" + name, retroIcons[name], retroPalette);
  }
  if (state.theme.file === "pixel-cat" && name === "files") {
    return sprite("cat-folder", [
      "............", "..o....o....", ".opo..opo...", ".opoooofo...",
      ".offhhhfoo..", ".ohhhhhhhho.", ".ohehhhehho.", ".ohhhhhhhho.",
      ".offwwwhhho.", ".offfffffoo.", ".oooooooooo.", "............"
    ], catPalette);
  }
  return icons + name + ".svg";
}

function icon(name) {
  return '<img src="' + iconSource(name) + '" data-glyph="' + name + '" alt="" draggable="false">';
}

function button(parent, content, handler, className = "") {
  const element = document.createElement("button");
  element.type = "button";
  element.className = className;
  element.innerHTML = content;
  element.addEventListener("click", handler);
  parent.append(element);
  return element;
}

function menuOpen(open) {
  menu.hidden = !open;
  $("#start").setAttribute("aria-expanded", String(open));
}

function showNotice(message) {
  const notice = $("#notice");
  notice.textContent = message;
  notice.hidden = false;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { notice.hidden = true; }, 2800);
}

function renderDesktopStatus() {
  const unread = letters.length - state.read.size;
  const badge = $("#mail-badge");
  badge.hidden = unread === 0;
  badge.textContent = unread;
  const count = state.saved.size;
  const goal = count === attachments.length ? "Комплект сохранён" : "Сохранить вложения";
  $("#tracker").innerHTML = '<span class="tile">' + icon("tasks") + '</span><span><small>Тикет №1 · Установка ПО</small><strong>' + goal + '</strong></span><span>' + count + '/' + attachments.length + '</span>';
  $("#money").textContent = state.paid ? "120 ₽" : "150 ₽";
}

function limitWindow(record, rect) {
  const width = Math.min(workspace.clientWidth, Math.max(record.app.min[0], rect.width));
  const height = Math.min(workspace.clientHeight, Math.max(record.app.min[1], rect.height));
  const left = Math.min(Math.max(rect.left, 0), workspace.clientWidth - width);
  const top = Math.min(Math.max(rect.top, 0), workspace.clientHeight - height);
  return { left, top, width, height };
}

function layoutWindow(record, rect = record.rect) {
  record.rect = limitWindow(record, rect);
  for (const [name, value] of Object.entries(record.rect)) record.element.style[name] = value + "px";
}

function focusWindow(record, focusTask = false) {
  if (record) {
    record.element.hidden = false;
    record.element.inert = false;
    record.element.style.zIndex = ++zIndex;
    if (focusTask) record.task.focus();
  }
  active = record;
  for (const window of windows.values()) {
    window.element.classList.toggle("active", window === active);
    window.task.dataset.state = window === active ? "active" : window.element.hidden ? "minimized" : "open";
    window.task.setAttribute("aria-pressed", String(window === active));
  }
}

function hideWindow(record, close) {
  const returnFocus = record.element.contains(document.activeElement);
  record.element.hidden = true;
  record.element.inert = true;
  if (close) {
    positions.set(record.id, record.rect);
    record.element.remove();
    record.task.remove();
    windows.delete(record.id);
  }
  if (active === record) {
    const top = [...windows.values()]
      .filter(window => !window.element.hidden)
      .sort((a, b) => Number(b.element.style.zIndex) - Number(a.element.style.zIndex))[0];
    focusWindow(top);
  } else {
    focusWindow(active);
  }
  if (returnFocus) (close ? active?.task || $("#start") : record.task).focus();
}

function bindWindowPointer(element, update) {
  element.addEventListener("pointerdown", event => {
    const window = element.closest(".window");
    if (event.button !== 0 || event.target.closest("button") || window.classList.contains("maximized")) return;
    event.preventDefault();
    element.setPointerCapture(event.pointerId);
    const move = update(event);
    const drag = new AbortController();
    const options = { signal: drag.signal };
    document.addEventListener("pointermove", next => {
      if (next.pointerId === event.pointerId) move(next);
    }, options);
    for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) {
      document.addEventListener(type, next => {
        if (next.pointerId === event.pointerId) drag.abort();
      }, options);
    }
  });
}

function launch(id, initialRect) {
  menuOpen(false);
  if (windows.has(id)) {
    const record = windows.get(id);
    focusWindow(record);
    return record;
  }

  const app = apps[id];
  const element = $("#window-template").content.firstElementChild.cloneNode(true);
  element.id = "window-" + id;
  element.setAttribute("aria-label", app.title);
  $(".window-name", element).innerHTML = icon(app.icon) + "<span>" + app.title + "</span>";
  if (state.theme.file === "pixel-cat") placeCat(element);
  windowLayer.append(element);
  const body = $(".app", element);
  const record = { id, app, element, body };
  const offset = (windows.size % 5) * 27;
  layoutWindow(record, positions.get(id) || initialRect || {
    left: workspace.clientWidth * .2 + offset,
    top: 100 + offset,
    width: app.size[0],
    height: app.size[1]
  });

  const titlebar = $(".titlebar", element);
  function maximize() {
    const expanded = element.classList.toggle("maximized");
    $('[data-window-action="maximize"]', element).textContent = expanded ? "❐" : "□";
    layoutWindow(record);
  }

  $('[data-window-action="minimize"]', element).onclick = () => hideWindow(record, false);
  $('[data-window-action="maximize"]', element).onclick = maximize;
  $('[data-window-action="close"]', element).onclick = () => hideWindow(record, true);
  titlebar.ondblclick = event => { if (!event.target.closest("button")) maximize(); };
  element.addEventListener("pointerdown", () => { if (active !== record) focusWindow(record); });
  element.addEventListener("focusin", () => { if (active !== record) focusWindow(record); });

  bindWindowPointer(titlebar, event => {
    const before = { ...record.rect };
    return move => layoutWindow(record, {
      ...before, left: before.left + move.clientX - event.clientX, top: before.top + move.clientY - event.clientY
    });
  });
  bindWindowPointer($(".resize-handle", element), event => {
    const before = { ...record.rect };
    return move => layoutWindow(record, {
      ...before,
      width: Math.min(workspace.clientWidth - before.left, before.width + move.clientX - event.clientX),
      height: Math.min(workspace.clientHeight - before.top, before.height + move.clientY - event.clientY)
    });
  });

  record.task = button($("#tasks"), icon(app.icon) + "<span>" + app.title + "</span>", () => {
    if (active === record) hideWindow(record, false);
    else focusWindow(record);
  }, "task");
  record.task.setAttribute("aria-controls", element.id);
  windows.set(id, record);
  app.render(body);
  focusWindow(record);
  return record;
}

function renderMail(body) {
  let selected = letters[0].id;
  let tab = "inbox";

  function draw(restore) {
    body.innerHTML = '<div class="toolbar"></div><div class="mail-split"><div class="letter-list scroll"></div><div class="reader scroll"></div></div>';
    const toolbar = $(".toolbar", body);
    const list = $(".letter-list", body);
    const reader = $(".reader", body);
    for (const [id, label] of [["inbox", "Входящие"], ["sent", "Отправленные"], ["trash", "Корзина"]]) {
      const count = letters.length - state.read.size;
      const text = id === "inbox" && count ? label + ' <span class="pill">' + count + '</span>' : label;
      const tabButton = button(toolbar, text, () => { tab = id; draw(id); });
      tabButton.dataset.focus = id;
      tabButton.setAttribute("aria-pressed", String(id === tab));
    }

    if (tab !== "inbox") {
      reader.innerHTML = '<p class="muted">Писем нет</p>';
    } else {
      for (const letter of letters) {
        const dot = state.read.has(letter.id) ? "" : '<em aria-label="Непрочитанное"></em>';
        const row = button(list, "<strong>" + dot + letter.from + "</strong><small>" + letter.time + "</small><span>" + letter.summary + "</span>", () => {
          selected = letter.id;
          state.read.add(letter.id);
          renderDesktopStatus();
          draw(letter.id);
        }, "letter");
        row.dataset.focus = letter.id;
        row.setAttribute("aria-pressed", String(letter.id === selected));
      }

      const letter = letters.find(item => item.id === selected);
      reader.innerHTML = "<h1>" + letter.subject + "</h1>" +
        '<div class="sender"><span>' + letter.from[0] + "</span><span><strong>" + letter.from +
        "</strong><small>" + letter.address + "</small></span></div>" +
        '<p class="letter-body">' + letter.body + "</p>";
      if (letter.id === "job") addAttachments(reader, draw);
    }
    if (restore) $('[data-focus="' + restore + '"]', body)?.focus({ preventScroll: true });
  }
  draw();
}

function addAttachments(reader, redrawMail) {
  reader.insertAdjacentHTML("beforeend", '<div class="attachments" aria-label="Вложения"></div>');
  const list = $(".attachments", reader);
  for (const file of attachments) {
    const saved = state.saved.has(file.name);
    const row = document.createElement("div");
    row.className = "attachment";
    row.innerHTML = icon(file.icon) + "<span><strong>" + file.name + "</strong><small>" +
      (saved ? "Сохранено · " : "") + file.size + "</small></span>";
    list.append(row);
    const control = button(row, saved ? "Показать" : "Сохранить", () => {
      if (state.saved.has(file.name)) {
        const files = launch("files");
        files.body.openPath("/home/mail", file.name, true);
        return;
      }
      const scrollTop = reader.scrollTop;
      state.saved.add(file.name);
      renderDesktopStatus();
      windows.get("files")?.body.refresh();
      windows.get("tasks")?.body.refresh();
      redrawMail(file.name);
      $("#window-mail .reader").scrollTop = scrollTop;
      showNotice("Сохранено в /home/mail/" + file.name);
    }, "secondary");
    control.dataset.focus = file.name;
    control.setAttribute("aria-label", (saved ? "Показать " : "Сохранить ") + file.name);
  }
}
const folders = {
  "/": ["home", "sys", "prog", "log"],
  "/home": ["desktop", "downloads", "mail", "themes", "notes.txt"],
  "/home/desktop": Object.entries(apps).filter(([id]) => id !== "editor").map(([, app]) => app.title + ".lnk"),
  "/home/downloads": [],
  "/home/mail": [],
  "/home/themes": themes.map(theme => theme.file + ".sys"),
  "/sys": ["theme.sys", "net.sys"],
  "/prog": ["mail.bin"],
  "/log": ["boot.log"]
};
const places = [
  ["/home/desktop", "Рабочий стол"], ["/home", "Домой"], ["/home/downloads", "Загрузки"],
  ["/home/mail", "Вложения"], ["/home/themes", "Темы"]
];

function renderFiles(body) {
  body.innerHTML = '<div class="toolbar folder-tools"><div class="path" aria-label="Путь к папке"></div></div>' +
    '<div class="toolbar search-tools" hidden><input type="search" placeholder="Имя файла" aria-label="Поиск в папке"></div>' +
    '<div class="folder-split"><div class="folders scroll" aria-label="Быстрые папки"></div>' +
    '<div class="file-main"><div class="file-list scroll"></div><div class="file-status"></div></div></div>';
  const pathBar = $(".path", body);
  const tools = $(".folder-tools", body);
  const sidebar = $(".folders", body);
  const list = $(".file-list", body);
  const status = $(".file-status", body);
  const search = $("input", body);
  let history = ["/home/desktop"];
  let index = 0;
  let selected = "";
  let tiles = false;
  let count = 0;

  const back = button(tools, "←", () => travel(-1));
  const next = button(tools, "→", () => travel(1));
  const up = button(tools, "↑", () => openPath(current().slice(0, current().lastIndexOf("/")) || "/"));
  tools.prepend(back, next, up);
  for (const [control, label] of [[back, "Назад"], [next, "Вперёд"], [up, "На уровень выше"]]) {
    control.title = label;
    control.setAttribute("aria-label", label);
  }
  const view = button(tools, "▦", () => {
    tiles = !tiles;
    view.setAttribute("aria-pressed", String(tiles));
    draw();
  });
  view.title = "Вид плитками";
  view.setAttribute("aria-label", view.title);
  view.setAttribute("aria-pressed", "false");
  const filter = button(tools, "⌕", () => {
    const searchBar = $(".search-tools", body);
    searchBar.hidden = !searchBar.hidden;
    filter.setAttribute("aria-expanded", String(!searchBar.hidden));
    if (!searchBar.hidden) search.focus();
    else { search.value = ""; draw(); }
  });
  filter.title = "Поиск в папке";
  filter.setAttribute("aria-label", filter.title);
  filter.setAttribute("aria-expanded", "false");
  search.oninput = draw;

  const placeButtons = places.map(([path, label]) => button(sidebar, icon("files") + label, () => openPath(path)));
  const current = () => history[index];
  function travel(delta) {
    index += delta;
    selected = "";
    search.value = "";
    list.scrollTop = 0;
    draw();
  }

  function openPath(path, file = "", focus = false) {
    if (path !== current()) history.splice(++index, history.length, path);
    selected = file;
    search.value = "";
    list.scrollTop = 0;
    draw();
    if (focus) {
      const row = [...list.querySelectorAll("button")].find(item => item.dataset.file === file);
      row?.focus();
      row?.scrollIntoView({ block: "nearest" });
    }
  }

  function selectFile(file) {
    selected = file;
    for (const row of list.querySelectorAll("button")) {
      row.setAttribute("aria-pressed", String(row.dataset.file === file));
    }
    updateStatus();
  }

  function updateStatus() {
    status.textContent = selected || "Объектов: " + count;
    if (current() === "/home/themes" && !selected) status.textContent = "Двойной клик по теме · затем перезагрузка";
  }

  function openFile(file) {
    const path = current();
    const target = (path === "/" ? "" : path) + "/" + file;
    if (Object.hasOwn(folders, target)) {
      openPath(target);
    } else if (file.endsWith(".lnk")) {
      const app = Object.entries(apps).find(([, entry]) => entry.title + ".lnk" === file);
      if (app?.[1].unavailable) showNotice(app[1].unavailable);
      else if (app) launch(app[0]);
    } else if (path === "/home/themes") {
      state.pendingTheme = themes.find(theme => theme.file + ".sys" === file);
      showNotice("Тема «" + state.pendingTheme.name + "» применится после перезагрузки.");
    } else if (file === "notes.txt" || file === "instrukciya.txt") {
      const editor = launch("editor");
      editor.body.openFile(file);
    } else {
      showNotice("Файл " + file + " выбран.");
    }
  }

  function draw() {
    const path = current();
    back.disabled = index === 0;
    next.disabled = index >= history.length - 1;
    up.disabled = path === "/";
    pathBar.replaceChildren();
    let dest = "";
    for (const part of ["/", ...path.split("/").filter(Boolean)]) {
      dest = part === "/" ? "/" : dest.replace(/\/$/, "") + "/" + part;
      const link = dest;
      if (path !== dest) button(pathBar, part === "/" ? "/" : part + " ›", () => openPath(link)).title = link;
      else {
        const label = document.createElement("strong");
        label.textContent = part;
        label.title = path;
        label.setAttribute("aria-current", "location");
        pathBar.append(label);
      }
    }
    pathBar.scrollLeft = pathBar.scrollWidth;
    places.forEach(([folder], i) => {
      if (folder === path) placeButtons[i].setAttribute("aria-current", "location");
      else placeButtons[i].removeAttribute("aria-current");
    });

    list.classList.toggle("tiles", tiles);
    list.replaceChildren();
    const names = path === "/home/mail" ? [...state.saved] : folders[path];
    const matching = names.filter(name => name.toLowerCase().includes(search.value.trim().toLowerCase()));
    count = matching.length;
    for (const name of matching) {
      const address = (path === "/" ? "" : path) + "/" + name;
      const isFolder = Object.hasOwn(folders, address);
      const attachment = attachments.find(file => file.name === name);
      const shortcut = Object.values(apps).find(app => app.title + ".lnk" === name);
      const row = button(list, icon(isFolder ? "files" : attachment?.icon || shortcut?.icon || "file") +
        "<span>" + name + "</span><small>" + (attachment?.size || "") + "</small>", () => selectFile(name), "file-row");
      row.dataset.file = name;
      row.setAttribute("aria-pressed", String(name === selected));
      row.ondblclick = () => openFile(name);
      row.onkeydown = event => {
        if (event.key !== "Enter") return;
        event.preventDefault();
        openFile(name);
      };
    }
    if (!count) {
      const message = search.value ? "Ничего не найдено" : "Папка пуста";
      list.innerHTML = '<div class="blank">' + icon("files") + '<strong>' + message + '</strong>' +
        (path === "/home/mail" && !search.value ? "<small>Здесь будут файлы из писем</small>" : "") + "</div>";
    }
    updateStatus();
  }

  body.openPath = openPath;
  body.refresh = draw;
  draw();
}

function renderTasks(body) {
  body.refresh = () => {
    body.innerHTML = '<div class="scroll padded stack"><h2>Установка ПО</h2><small>Подработка · Тикет №1</small>' +
      '<div class="list-row"><span>Открыть письмо с заданием</span><strong>✓</strong></div>' +
      '<div class="list-row"><span>Сохранить вложения</span><strong>' + state.saved.size + '/2</strong></div></div>';
    const done = state.saved.size === attachments.length;
    button($(".stack", body), done ? "Открыть вложения" : "Открыть почту", () => {
      if (done) launch("files").body.openPath("/home/mail");
      else launch("mail");
    }, "primary");
  };
  body.refresh();
}

function renderChat(body) {
  function draw(index, restore = false) {
    const chat = messages[index];
    body.innerHTML = '<div class="chat-split"><div class="contacts"></div><div class="thread"><div class="toolbar"><strong>' +
      chat.from + '</strong></div><div class="scroll padded"><small>Сегодня</small><div class="bubble">' +
      chat.incoming + '</div></div><div class="toolbar reply"></div></div></div>';
    messages.forEach((message, i) => {
      const control = button($(".contacts", body), '<span class="avatar">' + message.from[0] + "</span>" + message.from, () => draw(i, true));
      control.setAttribute("aria-pressed", String(index === i));
      if (restore && index === i) control.focus();
    });
    if (state.replies.has(index)) {
      $(".padded", body).insertAdjacentHTML("beforeend", '<div class="bubble mine">' + chat.reply + "</div>");
      $(".reply", body).textContent = "Доставлено";
    } else {
      button($(".reply", body), chat.reply, () => { state.replies.add(index); draw(index, true); }, "secondary");
    }
  }
  draw(0);
}

function renderBank(body) {
  body.innerHTML = '<div class="scroll padded stack"><div><small>Баланс</small><h1>' + (state.paid ? "120 ₽" : "150 ₽") +
    '</h1></div><h3>Счета</h3><div class="list-row bill"><span>Интернет · 30 ₽<br><small>До 10 апреля</small></span></div>' +
    '<h3>История операций</h3>' + (state.paid ? '<div class="list-row"><span>Интернет</span><strong>−30 ₽</strong></div>' : "") +
    '<div class="list-row"><span>Пополнение</span><strong>+150 ₽</strong></div></div>';
  if (state.paid) {
    $(".bill", body).insertAdjacentHTML("beforeend", "<strong>Оплачено</strong>");
  } else {
    button($(".bill", body), "Оплатить", () => {
      state.paid = true;
      renderDesktopStatus();
      renderBank(body);
      showNotice("Счёт оплачен.");
    }, "primary");
  }
}

function renderTerminal(body) {
  body.innerHTML = '<pre class="console">Cirrus 11.4 (tty1)\n\nhome:/home$ ▌</pre>';
}

function renderMap(body) {
  body.innerHTML = '<div class="map-background"><div class="node-label" hidden>Мой ПК · Вы здесь</div></div>';
  const map = $(".map-background", body);
  const label = $(".node-label", body);
  const node = button(map, "", () => { label.hidden = !label.hidden; }, "node");
  node.style.cssText = "top:calc(50% - 13px);left:calc(50% - 13px)";
  node.title = "Мой ПК · Вы здесь";
  node.setAttribute("aria-label", node.title);
}

function renderEditor(body) {
  body.innerHTML = '<div class="toolbar"></div><textarea class="text-editor" aria-label="Текст файла"></textarea>';
  const editor = $("textarea", body);
  body.openFile = file => {
    const notes = file === "notes.txt";
    $(".toolbar", body).textContent = file;
    editor.value = notes ? state.notes : attachments[1].text;
    editor.readOnly = !notes;
    editor.oninput = notes ? () => { state.notes = editor.value; } : null;
  };
}
function paintWallpaper() {
  const canvas = $("#wallpaper");
  const width = workspace.clientWidth;
  const height = workspace.clientHeight;
  if (!width || !height) return;
  const ratio = Math.min(devicePixelRatio, 2);
  canvas.width = Math.round(width * ratio);
  canvas.height = Math.round(height * ratio);
  const ctx = canvas.getContext("2d");
  ctx.scale(canvas.width / 1440, canvas.height / 800);
  const theme = state.theme;
  const sky = ctx.createLinearGradient(0, 0, 1150, 560);
  sky.addColorStop(0, theme.sky[0]);
  sky.addColorStop(1, theme.sky[1]);
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, 1440, 800);

  const light = ctx.createRadialGradient(1130, 228, 0, 1130, 228, 310);
  light.addColorStop(0, theme.sun + "70");
  light.addColorStop(1, theme.sun + "00");
  ctx.fillStyle = light;
  ctx.fillRect(0, 0, 1440, 800);
  ctx.fillStyle = theme.sun;
  ctx.save();
  ctx.translate(1130, 228);
  ctx.scale(1, width / height * 800 / 1440);
  ctx.beginPath();
  ctx.arc(0, 0, 112, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();

  const contours = [
    [275, [315, 160, 510, 504, 782, 441], [1080, 375, 1202, 285, 1440, 361]],
    [365, [256, 293, 430, 550, 740, 487], [1050, 445, 1235, 365, 1440, 426]],
    [458, [309, 371, 493, 675, 799, 540], [1073, 417, 1320, 440, 1440, 483]],
    [533, [310, 490, 541, 751, 828, 615], [1050, 522, 1306, 500, 1440, 565]],
    [640, [300, 570, 530, 795, 860, 690], [1080, 610, 1290, 573, 1440, 659]],
    [737, [277, 672, 553, 827, 865, 758], [1160, 672, 1310, 689, 1440, 747]]
  ];
  contours.forEach(([start, first, second], i) => {
    ctx.beginPath();
    ctx.moveTo(0, start);
    ctx.bezierCurveTo(...first);
    ctx.bezierCurveTo(...second);
    ctx.lineTo(1440, 800);
    ctx.lineTo(0, 800);
    ctx.closePath();
    const slope = ctx.createLinearGradient(0, 0, 1400, 720);
    slope.addColorStop(0, theme.hills[Math.min(i + 1, theme.hills.length - 1)]);
    slope.addColorStop(1, theme.hills[i]);
    ctx.fillStyle = slope;
    ctx.fill();
  });

  const horizontalShade = ctx.createLinearGradient(0, 0, 370, 0);
  horizontalShade.addColorStop(0, "#152e2a95");
  horizontalShade.addColorStop(1, "#152e2a00");
  ctx.fillStyle = horizontalShade;
  ctx.fillRect(0, 0, 370, 800);

  let seed = 5741;
  for (let i = 0; i < 29000; i++) {
    seed = (seed * 16807) % 2147483647;
    const x = seed % 1440;
    seed = (seed * 16807) % 2147483647;
    const y = seed % 800;
    ctx.fillStyle = i % 2 ? "#fff4db17" : "#18342d18";
    ctx.fillRect(x, y, 1, 1);
  }
}

function applyTheme() {
  const theme = state.theme;
  const root = document.documentElement;
  root.dataset.theme = theme.file;
  for (const [key, color] of Object.entries({
    paper: theme.paper, panel: theme.panel, title: theme.title, line: theme.line,
    accent: theme.accent, "accent-fill": theme.wash, ink: theme.ink, muted: theme.muted,
    contrast: theme.contrast, radius: theme.radius
  })) {
    if (color) root.style.setProperty("--" + key, color);
    else root.style.removeProperty("--" + key);
  }
  for (const image of document.querySelectorAll("[data-glyph]")) image.src = iconSource(image.dataset.glyph);
  if (theme.file === "pixel-cat") {
    const paw = sprite("cat-paw", [
      ".........", "..p.p....", ".pp.pp.p.", "......pp.", "...pp....",
      "..pppp...", "..pppp...", "...pp....", ".........", ".........", ".........", "........."
    ], catPalette);
    root.style.setProperty("--paw-track", 'url("' + paw + '")');
  } else {
    root.style.removeProperty("--paw-track");
  }
  paintWallpaper();
}

function closeDesktopWindows() {
  for (const record of windows.values()) {
    record.element.remove();
    record.task.remove();
  }
  windows.clear();
  positions.clear();
  active = null;
}

function enterRoom(mode) {
  menuOpen(false);
  roomFocus = document.activeElement;
  state.mode = mode;
  if (mode === "off") closeDesktopWindows();
  $("#room").dataset.mode = mode;
  $("#desktop").hidden = true;
  $("#room").hidden = false;
  $("#return").textContent = mode === "off" ? "Включить ПК" : "Вернуться к ПК";
  $("#return").focus();
}

function returnToDesktop() {
  const wasOff = state.mode === "off";
  state.mode = "on";
  $("#room").hidden = true;
  $("#desktop").hidden = false;
  if (wasOff && state.pendingTheme) {
    state.theme = state.pendingTheme;
    state.pendingTheme = null;
  }
  applyTheme();
  for (const record of windows.values()) layoutWindow(record);
  if (!wasOff && roomFocus?.isConnected && !roomFocus.closest("[hidden]")) roomFocus.focus();
  else $("#start").focus();
}

function reboot() {
  menuOpen(false);
  closeDesktopWindows();
  state.theme = state.pendingTheme || state.theme;
  state.pendingTheme = null;
  applyTheme();
  $("#start").focus();
  showNotice("Cirrus 11.4 · " + state.theme.name);
}

for (const [id, app] of Object.entries(apps)) {
  if (id === "editor") continue;
  const badge = id === "mail" ? '<small id="mail-badge" aria-label="Непрочитанные письма"></small>' : "";
  const shortcut = button($("#shortcuts"), '<span class="tile">' + icon(app.icon) + badge +
    '</span><span>' + app.title + '</span>', () => launch(id), "shortcut");
  if (app.unavailable) {
    shortcut.disabled = true;
    shortcut.title = app.unavailable;
  }
}
$("#start").innerHTML = icon("start") + "Пуск";
$("#start").onclick = () => {
  menuOpen(menu.hidden);
  if (!menu.hidden) $("button", menu).focus();
};
menu.innerHTML = "<header><strong>Cirrus 11.4</strong></header>";
button(menu, icon("terminal") + "Терминал", () => launch("terminal").task.focus());
button(menu, icon("files") + "Файлы", () => launch("files").task.focus());
menu.insertAdjacentHTML("beforeend", "<hr>");
button(menu, icon("reboot") + "Перезагрузить", reboot);
button(menu, icon("power") + "Выключить", () => enterRoom("off"));
$("#heat").innerHTML = icon("heat") + '<i aria-hidden="true"></i>'.repeat(10);
for (const [glyph, name, value] of [["energy", "Энергия", 72], ["food", "Сытость", 64]]) {
  $("#needs").insertAdjacentHTML("beforeend", '<div class="need" title="' + name + '" aria-label="' + name + ": " +
    value + '%">' + icon(glyph) + '<span><i style="width:' + value + '%"></i></span></div>');
}
$("#leave").innerHTML = icon("leave");
$("#leave").onclick = () => enterRoom("away");
$("#return").onclick = returnToDesktop;
$("#tracker").onclick = () => launch("tasks").task.focus();

document.addEventListener("pointerdown", event => {
  if (!event.target.closest("#start-menu, #start")) menuOpen(false);
});
document.addEventListener("keydown", event => {
  if (event.key !== "Escape" || state.mode !== "on") return;
  event.preventDefault();
  if (menu.hidden) enterRoom("away");
  else { menuOpen(false); $("#start").focus(); }
});
window.addEventListener("resize", () => {
  if (state.mode !== "on") return;
  paintWallpaper();
  for (const record of windows.values()) layoutWindow(record);
});

renderDesktopStatus();
applyTheme();

const initialMailWidth = Math.min(700, workspace.clientWidth * .54);
const initialFilesWidth = Math.min(402, workspace.clientWidth * .31);
const files = launch("files", {
  left: workspace.clientWidth - initialFilesWidth - 30, top: workspace.clientHeight * .46,
  width: initialFilesWidth, height: 302
});
files.body.openPath("/home/mail");
launch("mail", {
  left: workspace.clientWidth > 800 ? Math.max(104, workspace.clientWidth * .107) : 10,
  top: workspace.clientHeight * .16, width: initialMailWidth, height: 465
});
