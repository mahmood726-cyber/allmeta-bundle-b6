'use strict';
// Loads a page's own scripts in a Node vm context with a minimal simulated document.
// No statistics are computed here: every number comes from the page scripts.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function assert(ok, msg) { if (!ok) throw new Error(msg); }

// UI-only scripts that are not loaded (no engine code; listed in README):
const SKIP_SRC = new Set(['../shared/toast.js', '../hub/shared/a11y-landmarks.js',
  '../hub/shared/results-export.js', '../hub/shared/chart-export-auto.js']);

function scriptsOf(html) {
  const out = [];
  const re = /<script([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html))) {
    const src = (m[1].match(/\bsrc\s*=\s*"([^"]+)"/i) || [])[1];
    if (src) out.push({ src }); else out.push({ code: m[2] });
  }
  return out;
}

function makeElement(id, initial) {
  const handlers = {};
  const el = {
    id, value: initial == null ? '' : initial, innerHTML: '', textContent: '', disabled: false, hidden: false,
    style: {}, dataset: {}, files: null, children: [], parentNode: null,
    classList: { add() {}, remove() {}, toggle() {}, contains() { return false; } },
    addEventListener(t, f) { (handlers[t] = handlers[t] || []).push(f); },
    removeEventListener() {}, setAttribute() {}, removeAttribute() {}, getAttribute() { return null; },
    querySelectorAll() { return []; }, querySelector(q) { return makeElement('q:' + q); }, appendChild(c) { return c; },
    insertBefore(c) { return c; }, removeChild() {}, remove() {}, focus() {}, click() {},
    closest() { return el; }, nextElementSibling: null, insertAdjacentHTML() {},
    getContext() { return null; },
    _fire(t) { const out = []; for (const f of handlers[t] || []) out.push(f({ type: t, target: el, preventDefault() {} })); return out; }
  };
  return el;
}

// Initial values of form controls are taken from the page's HTML (value="..." or textarea text,
// selected option of a select), so an unset field behaves as it does in a browser.
function initialValues(html) {
  const vals = new Map();
  for (const m of html.matchAll(/<input\b([^>]*)>/gi)) {
    const id = (m[1].match(/\bid\s*=\s*"([^"]+)"/) || [])[1];
    const v = (m[1].match(/\bvalue\s*=\s*"([^"]*)"/) || [])[1];
    if (id) vals.set(id, v == null ? '' : v);
  }
  for (const m of html.matchAll(/<textarea\b([^>]*)>([\s\S]*?)<\/textarea>/gi)) {
    const id = (m[1].match(/\bid\s*=\s*"([^"]+)"/) || [])[1];
    if (id) vals.set(id, m[2]);
  }
  for (const m of html.matchAll(/<select\b([^>]*)>([\s\S]*?)<\/select>/gi)) {
    const id = (m[1].match(/\bid\s*=\s*"([^"]+)"/) || [])[1];
    const opts = [...m[2].matchAll(/<option\b([^>]*)>/gi)].map(o => ({
      v: (o[1].match(/\bvalue\s*=\s*"([^"]*)"/) || [])[1], sel: /\bselected\b/.test(o[1]) }));
    if (id && opts.length) vals.set(id, (opts.find(o => o.sel) || opts[0]).v);
  }
  return vals;
}

// Strict document: only ids that exist in the page's HTML can be fetched.
function makeDocument(html, strict) {
  const ids = new Set([...html.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map(m => m[1]));
  const init = initialValues(html);
  const els = new Map();
  return {
    readyState: 'complete',
    body: makeElement('body'), head: makeElement('head'),
    documentElement: makeElement('html'),
    getElementById(id) {
      if (!ids.has(id)) { if (strict) throw new Error('page asked for unknown id ' + id); return null; }
      if (!els.has(id)) els.set(id, makeElement(id, init.get(id)));
      return els.get(id);
    },
    querySelectorAll() { return []; }, querySelector() { return null; },
    addEventListener() {}, removeEventListener() {}, createElement(t) { return makeElement(t); },
    createElementNS(ns, t) { return makeElement(t); }, createTextNode() { return makeElement('#text'); }
  };
}

// opts.now: fixed value returned by Date.now() (the MCMC page seeds its chains from the clock).
function loadPage(pageFile, opts) {
  opts = opts || {};
  const html = fs.readFileSync(pageFile, 'utf8');
  const document = makeDocument(html, opts.strict);
  const alerts = [];
  const clock = { now: opts.now == null ? 0 : opts.now };
  class PinnedDate extends Date {
    constructor(...a) { if (a.length) super(...a); else super(clock.now); }
    static now() { return clock.now; }
  }
  const sandbox = {
    document, console: opts.quiet ? { log() {}, warn() {}, error() {}, info() {}, debug() {} } : console,
    Math, JSON, Number, String, Array, Object, Set, Map, Date: PinnedDate, isFinite, parseFloat, parseInt, isNaN,
    Promise, Error, TypeError, RangeError, RegExp, Symbol, Uint8Array, Uint32Array, Float64Array, ArrayBuffer, TextEncoder,
    // real timers, unref'd so a page that polls cannot keep the process alive
    setTimeout: (f, ms) => { const t = setTimeout(f, ms || 0); t.unref(); return t; }, clearTimeout: (t) => clearTimeout(t),
    setInterval: (f, ms) => { const t = setInterval(f, ms || 0); t.unref(); return t; }, clearInterval: (t) => clearInterval(t),
    requestAnimationFrame: (f) => { const t = setTimeout(() => f(0), 0); t.unref(); return t; },
    alert: (m) => alerts.push(String(m)), confirm: () => true,
    localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} },
    sessionStorage: { getItem() { return null; }, setItem() {}, removeItem() {} },
    navigator: {}, location: { href: 'file://' + pageFile, search: '', hash: '', pathname: pageFile },
    addEventListener() {}, removeEventListener() {}, dispatchEvent() {},
    matchMedia: () => ({ matches: false, addEventListener() {}, addListener() {} }),
    getComputedStyle: () => ({ getPropertyValue() { return ''; } }),
    MutationObserver: class { observe() {} disconnect() {} },
    CustomEvent: class { constructor(t, o) { this.type = t; this.detail = o && o.detail; } },
    Blob: class {}, URL: { createObjectURL() { return ''; }, revokeObjectURL() {} },
    fetch: () => Promise.reject(new Error('no network in harness'))
  };
  sandbox.window = sandbox; sandbox.globalThis = sandbox; sandbox.self = sandbox;
  const ctx = vm.createContext(sandbox);
  const loaded = [];
  for (const s of scriptsOf(html)) {
    if (s.src) {
      if (SKIP_SRC.has(s.src)) { loaded.push('SKIP ' + s.src); continue; }
      const f = path.resolve(path.dirname(pageFile), s.src);
      assert(fs.existsSync(f), 'script not found: ' + f);
      vm.runInContext(fs.readFileSync(f, 'utf8'), ctx, { filename: f });
      loaded.push(path.relative(path.dirname(pageFile), f).split(path.sep).join('/'));
    } else {
      vm.runInContext(s.code, ctx, { filename: pageFile + '#inline' });
      loaded.push('inline');
    }
  }
  return { ctx, document, alerts, loaded, html, clock };
}

module.exports = { loadPage };
