const windows = {
  terminal: { element: $("#terminal-window"), state: "open" },
  map: { element: $("#map-window"), state: "open" }
};
let activeWindow = "map";
let expandedWindow = null;

function updateWindows() {
  const viewing = Object.keys(windows).filter(id => windows[id].state === "open" && (!expandedWindow || expandedWindow === id));
  workspace.dataset.layout = viewing.length === 2 ? "split" : viewing.length === 1 ? "single" : "empty";
  $("#restore-pair").hidden = viewing.length !== 0;
  for (const [id, record] of Object.entries(windows)) {
    const viewable = viewing.includes(id);
    record.element.hidden = !viewable;
    record.element.classList.toggle("active", id === activeWindow);
    const max = record.element.querySelector('[data-action="maximize"]');
    max.setAttribute("aria-pressed", String(expandedWindow === id));
    max.textContent = expandedWindow === id ? "❐" : "□";
    max.title = expandedWindow === id ? "Восстановить" : "Развернуть";
    max.setAttribute("aria-label", max.title + (id === "terminal" ? " терминал" : " карту"));
    const task = document.querySelector('[data-window="' + id + '"]');
    task.dataset.state = id === activeWindow && viewable ? "active" : record.state === "closed" ? "closed" : viewable ? "open" : "hidden";
    task.setAttribute("aria-pressed", String(id === activeWindow && viewable));
  }
}

function animateWindow(element, reverse) {
  if (motion.matches) return Promise.resolve();
  const from = reverse ? { opacity: 1, transform: "translateY(0) scale(1)" } :
    { opacity: .28, transform: "translateY(11px) scale(.985)" };
  const to = reverse ? { opacity: .28, transform: "translateY(11px) scale(.985)" } :
    { opacity: 1, transform: "translateY(0) scale(1)" };
  return element.animate([from, to], { duration: reverse ? 130 : 170, easing: "cubic-bezier(.22,.7,.25,1)" }).finished;
}

function openWindow(id, animate = true) {
  const record = windows[id];
  if (record.transitioning) return;
  const wasHidden = record.element.hidden;
  if (expandedWindow !== id) expandedWindow = null;
  record.state = "open";
  activeWindow = id;
  updateWindows();
  if (animate && wasHidden) animateWindow(record.element, false);
}

async function closeWindow(id, state) {
  const record = windows[id];
  if (record.transitioning) return;
  record.transitioning = true;
  await animateWindow(record.element, true);
  record.transitioning = false;
  record.state = state;
  if (expandedWindow === id) expandedWindow = null;
  if (activeWindow === id) activeWindow = Object.keys(windows).find(key => windows[key].state === "open") || null;
  updateWindows();
  document.querySelector('[data-window="' + id + '"]').focus();
}

function maximizeWindow(id) {
  if (windows[id].transitioning) return;
  expandedWindow = expandedWindow === id ? null : id;
  activeWindow = id;
  updateWindows();
  animateWindow(windows[id].element, false);
}

for (const [id, record] of Object.entries(windows)) {
  const titlebar = record.element.querySelector(".titlebar");
  titlebar.querySelector('[data-action="minimize"]').onclick = () => closeWindow(id, "minimized");
  titlebar.querySelector('[data-action="close"]').onclick = () => closeWindow(id, "closed");
  titlebar.querySelector('[data-action="maximize"]').onclick = () => maximizeWindow(id);
  titlebar.ondblclick = event => { if (!event.target.closest("button")) maximizeWindow(id); };
  record.element.addEventListener("pointerdown", () => {
    activeWindow = id;
    updateWindows();
  });
  record.element.addEventListener("focusin", () => {
    activeWindow = id;
    updateWindows();
  });
  document.querySelector('[data-window="' + id + '"]').onclick = () => {
    if (activeWindow === id && !record.element.hidden) closeWindow(id, "minimized");
    else openWindow(id);
  };
}

function restorePair() {
  if (Object.values(windows).some(record => record.transitioning)) return;
  for (const record of Object.values(windows)) record.state = "open";
  expandedWindow = null;
  activeWindow = "map";
  updateWindows();
}

$("#home-task").onclick = restorePair;
$("#restore-pair").onclick = restorePair;
$("#find-archive").onclick = () => {
  openWindow("map");
  selectNode("archive");
  showLevel("detail");
};
updateWindows();

const output = $("#output");
const terminal = $("#console");
const entry = $("#terminal-input");
const history = [];
let historyIndex = 0;
let draft = "";

function print(text, type = "") {
  const line = document.createElement("p");
  line.className = text ? type : "space";
  line.textContent = text;
  output.append(line);
  terminal.scrollTop = terminal.scrollHeight;
}

const terminalActions = {
  help() {
    print("help    список действий");
    print("map     открыть карту");
    print("status  состояние сеанса");
    print("clear   очистить экран");
  },
  map() {
    print("Карта сети открыта.", "ok");
    openWindow("map");
  },
  status() {
    const scenario = $("#scenario").value;
    print("Известно узлов: " + nodes.length);
    print("Текущий узел: " + byId.get(currentId).address);
    if (scenario !== "quiet") print(scenario === "critical" ? "Трейс: критический" : "Трейс: активен", "warn");
  },
  clear() { output.replaceChildren(); }
};

$("#terminal-form").onsubmit = event => {
  event.preventDefault();
  const command = entry.value.trim().toLowerCase();
  if (!command) return;
  print("home:/home$ " + command, "command");
  entry.value = "";
  history.push(command);
  historyIndex = history.length;
  draft = "";
  if (Object.hasOwn(terminalActions, command)) terminalActions[command]();
  else print("Такого действия нет. Справка: help.", "error");
};

entry.addEventListener("keydown", event => {
  if (event.key === "Tab" && entry.value.trim()) {
    const prefix = entry.value.trim().toLowerCase();
    const matches = Object.keys(terminalActions).filter(command => command.startsWith(prefix));
    if (matches.length === 1 && matches[0] !== entry.value) {
      event.preventDefault();
      entry.value = matches[0];
    }
  } else if (["ArrowUp", "ArrowDown"].includes(event.key)) {
    event.preventDefault();
    if (historyIndex === history.length) draft = entry.value;
    historyIndex = Math.max(0, Math.min(history.length, historyIndex + (event.key === "ArrowUp" ? -1 : 1)));
    entry.value = historyIndex === history.length ? draft : history[historyIndex];
    entry.setSelectionRange(entry.value.length, entry.value.length);
  }
});
terminal.onclick = () => {
  if (!getSelection()?.toString()) entry.focus();
};

print("VulpeOS 4.08 (tty1)", "command");
print("ядро 6.1.0-17-hardened", "muted");
print("");
print("Последний сеанс", "muted");
print("Мой ПК → Домашний шлюз");
print("             → Узел связи");
print("");
print("Карта обновлена · " + nodes.length + " узл.", "ok");
print("Текущий узел: Узел связи");
print("");
print("Справка по терминалу: help", "muted");

const programs = $("#program-widgets");
const originalCards = [...programs.children];
let draggedCard;

function reorder(card, target) {
  if (card === target || !target) return;
  if (card.compareDocumentPosition(target) & Node.DOCUMENT_POSITION_FOLLOWING) target.after(card);
  else target.before(card);
}

for (const button of $$("[data-card]")) {
  const card = button.closest(".card");
  if (button.dataset.card === "collapse") {
    const content = card.querySelector(".card-content");
    button.setAttribute("aria-expanded", "true");
    button.onclick = () => {
      const collapsed = card.classList.toggle("collapsed");
      button.textContent = collapsed ? "+" : "−";
      button.title = collapsed ? "Развернуть" : "Свернуть";
      button.setAttribute("aria-expanded", String(!collapsed));
      button.setAttribute("aria-label", button.title + " · " + card.querySelector("h3").textContent);
      content.inert = collapsed;
    };
  } else {
    button.onclick = () => {
      card.hidden = true;
      $("#reset-widgets").focus();
    };
  }
}

for (const card of originalCards) {
  const grip = card.querySelector(".grip");
  grip.onclick = () => reorder(card, originalCards.find(item => item !== card && !item.hidden));
  grip.ondragstart = event => {
    draggedCard = card;
    event.dataTransfer.setData("text/plain", card.id);
    event.dataTransfer.effectAllowed = "move";
  };
  grip.ondragend = () => { draggedCard = null; for (const item of originalCards) item.classList.remove("drag-target"); };
  card.ondragover = event => {
    if (!draggedCard || draggedCard === card) return;
    event.preventDefault();
    card.classList.add("drag-target");
  };
  card.ondragleave = event => { if (!card.contains(event.relatedTarget)) card.classList.remove("drag-target"); };
  card.ondrop = event => {
    if (!draggedCard) return;
    event.preventDefault();
    card.classList.remove("drag-target");
    reorder(draggedCard, card);
  };
}

$("#reset-widgets").onclick = () => {
  for (const card of originalCards) {
    card.hidden = false;
    programs.append(card);
  }
  for (const button of $$('.card [aria-expanded="false"]')) button.click();
};

function showScenario(id) {
  const quiet = id === "quiet";
  const critical = id === "critical";
  const card = $("#trace-card");
  const meter = card.querySelector(".trace-meter");
  const percent = critical ? 15 : 62;
  currentId = quiet ? "home" : "relay";
  card.hidden = quiet;
  card.classList.toggle("critical", critical);
  meter.setAttribute("aria-valuenow", String(percent));
  meter.firstElementChild.style.width = percent + "%";
  $("#trace-caption").textContent = critical ? "Осталось мало времени" : "Мониторинг активен";
  $(".trace-alert").hidden = !critical;
  renderInspector();
  drawMap();
}

$("#scenario").onchange = event => {
  const id = event.target.value;
  showScenario(id);
  if (id === "quiet") print("Мониторинг: трейс завершён.", "ok");
  else print(id === "critical" ? "Трейс: осталось мало времени." : "Трейс: мониторинг активен.", "warn");
};
showScenario($("#scenario").value);
