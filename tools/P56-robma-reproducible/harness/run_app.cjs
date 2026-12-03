'use strict';
// node harness/run_app.cjs <appDir> <corpus.json> <out.json> [vm|main]   (vm = pre-registered harness; main = amendment A3)
// Captures the page's output for every corpus item (3 runs each, separate Node processes, 120 s limit per run),
// plus the deterministic components D1 (the page's normal density) and D3 (the page's exported quadrature routine).
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { spawnSync } = require('node:child_process');

const [appDir, corpusFile, outFile, modeArg] = process.argv.slice(2);
const mode = modeArg || 'vm';
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const TIMEOUT_MS = 120000, REPEATS = 3;
const items = [...corpus.datasets, ...corpus.probes];
const timing = {};
const res = { app: appDir.split(path.sep).join('/').split('/').pop(), harness: mode, items: {}, D1: null, D3: null };

for (const it of items) {
  const runs = [];
  for (let r = 0; r < REPEATS; r++) {
    const p = spawnSync(process.execPath, [path.join(__dirname, 'run_one.cjs'), appDir, corpusFile, it.id, mode],
      { encoding: 'utf8', timeout: TIMEOUT_MS, maxBuffer: 64 * 1024 * 1024 });
    if (p.error || p.status !== 0) {
      runs.push({ failed: true, reason: p.error ? (p.error.code || String(p.error)) : ('exit ' + p.status + ': ' + String(p.stderr).slice(0, 400)) });
      if (p.error && p.error.code === 'ETIMEDOUT') break;   // one timeout is enough
    } else runs.push(JSON.parse(p.stdout));
  }
  const strip = o => JSON.stringify(Object.assign({}, o, { elapsed_ms: 0 }));
  const ok = runs.filter(x => !x.failed);
  res.items[it.id] = {
    result: ok.length === runs.length ? JSON.parse(strip(ok[0])) : null,
    failure: ok.length === runs.length ? null : runs.find(x => x.failed).reason,
    runs: runs.length,
    identical_runs: ok.length === runs.length && ok.every(x => strip(x) === strip(ok[0]))
  };
  timing[it.id] = ok.map(x => x.elapsed_ms);
  process.stderr.write(it.id + ': ' + (res.items[it.id].failure || 'ok') + '\n');
}

// D1: the page's own normal density (function text taken from shared/robma.js and evaluated as written)
const src = fs.readFileSync(path.join(appDir, 'shared', 'robma.js'), 'utf8');
const m = src.match(/function _normPdf\s*\([^)]*\)\s*\{[^\n]*\}/);
if (m) {
  const ctx = vm.createContext({ Math });
  vm.runInContext(m[0], ctx);
  const grid = Array.from({ length: 21 }, (_, j) => -3 + j * 0.3);
  const gpos = Array.from({ length: 21 }, (_, j) => 0.05 + j * 0.3);
  res.D1 = { grid, normal: grid.map(x => ctx._normPdf(x, 0, 1)), gpos, halfnormal: gpos.map(x => 2 * ctx._normPdf(x, 0, 1)) };
}
// D3: the page's exported adaptive Simpson routine on integrals with known values (default tolerance)
{
  const { loadPage } = require('./page.cjs');
  const page = loadPage(path.join(appDir, 'robma', 'index.html'), 'vm');   // D3 integrands are cheap; same context as pre-registered
  const Q = page.ctx.AlmRoBMA._adaptiveSimpson;
  const phi = (x, mu, s) => Math.exp(-0.5 * ((x - mu) / s) ** 2) / (s * Math.sqrt(2 * Math.PI));
  res.D3 = typeof Q === 'function' ? {
    D3a: Q(x => phi(x, 0, 1), -9, 9),
    D3b: Q(x => 2 * phi(x, 0, 1), 0, 10),
    D3c: Q(x => x * phi(x, 0, 1), -9, 9),
    D3d: Q(x => phi(x, 0.3, 0.01), -9, 9),
    D3e: Q(x => Math.exp(x), 0, 1)
  } : null;
}
fs.writeFileSync(outFile.replace(/\.json$/, '') + '.timing.json', JSON.stringify(timing, null, 1) + '\n');
fs.writeFileSync(outFile, JSON.stringify(res, (k, v) => (typeof v === 'number' && !Number.isFinite(v)) ? String(v) : v, 1) + '\n');
