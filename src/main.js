import '@fontsource-variable/figtree';
import './style.css';
import * as W from './weather.js';
import { SCENES, createView, startStage } from './stage.js';

const $ = (id) => document.getElementById(id);
const el = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids); return n; };

// ---------- state ----------

const KEY = 'little-weather', KEPT = 'little-weather-forecasts';
const read = (key) => { try { return JSON.parse(localStorage.getItem(key)); } catch { return null; } };
const write = (key, value) => { try { localStorage.setItem(key, JSON.stringify(value)); } catch { /* private mode, or full */ } };
const saved = read(KEY) ?? {};
const savedPlaces = (Array.isArray(saved.places) ? saved.places : [])
  .filter((p) => p && typeof p.id === 'string' && typeof p.name === 'string' && Number.isFinite(p.lat) && Number.isFinite(p.lon))
  .map((p) => ({ ...p, region: p.region ?? '', scene: Object.hasOwn(SCENES, p.scene) ? p.scene : 'city' }));
const state = {
  places: savedPlaces.length ? savedPlaces : W.DEFAULT_PLACES,
  current: saved.current,
  fahrenheit: saved.fahrenheit === true,
  hour: null, // null follows the clock
  date: null, // the day picked in Week; null is today
  playing: false,
};
const forecasts = new Map();
const save = () => write(KEY, { places: state.places, current: state.current, fahrenheit: state.fahrenheit });
const place = () => state.places.find((p) => p.id === state.current) ?? state.places[0];

const deg = (c) => { const v = Math.round(state.fahrenheit ? c * 1.8 + 32 : c); return `${v < 0 ? '−' : ''}${Math.abs(v)}`; };
const speed = (k) => (state.fahrenheit ? `${Math.round(k * 0.621)} mph` : `${Math.round(k)} km/h`);
const depth = (v, unit) => (state.fahrenheit ? `${(unit === 'cm' ? v / 2.54 : v / 25.4).toFixed(1)} in` : `${v > 0 && v < 9.95 ? v.toFixed(1) : Math.round(v)} ${unit}`);

// ---------- views ----------

const has3D = startStage();
const blank = { show() {}, remove() {} };
const todayView = has3D ? createView($('today-view'), { drag: true, headroom: 90 }) : blank;
const weekView = has3D ? createView($('week-view'), { drag: true, phase: 1, headroom: 90 }) : blank;

function paintSky(panel, s) {
  const { top, bottom } = W.skyFor(s);
  panel.style.setProperty('--top', W.css(top));
  panel.style.setProperty('--bottom', W.css(bottom));
  panel.style.setProperty('--ink-top', W.inkOn(top.map((v, i) => v * 0.88 + bottom[i] * 0.12)));
  panel.style.setProperty('--ink-bottom', W.inkOn(bottom.map((v, i) => v * 0.85 + top[i] * 0.15)));
  return top;
}
function pop() {
  for (const w of document.querySelectorAll('.world')) { w.classList.remove('pop'); void w.offsetWidth; w.classList.add('pop'); }
}

/** Long names get smaller before they are broken up. */
let fitted;
function fitName() {
  const n = $('place'), key = [n.textContent, $('temp').textContent.length, n.parentElement.clientWidth, document.fonts?.status].join();
  if (key === fitted || !n.clientWidth) return;
  fitted = key;
  n.style.overflowWrap = 'normal';
  for (let size = 32; size >= 20; size -= 2) { n.style.fontSize = `${size}px`; if (n.scrollWidth <= n.clientWidth && n.scrollHeight <= n.clientHeight + 4) break; }
  n.style.overflowWrap = '';
}

const WAITING = 'Looking out of the window…';
function drawToday() {
  const p = place(), wx = forecasts.get(p.id);
  $('place').textContent = p.name;
  $('today').classList.toggle('waiting', !wx);
  if (!wx) { $('outlook').textContent = WAITING; $('temp').textContent = ''; return; }
  const now = W.localNow(wx), hour = state.hour ?? now.hour;
  const c = W.conditions(wx, now.day, hour), s = W.sceneAt(p, wx, now.day, hour);
  const o = W.outlook(wx.hours, c.index);
  $('outlook').textContent = `${o.fact}. ${o.tip}`;
  $('temp').textContent = `${deg(c.temp)}°`;
  fitName();
  $('facts').textContent = `Feels ${deg(c.feels)}° · Wind ${speed(c.wind)} · ${W.wetness(c)}`;
  $('clock').textContent = W.clockLabel(hour);
  $('scenery').setAttribute('aria-label', `Scenery: ${SCENES[p.scene]}. Change it`);
  $('hour').value = hour;
  $('hour').setAttribute('aria-valuetext', `${W.clockLabel(hour)}, ${W.describe(c.code, s.alt < -0.8)}, ${deg(c.temp)} degrees`);
  $('today-view').setAttribute('aria-label', `${p.name} at ${W.clockLabel(hour)}: ${W.describe(c.code, s.alt < -0.8)}. Drag or use the arrow keys to turn.`);
  document.querySelector('meta[name=theme-color]').content = W.css(paintSky($('today'), s));
  drawCurve(p, wx, now, hour);
  todayView.show(p.scene, s);
}

/** The sun's height through the day, with rain and snow as drops under the horizon. */
function drawCurve(p, wx, now, hour) {
  const svg = $('curve'), w = svg.clientWidth, h = svg.clientHeight;
  if (!w) return;
  const date = wx.days[now.day].date, alt = (x) => W.sun(p, wx.offset, date, x).alt;
  const all = Array.from({ length: 97 }, (_, i) => alt(i / 4));
  const span = Math.max(...all.map(Math.abs)), mid = h * 0.5, X = (x) => (x / 24) * w, Y = (a) => mid - (a / span) * (h * 0.36);
  const pts = all.map((a, i) => `${X(i / 4).toFixed(1)},${Y(a).toFixed(1)}`);
  const cut = `inset(-20px ${w - X(hour)}px -20px -20px)`;
  const wet = wx.hours.slice(now.day * 24, now.day * 24 + 24).map((x, i) => {
    if (!W.isRain(x.code) && !W.isSnow(x.code)) return '';
    const n = Math.min(3, Math.ceil(x.precip / 1.2) || 1);
    return Array.from({ length: n }, (_, j) => `<circle cx="${X(i + 0.5)}" cy="${h - 3 - j * 7}" r="2.4"/>`).join('');
  }).join('');
  const a = alt(hour), up = a > -0.8;
  svg.innerHTML = `<g fill="none" stroke="currentColor" stroke-linecap="round">
      <path d="M0 ${mid}H${w}" opacity=".3"/>
      <polyline points="${pts.join(' ')}" stroke-width="2.5" opacity=".4"/>
      <polyline points="${pts.join(' ')}" stroke-width="3" style="clip-path:${cut};clip-path:${cut} view-box"/></g>
    <g fill="currentColor" opacity=".75">${wet}</g>
    <circle cx="${X(hour)}" cy="${Y(a)}" r="17" fill="#fff" opacity=".45"/>
    <circle cx="${X(hour)}" cy="${Y(a)}" r="10" fill="${up ? '#ffc629' : '#e9edff'}" stroke="#fff" stroke-width="2.5"/>`;
}

const WARM = [246, 168, 60], COOL = [77, 127, 232];
function drawWeek() {
  const p = place(), wx = forecasts.get(p.id);
  $('week').classList.toggle('waiting', !wx);
  if (!wx) { $('weekday').textContent = p.name; $('day-text').textContent = WAITING; return; }
  const picked = Math.max(0, wx.days.findIndex((x) => x.date === state.date)), d = wx.days[picked], date = (x) => new Date(`${x}T12:00Z`);
  const name = (x, weekday) => date(x).toLocaleDateString('en', { weekday, timeZone: 'UTC' });
  const s = W.sceneForDay(p, wx, picked);
  $('weekday').textContent = name(d.date, 'long');
  $('day-text').textContent = `${W.describe(d.code)}, ${deg(d.max)} degrees`;
  const snowy = W.fellAsSnow(wx, d);
  $('total-label').textContent = `${snowy ? 'Snow' : 'Rain'} in ${p.name}`;
  $('total').textContent = snowy ? depth(d.snow, 'cm') : depth(d.precip, 'mm');
  $('week-view').setAttribute('aria-label', `${p.name} on ${name(d.date, 'long')}: ${W.describe(d.code)}. Drag or use the arrow keys to turn.`);

  const hi = Math.max(...wx.days.map((x) => x.max)), lo = Math.min(...wx.days.map((x) => x.min)), span = Math.max(1, hi - lo);
  const shade = (t) => { const k = W.clamp((t + 4) / 26); return W.css(COOL.map((v, i) => W.lerp(v, WARM[i], k))); };
  if ($('days').children.length !== wx.days.length)
    $('days').replaceChildren(...wx.days.map((_, i) => el('button', { onclick: () => { state.date = forecasts.get(place().id).days[i].date; drawWeek(); } }, el('span'), el('div', { className: 'track' }, el('span'), el('b'), el('span')))));
  wx.days.forEach((x, i) => {
    const b = $('days').children[i], [label, track] = b.children, [max, bar, min] = track.children;
    const top = ((hi - x.max) / span) * 100, bottom = ((x.min - lo) / span) * 100;
    label.textContent = name(x.date, 'narrow');
    max.textContent = deg(x.max); min.textContent = deg(x.min);
    max.style.bottom = `calc(${100 - top}% + 6px)`; min.style.top = `calc(${100 - bottom}% + 6px)`;
    bar.style.cssText = `top:${top}%;bottom:${bottom}%;min-height:10px;background:linear-gradient(${shade(x.max)},${shade(x.min)})`;
    b.setAttribute('aria-pressed', i === picked);
    b.setAttribute('aria-label', `${name(x.date, 'long')}: ${W.describe(x.code)}, high ${deg(x.max)}, low ${deg(x.min)}`);
  });
  paintSky($('week'), s);
  weekView.show(p.scene, s);
}

function cardColours(s, c) {
  if (s.snow || (s.cover > 0.4 && s.alt > -4)) return ['#3f6fc0', '#8fb6ea'];
  if (s.alt < -4) return ['#2b2966', '#6b3f9c'];
  if (s.rain || s.fog) return ['#3b5779', '#7d9bbb'];
  if (c.wind > 38) return ['#0f6f84', '#4db6bb'];
  if (c.temp > 24) return ['#bd4a18', '#f0a24a'];
  return c.cloud > 0.7 ? ['#4f5f7a', '#93a3ba'] : ['#1f62c0', '#6fb3f2'];
}

const cards = new Map();
function drawPlaces() {
  const ids = state.places.map((p) => p.id);
  for (const [id, c] of cards) if (!ids.includes(id)) { c.view.remove(); c.node.remove(); cards.delete(id); }
  state.places.forEach((p, i) => {
    let c = cards.get(p.id);
    if (!c) {
      const canvas = el('canvas'), name = el('strong'), text = el('span'), temp = el('em');
      const drop = el('button', { className: 'drop', ariaLabel: `Remove ${p.name}`, onclick: () => removePlace(p.id) }, el('i', { textContent: '×' }));
      const node = el('li', { className: 'place' }, el('button', { onclick: () => choose(p.id) }, name, text, temp), canvas, drop);
      c = { node, name, text, temp, drop, view: has3D ? createView(canvas, { every: 4, phase: 2 + i, zoom: 0.9 }) : blank };
      cards.set(p.id, c);
      $('list').append(node);
    }
    // two places can share a name, such as Paris in France and in Texas
    const shared = p.region && state.places.some((x) => x.id !== p.id && x.name === p.name);
    c.name.textContent = shared ? `${p.name}, ${p.region}` : p.name;
    c.drop.hidden = state.places.length < 2;
    c.node.classList.toggle('on', p.id === place().id);
    const wx = forecasts.get(p.id);
    if (!wx) { c.text.textContent = 'Loading…'; c.temp.textContent = ''; c.node.style.cssText = '--a:#4f5f7a;--b:#93a3ba'; return; }
    const now = W.localNow(wx), k = W.conditions(wx, now.day, now.hour), s = W.sceneAt(p, wx, now.day, now.hour);
    c.text.textContent = W.outlook(wx.hours, k.index).fact;
    c.temp.textContent = `${deg(k.temp)}°`;
    const [a, b] = cardColours(s, k);
    c.node.style.cssText = `--a:${a};--b:${b}`;
    c.view.show(p.scene, s);
  });
  $('unit').textContent = state.fahrenheit ? '°F' : '°C';
  $('unit').setAttribute('aria-label', `Showing ${state.fahrenheit ? 'Fahrenheit' : 'Celsius'}. Switch units`);
}

const draw = () => { drawToday(); drawWeek(); drawPlaces(); drawNotice(); };
function drawNotice() {
  const loaded = state.places.map((p) => forecasts.get(p.id)).filter(Boolean), samples = loaded.filter((f) => f.sample).length;
  // old forecasts only need a word once updating them has failed
  const stuck = state.places.filter((p) => failed.has(p.id)).map((p) => forecasts.get(p.id)).filter((f) => f && !f.sample);
  const age = stuck.length ? W.ageOf(stuck.reduce((a, b) => (a.loaded < b.loaded ? a : b))) : null;
  $('notice').hidden = !samples && !age;
  $('notice').firstElementChild.textContent = !samples ? `Updated ${age}: live weather can’t be reached.`
    : samples === loaded.length ? 'Sample forecast: live weather can’t be reached.' : 'Some places show a sample forecast.';
}

// ---------- data ----------

async function load(p) {
  let live, problem;
  try { live = await W.fetchForecast(p); } catch (err) { problem = err; }
  // it may have been removed, or "here" may have moved, while this was on its way
  if (!state.places.some((x) => x.id === p.id && x.lat === p.lat && x.lon === p.lon)) return;
  if (live) { forecasts.set(p.id, live); failed.delete(p.id); } else {
    failed.add(p.id);
    console.warn(`No live forecast for ${p.name}:`, problem.message);
    // keep a real forecast we already have rather than replacing it with a sample
    if (!forecasts.has(p.id)) forecasts.set(p.id, W.sampleForecast(p));
  }
  draw();
}
let loadedAt = 0, retriedAt = 0;
const failed = new Set(); // places whose last download didn't work
async function loadEach(places) {
  retriedAt = Date.now();
  await Promise.all(places.map(load));
  write(KEPT, [...forecasts].filter(([, f]) => !f.sample)); // for the next time the app opens without a connection
}
const loadAll = () => { loadedAt = Date.now(); return loadEach(state.places); };
$('notice').lastElementChild.onclick = loadAll;
function tick() {
  // at midnight the week moves on, even without a new forecast
  for (const [id, f] of forecasts) { const rest = W.fromToday(f); if (rest) forecasts.set(id, rest); else forecasts.delete(id); }
  if (Date.now() - loadedAt > 30 * 60e3) loadAll();
  else if (failed.size && Date.now() - retriedAt > 2 * 60e3) loadEach(state.places.filter((p) => failed.has(p.id)));
  draw();
}
setInterval(tick, 60e3);
document.addEventListener('visibilitychange', () => { if (!document.hidden) tick(); });

function choose(id) {
  stop();
  Object.assign(state, { current: id, hour: null, date: null });
  save(); go('today'); draw(); pop();
  if (!$('places').clientWidth) $('place').focus({ preventScroll: true }); // the list has gone, and the keyboard with it
}
function removePlace(id) {
  const i = state.places.findIndex((p) => p.id === id), held = cards.get(id).node.contains(document.activeElement);
  state.places = state.places.filter((p) => p.id !== id);
  failed.delete(id);
  if (state.current === id) { state.current = state.places[0].id; state.hour = null; state.date = null; }
  save(); draw();
  if (held) cards.get((state.places[i] ?? state.places.at(-1)).id).node.firstChild.focus(); // the keyboard was on what has just gone
}
function addPlace(p) {
  const known = state.places.find((x) => W.samePlace(x, p));
  if (!known) { state.places = [...state.places, p]; loadEach([p]); }
  $('search').close();
  choose((known ?? p).id);
}

// ---------- controls ----------

function go(tab) {
  document.body.dataset.tab = tab;
  for (const b of document.querySelectorAll('nav button')) b.setAttribute('aria-current', b.dataset.go === tab);
  if (tab === 'today') drawToday(); // the curve needs its real width
}
for (const b of document.querySelectorAll('nav button')) b.onclick = () => go(b.dataset.go);

const pick = (hour) => { stop(); left = 24; followed = false; state.hour = hour; drawToday(); };
$('hour').oninput = (e) => pick(+e.target.value);
const curve = $('curve').parentElement;
const follow = (e) => { const r = $('curve').getBoundingClientRect(); pick(W.clamp(((e.clientX - r.left) / r.width) * 24, 0, 23.95)); };
curve.onpointerdown = (e) => { if (e.button || !e.isPrimary) return; curve.setPointerCapture(e.pointerId); follow(e); };
curve.onpointermove = (e) => { if (curve.hasPointerCapture(e.pointerId)) follow(e); };
curve.onfocus = () => $('hour').focus({ preventScroll: true }); // the arrow keys go on from where it was pressed
$('clock').onclick = () => { stop(); state.hour = null; drawToday(); };
$('scenery').onclick = () => {
  const names = Object.keys(SCENES), p = place();
  const scene = names[(names.indexOf(p.scene) + 1) % names.length];
  state.places = state.places.map((x) => (x.id === p.id ? { ...x, scene } : x));
  save(); draw(); pop();
};
$('unit').onclick = () => { state.fahrenheit = !state.fahrenheit; save(); draw(); };

const PLAY = 'M8 5.5v13l10.500-6.500z', PAUSE = 'M7.500 6h3v12h-3zM13.500 6h3v12h-3z', DAY_SECONDS = 16;
function setPlaying(on) {
  state.playing = on;
  $('play').firstElementChild.textContent = on ? 'Pause' : 'Play day';
  $('play').querySelector('path').setAttribute('d', on ? PAUSE : PLAY);
}
const stop = () => state.playing && setPlaying(false);
let left = 24, followed = false;
$('play').onclick = () => {
  if (state.playing) return stop();
  const wx = forecasts.get(place().id);
  if (!wx) return;
  // a full lap of the clock that ends where it began
  if (state.hour === null || left <= 0) left = 24;
  if (state.hour === null) { followed = true; state.hour = W.localNow(wx).hour; }
  setPlaying(true);
  let last = performance.now();
  requestAnimationFrame(function step(t) {
    if (!state.playing) return;
    const move = Math.min(left, (Math.max(0, t - last) / 1000) * (24 / DAY_SECONDS));
    last = t; left -= move;
    state.hour = (state.hour + move) % 24;
    if (left <= 0) { stop(); if (followed) { state.hour = null; followed = false; } }
    drawToday();
    requestAnimationFrame(step);
  });
};

// search
const note = (t) => ($('search-note').textContent = t);
$('add').onclick = () => { $('query').value = ''; $('results').replaceChildren(); note(''); $('search').showModal(); $('query').focus(); };
$('close').onclick = () => $('search').close();
$('search').onclick = (e) => { if (e.target === $('search')) $('search').close(); };
let ticket = 0, wait;
async function search() {
  const text = $('query').value.trim(), mine = ++ticket;
  $('results').replaceChildren();
  if (text.length < 2) return note('');
  note('Searching…');
  try {
    const found = await W.searchPlaces(text);
    if (mine !== ticket) return;
    note(found.length ? '' : `Nothing found for “${text}”. Check the spelling.`);
    $('results').replaceChildren(...found.map((p) => el('li', {}, el('button', { className: 'result', type: 'button', onclick: () => addPlace(p) }, p.name, el('small', { textContent: [p.region, SCENES[p.scene]].filter(Boolean).join(' · ') })))));
  } catch {
    if (mine === ticket) note('Search can’t reach the place directory. Check your connection and try again.');
  }
}
$('query').oninput = () => { clearTimeout(wait); wait = setTimeout(search, 300); };
$('search-form').onsubmit = (e) => { e.preventDefault(); clearTimeout(wait); search(); };
$('locate').hidden = !navigator.geolocation || self !== top;
$('locate').onclick = () => {
  note('Finding you…');
  const mine = ++ticket;
  navigator.geolocation.getCurrentPosition(
    ({ coords }) => {
      if (mine !== ticket || !$('search').open) return; // closed, or searching instead
      const old = state.places.find((p) => p.id === 'here'), lat = +coords.latitude.toFixed(2), lon = +coords.longitude.toFixed(2);
      // the scenery may have been picked by hand
      const near = old && Math.abs(old.lat - lat) < 0.2 && Math.abs(old.lon - lon) < 0.2;
      const scene = near ? old.scene : W.guessScene({ elevation: coords.altitude ?? 100, population: 100000 });
      state.places = state.places.filter((p) => p !== old);
      forecasts.delete('here');
      addPlace({ id: 'here', name: 'My location', region: '', lat, lon, scene });
    },
    () => mine === ticket && note('Your location isn’t available. Search for your city instead.'),
    { timeout: 10000 },
  );
};

if (!has3D) for (const w of document.querySelectorAll('.world')) w.append(el('p', { textContent: 'This browser can’t show the 3D scene.', style: 'text-align:center;padding-top:30%' }));
const resized = new ResizeObserver(() => drawToday());
resized.observe($('curve'));
document.fonts?.ready.then(draw);
go('today');
try { for (const [id, f] of read(KEPT) ?? []) { const rest = W.fromToday(f); if (rest) forecasts.set(id, rest); } } catch { forecasts.clear(); }
draw();
loadAll();
