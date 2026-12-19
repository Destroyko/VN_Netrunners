"use strict";

const $ = selector => document.querySelector(selector);
const $$ = selector => [...document.querySelectorAll(selector)];
const iconRoot = "../../assets/ui/icons/hacker/glyph/";
const workspace = $("#workspace");
const canvas = $("#network");
const graph = $("#graph");
const tooltip = $("#node-tooltip");
const ctx = canvas.getContext("2d");
const motion = matchMedia("(prefers-reduced-motion: reduce)");
const world = { width: 610, height: 462 };
const groups = {
  home: { title: "Домашняя сеть", color: "#9daf7e" },
  relay: { title: "Промежуточная сеть", color: "#8fae9c" },
  shop: { title: "Мастерская", color: "#a7ab80" }
};
const types = { pc: "Компьютер", router: "Маршрутизатор", server: "Сервер", phone: "Телефон", unknown: "Тип неизвестен" };
const nodes = [
  { id: "home", group: "home", x: 85, y: 343, title: "Мой ПК", type: "pc", address: "dom-01", access: true },
  { id: "gate", group: "home", x: 155, y: 279, title: "Домашний шлюз", type: "router", address: "dom-02", access: true },
  { id: "phone", group: "home", x: 165, y: 376, title: "Телефон", type: "phone", address: "dom-03", offline: true },
  { id: "relay", group: "relay", x: 289, y: 154, title: "Узел связи", type: "router", address: "svz-01", access: true },
  { id: "cache", group: "relay", x: 231, y: 96, title: "Кэш узла связи", type: "server", address: "svz-02" },
  { id: "unknown", group: "relay", x: 345, y: 108, type: "unknown", address: "svz-03" },
  { id: "router", group: "shop", x: 427, y: 276, title: "Шлюз мастерской", type: "router", address: "mst-01" },
  { id: "archive", group: "shop", x: 492, y: 307, title: "Хранилище", type: "server", address: "mst-02" },
  { id: "work", group: "shop", x: 437, y: 365, title: "Рабочая станция", type: "pc", address: "mst-03" },
  { id: "tablet", group: "shop", x: 527, y: 372, type: "unknown", address: "mst-04" }
];
const links = [
  ["home", "gate", true], ["gate", "phone"], ["gate", "relay", true], ["relay", "cache"],
  ["relay", "unknown"], ["relay", "router"], ["router", "archive"], ["router", "work"], ["archive", "tablet"]
];
const byId = new Map(nodes.map(node => [node.id, node]));
const originals = new Map(nodes.map(({ id, x, y }) => [id, { x, y }]));
const groupNodes = Object.fromEntries(Object.keys(groups).map(id => [id, nodes.filter(node => node.group === id)]));
const deviceIcons = Object.fromEntries(Object.keys(types).map(type => {
  const img = new Image();
  img.src = iconRoot + "node_" + type + ".svg";
  img.onload = () => drawMap();
  return [type, img];
}));
const colors = { current: "#c2d99a", access: "#79b59b", offline: "#65776c", neutral: "#99aea0", selected: "#ddd6a5" };
const camera = { zoom: 1, x: 0, y: 0 };
const size = { width: 0, height: 0, fit: 1, ratio: 1 };
const limits = { min: .50, max: 2.2 };
let selected = { kind: "node", id: "relay" };
let currentId = "relay";
let pointer;
let cameraAnimation = 0;
let previousLevel;

function level() {
  if (camera.zoom < .82) return "overview";
  return camera.zoom < 1.4 ? "nodes" : "detail";
}

function screen(x, y) {
  const scale = camera.zoom * size.fit;
  return { x: (x - world.width / 2) * scale + size.width / 2 + camera.x,
    y: (y - world.height / 2) * scale + size.height / 2 + camera.y };
}

function bounds(id) {
  const members = groupNodes[id];
  const left = Math.min(...members.map(node => node.x)) - 32;
  const top = Math.min(...members.map(node => node.y)) - 26;
  const right = Math.max(...members.map(node => node.x)) + 32;
  const bottom = Math.max(...members.map(node => node.y)) + 25;
  return { left, top, right, bottom, x: (left + right) / 2, y: (top + bottom) / 2 };
}

function topologyOpacity() {
  return Math.max(0, Math.min(1, (camera.zoom - .73) / .21));
}

function nodePoint(node, spread, centers) {
  const center = centers[node.group];
  return screen(center.x + (node.x - center.x) * spread, center.y + (node.y - center.y) * spread);
}

function line(x, y, endX, endY, color, width = 1) {
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(endX, endY);
  ctx.lineWidth = width;
  ctx.strokeStyle = color;
  ctx.stroke();
}

function roundBox(x, y, width, height, radius, fill, stroke) {
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, radius);
  ctx.fillStyle = fill;
  ctx.fill();
  if (stroke) {
    ctx.lineWidth = 1;
    ctx.strokeStyle = stroke;
    ctx.stroke();
  }
}

function text(str, x, y, color, font) {
  ctx.font = font;
  ctx.fillStyle = color;
  ctx.fillText(str, x, y);
}

function drawGrid() {
  const anchor = screen(0, 0);
  const step = Math.max(13, 23 * camera.zoom * size.fit);
  for (let y = anchor.y % step; y < size.height; y += step) {
    for (let x = anchor.x % step; x < size.width; x += step) {
      ctx.fillStyle = "#a5c5ac2b";
      ctx.fillRect(x, y, 1, 1);
    }
  }
}

function drawGroupFrame(id) {
  const box = bounds(id);
  const color = groups[id].color;
  const start = screen(box.left, box.top);
  const end = screen(box.right, box.bottom);
  ctx.setLineDash([4, 4]);
  roundBox(start.x, start.y, end.x - start.x, end.y - start.y, 11, color + "0f", color + "70");
  ctx.setLineDash([]);
  const label = groups[id].title;
  ctx.font = "600 11px Plex, sans-serif";
  const width = ctx.measureText(label).width + 16;
  roundBox(start.x + 9, start.y - 10, width, 18, 3, "#27342b", color + "70");
  text(label, start.x + 17, start.y + 3, "#becbb8", "600 11px Plex, sans-serif");
}

function groupCard(id) {
  const box = bounds(id);
  const middle = screen(box.x, box.y);
  ctx.font = "600 12px Plex, sans-serif";
  const width = Math.max(104, ctx.measureText(groups[id].title).width + 21);
  return { id, x: middle.x - width / 2, y: middle.y - 20, w: width, h: 40 };
}

function drawOverview() {
  for (const [from, to, route] of links) {
    const a = byId.get(from);
    const b = byId.get(to);
    if (a.group === b.group) continue;
    const aBounds = bounds(a.group);
    const bBounds = bounds(b.group);
    const start = screen(aBounds.x, aBounds.y);
    const end = screen(bBounds.x, bBounds.y);
    line(start.x, start.y, end.x, end.y, route ? "#9cb584ba" : "#6f8978a0", route ? 2 : 1);
  }
  for (const id of Object.keys(groups)) {
    const { x, y, w, h } = groupCard(id);
    const color = groups[id].color;
    const active = selected.kind === "group" && selected.id === id;
    roundBox(x, y, w, h, 5, active ? "#3c4b35" : "#27342a", active ? colors.current : color);
    text(groups[id].title, x + 10, y + 16, "#e0e9dd", "600 12px Plex, sans-serif");
    text(groupNodes[id].length + " узл.", x + 10, y + 31, "#aab8a9", "10px Plex Mono, monospace");
  }
}

function drawLinks(spread, centers) {
  for (const [from, to, route] of links) {
    const a = byId.get(from);
    const b = byId.get(to);
    const start = nodePoint(a, spread, centers);
    const end = nodePoint(b, spread, centers);
    const activeRoute = route && currentId !== "home";
    if (a.offline || b.offline) ctx.setLineDash([4, 4]);
    line(start.x, start.y, end.x, end.y, activeRoute ? "#acd08d" : "#759284a3", activeRoute ? 1.65 : 1);
    ctx.setLineDash([]);
    if (activeRoute) {
      const x = (start.x + end.x) / 2;
      const y = (start.y + end.y) / 2;
      ctx.fillStyle = "#c2d99a";
      ctx.fillRect(x - 1.5, y - 1.5, 3, 3);
    }
  }
}

function nodeRadius() {
  return camera.zoom > 1.32 ? 15 : 13;
}

function drawNode(node, point, detailOpacity) {
  const radius = nodeRadius();
  const current = node.id === currentId;
  const chosen = selected.kind === "node" && selected.id === node.id;
  const stroke = current ? colors.current : node.offline ? colors.offline : node.access ? colors.access : colors.neutral;
  if (chosen || current) {
    ctx.beginPath();
    ctx.arc(point.x, point.y, radius + 4, 0, Math.PI * 2);
    ctx.lineWidth = 1;
    ctx.strokeStyle = current ? "#bdd89683" : colors.selected;
    ctx.stroke();
  }
  ctx.beginPath();
  ctx.arc(point.x, point.y, radius, 0, Math.PI * 2);
  ctx.fillStyle = current ? "#42543a" : "#24342d";
  ctx.fill();
  ctx.strokeStyle = stroke;
  ctx.lineWidth = current ? 1.8 : 1;
  ctx.stroke();
  const image = deviceIcons[node.type];
  if (image.complete && image.naturalWidth) {
    ctx.globalAlpha *= node.offline ? .48 : 1;
    const iconSize = radius + 3;
    ctx.drawImage(image, point.x - iconSize / 2, point.y - iconSize / 2, iconSize, iconSize);
    if (node.offline) ctx.globalAlpha /= .48;
  }
  if (current || (chosen && detailOpacity > 0)) {
    ctx.save();
    if (!current) ctx.globalAlpha *= detailOpacity;
    const label = current && detailOpacity < .5 ? "Вы здесь" : node.title || node.address;
    ctx.font = "600 11px Plex, sans-serif";
    const w = ctx.measureText(label).width + 12;
    const y = point.y + radius + 7;
    roundBox(point.x - w / 2, y, w, 17, 3, "#253428", stroke + "80");
    text(label, point.x - w / 2 + 6, y + 12, "#dfecd8", "600 11px Plex, sans-serif");
    if (detailOpacity > .5) {
      ctx.font = "10px Plex Mono, monospace";
      text(node.address, point.x - ctx.measureText(node.address).width / 2, y + 32, "#b2c3b4", "10px Plex Mono, monospace");
    }
    ctx.restore();
  }
}

function drawMap() {
  if (!size.width || !size.height) return;
  ctx.setTransform(size.ratio, 0, 0, size.ratio, 0, 0);
  ctx.clearRect(0, 0, size.width, size.height);
  drawGrid();
  const topology = topologyOpacity();
  const detailOpacity = Math.max(0, Math.min(1, (camera.zoom - 1.29) / .28));
  if (topology < 1) {
    ctx.globalAlpha = 1 - topology;
    drawOverview();
  }
  const pulse = $("#current-pulse");
  pulse.hidden = topology < .98;
  if (topology > 0) {
    const centers = Object.fromEntries(Object.keys(groups).map(id => [id, bounds(id)]));
    ctx.globalAlpha = topology;
    for (const id of Object.keys(groups)) drawGroupFrame(id);
    drawLinks(topology, centers);
    for (const node of nodes) {
      const point = nodePoint(node, topology, centers);
      drawNode(node, point, detailOpacity);
      if (node.id === currentId) {
        pulse.style.left = point.x + "px";
        pulse.style.top = point.y + "px";
      }
    }
  }
  ctx.globalAlpha = 1;
  $("#zoom-value").textContent = Math.round(camera.zoom * 100) + "%";
  $("#zoom-out").disabled = camera.zoom <= limits.min;
  $("#zoom-in").disabled = camera.zoom >= limits.max;
  const nextLevel = level();
  if (previousLevel !== nextLevel) {
    for (const button of $$("#map-levels button")) button.setAttribute("aria-pressed", String(button.dataset.level === nextLevel));
    previousLevel = nextLevel;
  }
}

function setCamera(target, animate = true) {
  cancelAnimationFrame(cameraAnimation);
  if (!animate || motion.matches) {
    Object.assign(camera, target);
    drawMap();
    return;
  }
  const initial = { ...camera };
  const started = performance.now();
  const step = now => {
    const time = Math.min(1, (now - started) / 230);
    const t = 1 - (1 - time) ** 3;
    for (const key of Object.keys(target)) camera[key] = initial[key] + (target[key] - initial[key]) * t;
    drawMap();
    if (time < 1) cameraAnimation = requestAnimationFrame(step);
  };
  cameraAnimation = requestAnimationFrame(step);
}

function zoomAt(wanted, anchor, animate) {
  const zoom = Math.min(limits.max, Math.max(limits.min, wanted));
  const relative = zoom / camera.zoom;
  const x = anchor.x - size.width / 2;
  const y = anchor.y - size.height / 2;
  setCamera({ zoom, x: x - (x - camera.x) * relative, y: y - (y - camera.y) * relative }, animate);
}

function centerOn(point, zoom) {
  const scale = zoom * size.fit;
  setCamera({ zoom, x: (world.width / 2 - point.x) * scale, y: (world.height / 2 - point.y) * scale });
}

function showLevel(requested) {
  tooltip.hidden = true;
  if (requested === "detail") {
    const target = selected.kind === "node" ? byId.get(selected.id) : groupNodes[selected.id][0];
    selectNode(target.id);
    centerOn(target, 1.65);
  } else {
    setCamera({ zoom: requested === "overview" ? .72 : 1, x: 0, y: 0 });
  }
}

function resizeMap() {
  const rect = graph.getBoundingClientRect();
  if (rect.width < 1 || rect.height < 1) return;
  const fit = Math.min(rect.width / world.width, rect.height / world.height);
  const previousFit = size.fit;
  Object.assign(size, { width: rect.width, height: rect.height, ratio: Math.min(devicePixelRatio, 2), fit });
  camera.x *= fit / previousFit;
  camera.y *= fit / previousFit;
  canvas.width = Math.round(rect.width * size.ratio);
  canvas.height = Math.round(rect.height * size.ratio);
  drawMap();
}

function renderInspector() {
  const inspector = $("#inspector");
  if (selected.kind === "group") {
    const group = groups[selected.id];
    inspector.innerHTML = '<div class="inspect-icon"><img alt="" src="' + iconRoot + 'netmap.svg"></div>' +
      '<div class="inspect-main"><h2>' + group.title + '</h2><p>Известная группа</p></div>' +
      '<div class="inspect-state"><strong>' + groupNodes[selected.id].length + ' узл.</strong></div>';
    return;
  }
  const node = byId.get(selected.id);
  const name = node.title || "Неизвестный узел";
  const status = node.id === currentId ? "Вы здесь" : node.offline ? "Не в сети" : "В сети";
  inspector.innerHTML = '<div class="inspect-icon"><img alt="" src="' + iconRoot + "node_" + node.type + '.svg"></div>' +
    '<div class="inspect-main"><h2>' + name + '</h2><p>' + types[node.type] + ' · ' + groups[node.group].title + '</p></div>' +
    '<div class="inspect-state' + (node.offline ? ' offline' : '') + '"><strong>' + status + '</strong>' +
    '<span>' + (node.access ? "Доступ есть" : "Доступ не получен") + '</span></div>' +
    '<span class="node-address">' + node.address + '</span>';
}

function selectNode(id) {
  selected = { kind: "node", id };
  renderInspector();
  drawMap();
}

function hitTest(x, y) {
  if (level() === "overview") {
    for (const id of Object.keys(groups)) {
      const card = groupCard(id);
      if (x >= card.x && x <= card.x + card.w && y >= card.y && y <= card.y + card.h) return { kind: "group", id };
    }
  } else {
    const spread = topologyOpacity();
    const centers = Object.fromEntries(Object.keys(groups).map(id => [id, bounds(id)]));
    for (const node of nodes) {
      const point = nodePoint(node, spread, centers);
      if (Math.hypot(point.x - x, point.y - y) <= nodeRadius() + 5) return { kind: "node", id: node.id };
    }
  }
  return null;
}
function showHover(hit, point) {
  canvas.classList.toggle("hit", Boolean(hit));
  if (!hit || hit.kind !== "node") {
    tooltip.hidden = true;
    return;
  }
  const node = byId.get(hit.id);
  tooltip.textContent = (node.title || "Неизвестный узел") + " · " + node.address;
  tooltip.hidden = false;
  tooltip.style.left = Math.max(4, Math.min(size.width - tooltip.offsetWidth - 4, point.x + 14)) + "px";
  tooltip.style.top = Math.max(4, point.y - tooltip.offsetHeight - 7) + "px";
}

function pointerPoint(event) {
  const rect = canvas.getBoundingClientRect();
  return { x: event.clientX - rect.left, y: event.clientY - rect.top };
}

canvas.addEventListener("pointerdown", event => {
  if (event.button !== 0) return;
  cancelAnimationFrame(cameraAnimation);
  const point = pointerPoint(event);
  const hit = hitTest(point.x, point.y);
  const moving = hit?.kind === "group" ? groupNodes[hit.id] : hit ? [byId.get(hit.id)] : [];
  pointer = {
    id: event.pointerId, start: point, hit, moved: false, at: { x: camera.x, y: camera.y },
    nodes: moving.map(node => ({ node, x: node.x, y: node.y }))
  };
  canvas.setPointerCapture(event.pointerId);
  tooltip.hidden = true;
});

document.addEventListener("pointermove", event => {
  const point = pointerPoint(event);
  if (!pointer) {
    if (event.target === canvas) showHover(hitTest(point.x, point.y), point);
    return;
  }
  if (pointer.id !== event.pointerId) return;
  const dx = point.x - pointer.start.x;
  const dy = point.y - pointer.start.y;
  if (!pointer.moved && Math.hypot(dx, dy) < 4) return;
  pointer.moved = true;
  canvas.classList.add("dragging");
  canvas.classList.remove("hit");
  if (pointer.hit) {
    const scale = size.fit * camera.zoom;
    for (const original of pointer.nodes) {
      original.node.x = original.x + dx / scale;
      original.node.y = original.y + dy / scale;
    }
  } else {
    camera.x = pointer.at.x + dx;
    camera.y = pointer.at.y + dy;
  }
  drawMap();
});

function finishPointer(event) {
  if (event.pointerId !== pointer?.id) return;
  if (event.type === "pointerup" && !pointer.moved && pointer.hit) {
    selected = pointer.hit;
    renderInspector();
    drawMap();
  }
  pointer = null;
  canvas.classList.remove("dragging");
}

document.addEventListener("pointerup", finishPointer);
document.addEventListener("pointercancel", finishPointer);
canvas.addEventListener("lostpointercapture", finishPointer);
canvas.addEventListener("pointerleave", () => { tooltip.hidden = true; canvas.classList.remove("hit"); });
canvas.addEventListener("wheel", event => {
  event.preventDefault();
  tooltip.hidden = true;
  const delta = event.deltaMode === 1 ? event.deltaY * 16 : event.deltaY;
  zoomAt(camera.zoom * Math.exp(-delta * .0026), pointerPoint(event), false);
}, { passive: false });

canvas.addEventListener("keydown", event => {
  if (["ArrowLeft", "ArrowRight"].includes(event.key)) {
    event.preventDefault();
    const index = nodes.findIndex(node => node.id === selected.id);
    const next = index < 0 ? 0 : (index + (event.key === "ArrowRight" ? 1 : -1) + nodes.length) % nodes.length;
    const node = nodes[next];
    selectNode(node.id);
    centerOn(node, Math.max(1, camera.zoom));
  } else if (event.key === "Enter") {
    event.preventDefault();
    showLevel("detail");
  } else if (["+", "=", "-"].includes(event.key)) {
    event.preventDefault();
    zoomAt(camera.zoom * (event.key === "-" ? .8 : 1.25), { x: size.width / 2, y: size.height / 2 }, true);
  }
});

for (const button of $$("#map-levels button")) button.onclick = () => showLevel(button.dataset.level);
$("#zoom-in").onclick = () => zoomAt(camera.zoom * 1.24, { x: size.width / 2, y: size.height / 2 }, true);
$("#zoom-out").onclick = () => zoomAt(camera.zoom / 1.24, { x: size.width / 2, y: size.height / 2 }, true);
$("#reset-map").onclick = () => {
  for (const node of nodes) Object.assign(node, originals.get(node.id));
  selectNode(currentId);
  showLevel("nodes");
};
new ResizeObserver(resizeMap).observe(graph);
document.fonts.ready.then(drawMap);
$("#known-count").textContent = nodes.length + " узл. · " + Object.keys(groups).length + " группы";
renderInspector();
