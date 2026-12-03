// Root-cause probe (run in the P56 lane on 3 Nov 2026): instrumented copy of shared/robma.js counting integrand evaluations (abort at 2e7).
//   node harness/probe_rootcause.cjs app/original/shared/robma.js corpus/corpus.json <dataset ids...>
const fs = require('fs'), vm = require('vm');
const src = fs.readFileSync(process.argv[2], 'utf8');
const corpus = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
let inst = src.replace('function _adaptiveSimpson(f, a, b, tol) {',
  'function _adaptiveSimpson(f0, a, b, tol) { var f = function (x) { if (++globalThis.__n > 2e7) throw new Error("ABORT after 2e7 evaluations"); var v = f0(x); if (v > globalThis.__max) globalThis.__max = v; return v; };');
for (const id of process.argv.slice(4)) {
  const d = corpus.datasets.find(x => x.id === id);
  const ctx = { Math, globalThis: null, __n: 0, __max: 0 }; ctx.globalThis = ctx; ctx.window = ctx; vm.createContext(ctx);
  vm.runInContext(inst, ctx);
  // per-model probes: run the four integrals separately by calling analysis and catching the abort
  const t0 = Date.now(); let out;
  try { const r = ctx.AlmRoBMA.analysis(d.yi, d.sei); out = { H0FE: r.marginal.H0FE, H1FE: r.marginal.H1FE, H0RE: r.marginal.H0RE, H1RE: r.marginal.H1RE }; }
  catch (e) { out = e.message; }
  // integrand magnitude at the FE pooled mean, tau = 0 (what the absolute tolerance is compared against)
  const v = d.sei.map(s => s * s); let sw = 0, swy = 0; d.yi.forEach((y, i) => { sw += 1 / v[i]; swy += y / v[i]; });
  const mh = swy / sw; let ll = 0; d.yi.forEach((y, i) => { ll += -0.5 * Math.log(2 * Math.PI * v[i]) - (y - mh) * (y - mh) / (2 * v[i]); });
  console.log(JSON.stringify({ id, k: d.yi.length, evaluations: ctx.__n, ms: Date.now() - t0, maxIntegrand: ctx.__max, logLikAtFEmean: ll, result: out }));
}
