'use strict';
// Drives the three pages through their own inputs and buttons and records what they compute.
//   node harness/run_app.cjs <app root, e.g. app/original> <corpus.json> <out.json> [--only A|B|C] [--reps N]
// The app root holds allmeta/<page>/index.html with the page's scripts at their relative paths.
// No statistics are computed here: every recorded number is read from the page.
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');

const [root, corpusFile, outFile, ...rest] = process.argv.slice(2);
const only = rest.includes('--only') ? rest[rest.indexOf('--only') + 1] : null;
const repsArg = rest.includes('--reps') ? +rest[rest.indexOf('--reps') + 1] : null;
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const page = (p) => path.join(root, 'allmeta', p, 'index.html');
const arr = (x) => [].concat(x);
// non-finite numbers are recorded as strings so they survive JSON
const enc = (x) => (typeof x === 'number' && !Number.isFinite(x)) ? String(x) : x;
const ticks = (n) => new Promise((r) => setTimeout(r, n));

function ds(id) {
  const d = corpus.datasets[id];
  return { y: arr(d.y), se: arr(d.se), vi: arr(d.vi), k: d.k, labels: d.labels ? arr(d.labels) : null };
}
function label(d, i) { return d.labels ? d.labels[i] : 'S' + (i + 1); }

function runA() {
  const out = {};
  for (const cf of corpus.A) {
    const d = ds(cf.data);
    const pg = loadPage(page('bayesian-ma'), { strict: true, quiet: true });
    const doc = pg.document, set = (id, v) => { doc.getElementById(id).value = String(v); };
    set('f-data', d.y.map((y, i) => label(d, i) + ', ' + String(y) + ', ' + String(d.se[i])).join('\n'));
    set('f-mu0', cf.mu0); set('f-tau0', cf.tau0); set('f-tau-method', cf.method);
    set('f-tau2-manual', cf.tau2_manual); set('f-threshold', cf.threshold); set('f-rope', cf.rope);
    doc.getElementById('f-data')._fire('input');                 // the page re-renders on input
    const last = pg.ctx._almLastBayes();
    const studies = d.y.map((y, i) => ({ est: y, se: d.se[i] }));
    const opts = { mu0: cf.mu0, tau0: cf.tau0, threshold: cf.threshold, rope: cf.rope };
    if (cf.method === '0') opts.tau2 = 0; else if (cf.method === 'manual') opts.tau2 = cf.tau2_manual;
    const h = pg.ctx.__almBayesMA(studies, opts);
    out[cf.id] = {
      page: last ? { k: last.k, mu: enc(last.mu), lo: enc(last.lo), hi: enc(last.hi) } : null,
      hook: { tau2PM: enc(h.tau2PM), tau2: enc(h.tau2), mu: enc(h.post.mu), sd: enc(h.post.sd), lo: enc(h.post.lo),
              hi: enc(h.post.hi), pLess: enc(h.pLess), pInside: enc(h.pInside) },
      alerts: pg.alerts
    };
  }
  return out;
}

function runB() {
  const out = {};
  for (const cf of corpus.B) {
    const d = ds(cf.data);
    const pg = loadPage(page('bma-tau-priors'), { strict: true, quiet: true });
    const doc = pg.document;
    doc.getElementById('src').value = d.y.map((y, i) => label(d, i) + ', ' + String(y) + ', ' + String(d.vi[i])).join('\n');
    doc.getElementById('btn-run')._fire('click');
    const r = pg.ctx.__almLastBMA();
    out[cf.id] = r == null ? { refusal: true, message: doc.getElementById('summary-card').innerHTML } : {
      refusal: false, ok: r.ok, muHat: enc(r.muHat), sePost: enc(r.sePost), ci_lo: enc(r.ci_lo), ci_hi: enc(r.ci_hi),
      perModel: r.perModel.map((m) => ({ name: m.name, weight: enc(m.weight), muHat: enc(m.muHat), sePost: enc(m.sePost),
                                         tau2_mode: enc(m.tau2_mode) }))
    };
  }
  return out;
}

async function runC() {
  const out = {};
  const M = corpus.mcmc;
  const reps = repsArg || M.reps;
  for (const cf of corpus.C) {
    const d = ds(cf.data);
    const res = [];
    for (let r = 0; r < (cf.refusal ? 1 : reps); r++) {
      const pg = loadPage(page('bayesian-mcmc'), { strict: true, quiet: true, now: arr(M.clock)[r] });
      await ticks(5); await ticks(60);                       // let the page's own start-up run finish
      while (pg.document.getElementById('btn-run').disabled) await ticks(20);
      const doc = pg.document;
      doc.getElementById('src').value = d.y.map((y, i) => String(y) + ', ' + String(d.se[i]) + ', ' + label(d, i)).join('\n');
      doc.getElementById('iter').value = String(M.iter); doc.getElementById('burn').value = String(M.burn);
      doc.getElementById('tau-prior').value = String(cf.tauPrior); doc.getElementById('chains').value = String(M.chains);
      await Promise.all(doc.getElementById('btn-run')._fire('click'));
      const L = pg.ctx.__almLastMCMC();
      if (L == null) { res.push({ refusal: true, status: doc.getElementById('status').textContent }); continue; }
      const o = {};
      for (const k of Object.keys(L)) o[k] = enc(L[k]);
      res.push(o);
    }
    out[cf.id] = res;
    process.stderr.write('.');
  }
  process.stderr.write('\n');
  return out;
}

(async () => {
  const keepAlive = setInterval(() => {}, 1000);     // page timers are unref'd; keep the loop alive while awaiting them
  const cap = { root: path.basename(path.resolve(root)) };
  if (!only || only === 'A') cap.A = runA();
  if (!only || only === 'B') cap.B = runB();
  if (!only || only === 'C') cap.C = await runC();
  fs.writeFileSync(outFile, JSON.stringify(cap, null, 1) + '\n');
  console.log('wrote', outFile);
  clearInterval(keepAlive);
})().catch((e) => { console.error(e); process.exit(1); });
