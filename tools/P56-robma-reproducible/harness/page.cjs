'use strict';
// Loads the robma web page's own scripts in a Node vm context with a minimal simulated document, in page order.
// No statistics are computed here: every number comes from the page scripts.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// UI-only script that is not loaded (no engine code; recorded in README):
const SKIP_SRC = new Set(['../hub/shared/a11y-landmarks.js']);

function scriptsOf(html) {
  const out = [];
  const re = /<script([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html))) {
    const src = (m[1].match(/\bsrc\s*=\s*"([^"]+)"/i) || [])[1];
    out.push(src ? { src } : { code: m[2] });
  }
  return out;
}

function makeElement(id) {
  const listeners = {};
  return {
    id, value: '', innerHTML: '', textContent: '', style: {}, dataset: {}, listeners,
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener(t, fn) { (listeners[t] = listeners[t] || []).push(fn); },
    removeEventListener() {}, setAttribute() {}, getAttribute() { return null; },
    querySelectorAll() { return []; }, querySelector() { return null; }, appendChild() {}, removeChild() {}, click() {}, focus() {},
    dispatch(t) { (listeners[t] || []).forEach(fn => fn({ type: t, target: this })); }
  };
}

// Strict document: only ids that exist in the page's HTML can be fetched.
function makeDocument(html) {
  const ids = new Set([...html.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map(m => m[1]));
  const els = new Map();
  const body = makeElement('body');
  const created = [];
  return {
    created,
    readyState: 'complete', body, documentElement: makeElement('html'),
    getElementById(id) {
      if (!ids.has(id)) throw new Error('page asked for unknown id ' + id);
      if (!els.has(id)) els.set(id, makeElement(id));
      return els.get(id);
    },
    querySelectorAll() { return []; }, querySelector() { return null; },
    addEventListener() {}, createElement(t) { const e = makeElement(t); created.push(e); return e; }
  };
}

// mode 'vm'   (pre-registered): the page's scripts run in a separate vm context whose global is the sandbox object.
// mode 'main' (PREREG amendment A3, post hoc): the same sandbox properties are installed as globals of this Node process
//              (one process per run) and the scripts run in the main context; the vm context ran this page's numeric code
//              15-23 times slower than plain V8, which turned the 120 s limit into a test of the harness.
function loadPage(pageFile, mode) {
  mode = mode || 'vm';
  const html = fs.readFileSync(pageFile, 'utf8');
  const document = makeDocument(html);
  const sandbox = {
    document, console, Math, JSON, Number, String, Array, Object, Set, Map, Date, isFinite, isNaN, parseFloat, parseInt,
    encodeURIComponent, alert() {}, localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} },
    navigator: {}, location: { href: 'file://' + pageFile }
  };
  let ctx, run;
  if (mode === 'main') {
    for (const k of ['document', 'alert', 'localStorage']) globalThis[k] = sandbox[k];
    globalThis.window = globalThis; globalThis.self = globalThis;
    ctx = globalThis; run = (code, filename) => vm.runInThisContext(code, { filename });
  } else {
    sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
    ctx = vm.createContext(sandbox); run = (code, filename) => vm.runInContext(code, ctx, { filename });
  }
  const loaded = [];
  for (const s of scriptsOf(html)) {
    if (s.src) {
      if (SKIP_SRC.has(s.src)) { loaded.push('SKIP ' + s.src); continue; }
      const f = path.resolve(path.dirname(pageFile), s.src);
      if (!fs.existsSync(f)) throw new Error('script not found: ' + f);
      run(fs.readFileSync(f, 'utf8'), f);
      loaded.push(path.relative(path.dirname(pageFile), f).split(path.sep).join('/'));
    } else {
      run(s.code, pageFile + '#inline');
      loaded.push('inline');
    }
  }
  return { ctx, document, loaded, html, mode };
}

// Drive the page as a user does: put the text in the study box and fire its input event.
function runText(page, text) {
  const ta = page.document.getElementById('f-data');
  ta.value = text;
  ta.dispatch('input');
  return {
    last: page.ctx._almLastRoBMA(),
    headline: page.document.getElementById('headline').innerHTML,
    headlineText: page.document.getElementById('headline').textContent,
    table: page.document.getElementById('model-body').innerHTML
  };
}

// Press the page's 'Download full RoBMA R script' button and return the script text it would save.
function downloadR(page) {
  const before = page.document.created.length;
  page.document.getElementById('btn-r').dispatch('click');
  const a = page.document.created.slice(before).find(e => typeof e.href === 'string' && e.href.startsWith('data:'));
  if (!a) return null;
  return decodeURIComponent(a.href.slice(a.href.indexOf(',') + 1));
}

module.exports = { loadPage, runText, downloadR };
