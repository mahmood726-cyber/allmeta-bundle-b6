// capture.cjs — runs a page snapshot's own JavaScript (via load_page.cjs) over the corpus and writes what it computes.
//   node analysis/capture.cjs <fixed|original> <page.html> <data/corpus.json> <data/reference.json> <out.json>
// The reference is read only for the "conditional" checks, where the page's own distribution functions are evaluated
// at SHELF's fitted parameters. Everything else comes from the page's input path and fitting code.
'use strict';
const fs = require('fs'), path = require('path');
const { loadPage } = require(path.join(__dirname, 'load_page.cjs'));
const [variant, htmlPath, corpusPath, refPath, outPath] = process.argv.slice(2);
if (!['fixed', 'original'].includes(variant) || !outPath) { console.error('usage: capture.cjs <fixed|original> page corpus reference out'); process.exit(2); }
const corpus = JSON.parse(fs.readFileSync(corpusPath, 'utf8'));
const ref = JSON.parse(fs.readFileSync(refPath, 'utf8'));
const refSingle = Object.fromEntries(ref.single.map(r => [r.id, r]));
const refPool = Object.fromEntries(ref.pools.map(r => [r.id, r]));
const FAM = ['normal', 't', 'gamma', 'lognormal', 'logt', 'beta', 'mirrorgamma', 'mirrorlognormal', 'mirrorlogt'];
const lim = (v, inf) => (v === null || v === undefined) ? inf : v;
const enc = x => (typeof x === 'number' && !isFinite(x)) ? (isNaN(x) ? 'NaN' : x > 0 ? 'Inf' : '-Inf') : x;
const encA = a => a.map(enc);
const P = loadPage(htmlPath);
const $ = id => P.document.getElementById(id);
const STD = [0.05, 0.25, 0.5, 0.75, 0.95];

// ---------------- fixed page ----------------
function fixedInput(cfg) {
  if (cfg.kind === 'roulette') {
    $('elicitMethod').value = 'roulette';
    $('rouletteMin').value = String(cfg.rmin); $('rouletteMax').value = String(cfg.rmax); $('rouletteBins').value = String(cfg.nbins);
    P.rebuildRoulette();
    P.appState.rouletteChips = cfg.chips.slice();
  } else {
    $('elicitMethod').value = 'quantile';
    const rows = [['pLower', 'qLower'], ['pQ1', 'qQ1'], ['pMedian', 'qMedian'], ['pQ3', 'qQ3'], ['pUpper', 'qUpper']];
    if (cfg.vals.length > rows.length) throw new Error('too many judgements for the form: ' + cfg.id);
    rows.forEach((r, i) => {
      $(r[0]).value = i < cfg.probs.length ? String(cfg.probs[i]) : '';
      $(r[1]).value = i < cfg.vals.length ? (cfg.raw ? String(cfg.raw[i]) : String(cfg.vals[i])) : '';
    });
    $('limLower').value = cfg.lower === null || cfg.lower === undefined ? '' : String(cfg.lower);
    $('limUpper').value = cfg.upper === null || cfg.upper === undefined ? '' : String(cfg.upper);
  }
  $('tDf').value = String(cfg.tdf);
  P.onQuantileChange();
  const q = P.getQuantiles();
  return { q, err: P.validateQuantiles(q) };
}
function fixedDist(fam, params, lower, upper, tdf) { return { family: fam, params: params.slice(), lower, upper, tdf }; }
function evalDist(e, cfg) {
  return { q: encA(cfg.fq.map(p => P.shelfQ(e, p))), p: encA(cfg.fv.map(x => P.shelfP(e, x))), d: encA(cfg.fv.map(x => P.shelfD(e, x))) };
}
function captureFixedSingle(cfg) {
  const r = refSingle[cfg.id];
  const { q, err } = fixedInput(cfg);
  const out = { id: cfg.id, input: q ? { vals: encA(q.vals), probs: encA(q.probs), lower: enc(q.lower), upper: enc(q.upper) } : null };
  if (err) { out.refused = true; out.reason = err; return out; }
  const fits = P.fitAllDistributions(q);
  if (!fits.length) { const f = P.shelfFitdist(q.vals, q.probs, q.lower, q.upper, q.tdf); out.refused = true; out.reason = f.error; return out; }
  const fit = fits.fit;
  out.refused = false; out.best = fit.best; out.families = {}; out.cond = {}; out.e2e = {};
  for (const f of FAM) {
    const ff = fit.families[f];
    out.families[f] = ff.fitted ? { fitted: true, params: ff.params, ssq: ff.ssq } : { fitted: false };
    if (r && !r.refused && r.families[f].fitted && cfg.fv) {
      out.cond[f] = evalDist(fixedDist(f, r.families[f].params, lim(cfg.lower, -Infinity), lim(cfg.upper, Infinity), cfg.tdf), cfg);
      if (ff.fitted) out.e2e[f] = evalDist(P.shelfExpert(fit, f), cfg);
    }
  }
  const be = P.shelfExpert(fit, fit.best);
  out.export = { family: fit.best, rcode: P.generateRCode({ expert: be, fit: fit, parameter: 'theta' }), x: cfg.xexport || [], d: encA((cfg.xexport || []).map(x => P.shelfD(be, x))) };
  return out;
}
const fitCache = new Map();
function fixedFitMember(m) {
  const key = JSON.stringify(m);
  if (!fitCache.has(key)) fitCache.set(key, P.shelfFitdist(m.vals, m.probs, lim(m.lower, -Infinity), lim(m.upper, Infinity), 3));
  return fitCache.get(key);
}
function capturePool(cfg) {
  const r = refPool[cfg.id];
  const out = { id: cfg.id };
  if (cfg.kind === 'poolprobe') {
    const err = P.shelfCheckWeights(cfg.w);
    out.refused = !!err; out.reason = err || '';
    return out;
  }
  // conditional: the page's pooling functions on SHELF's fitted distributions
  const ce = r.experts.map(e => fixedDist(e.family, e.params, lim(e.lower, -Infinity), lim(e.upper, Infinity), cfg.tdf));
  out.cond = { pcdf: encA(P.shelfPlinearpool(ce, cfg.xc, cfg.w)), pq: encA(P.shelfQlinearpool(ce, cfg.q, cfg.w)), pdens: encA(P.shelfDlinearpool(ce, cfg.xd, cfg.w)) };
  // end-to-end: the page fits each expert itself and pools
  const fits = cfg.members.map(fixedFitMember);
  if (fits.some(f => !f.ok)) { out.e2e = null; out.refused = true; return out; }
  const ee = fits.map(f => P.shelfExpert(f, cfg.d));
  out.families_used = ee.map(e => e ? e.family : null);
  if (ee.some(e => !e)) { out.e2e = null; return out; }
  out.refused = false;
  out.e2e = { pcdf: encA(P.shelfPlinearpool(ee, cfg.xc, cfg.w)), pq: encA(P.shelfQlinearpool(ee, cfg.q, cfg.w)), pdens: encA(P.shelfDlinearpool(ee, cfg.xd, cfg.w)) };
  return out;
}

// ---------------- original page ----------------
const ORIG_KEY = { 'Normal': 'normal', 'Student-t': 't', 'Gamma': 'gamma', 'Log-Normal': 'lognormal', 'Beta': 'beta', 'Half-Cauchy': 'halfcauchy' };
function origParams(f) {
  const p = f.params;
  switch (ORIG_KEY[f.family]) {
    case 'normal': return [p.mu, p.sigma];
    case 't': return [p.loc, p.scale];
    case 'gamma': return [p.shape, 1 / p.scale];
    case 'lognormal': return [p.mu_log, p.sigma_log];
    case 'beta': return [p.alpha, p.beta];
  }
  return null;
}
// the original page's own distribution functions, where they exist for a SHELF family and its limits
function origFns(fam, prm, lower, upper, tdf, origDf) {
  const [a, b] = prm, lo0 = lower === 0, unit = lower === 0 && upper === 1;
  switch (fam) {
    case 'normal': return { q: p => a + b * P.normalPPF(p), p: x => P.normalCDF((x - a) / b), d: x => P.normalPDF(x, a, b) };
    case 't': { const df = origDf || tdf; return { q: null, p: x => P.studentTCDF(x, df, a, b), d: x => P.studentTPDF(x, df, a, b) }; }
    case 'gamma': return lo0 ? { q: null, p: x => P.gammaCDF(x, a, 1 / b), d: x => P.gammaPDF(x, a, 1 / b) } : null;
    case 'lognormal': return lo0 ? { q: null, p: x => P.lognormalCDF(x, a, b), d: x => P.lognormalPDF(x, a, b) } : null;
    case 'beta': return unit ? { q: null, p: x => P.betaCDF(x, a, b), d: x => P.betaPDF(x, a, b) } : null;
  }
  return null;
}
function origEval(fns, cfg) {
  return { q: fns.q ? encA(cfg.fq.map(fns.q)) : null, p: encA(cfg.fv.map(fns.p)), d: encA(cfg.fv.map(fns.d)) };
}
const sameStd = probs => probs.length === 5 && probs.every((p, i) => p === STD[i]);
function origFit(vals) {
  $('elicitMethod').value = 'quantile';
  ['qLower', 'qQ1', 'qMedian', 'qQ3', 'qUpper'].forEach((id, i) => { $(id).value = String(vals[i]); });
  const q = P.getQuantiles();
  const err = P.validateQuantiles(q);
  if (err) return { err };
  const fits = P.fitAllDistributions(q);
  return { fits, best: P.selectBestFit(fits) };
}
function captureOriginalSingle(cfg) {
  const r = refSingle[cfg.id];
  const out = { id: cfg.id };
  let res;
  if (cfg.kind === 'roulette') {
    // the original roulette path: chips -> its interpolated 5 quantiles -> its fits
    $('elicitMethod').value = 'roulette'; $('rouletteMin').value = String(cfg.rmin); $('rouletteMax').value = String(cfg.rmax); $('rouletteBins').value = String(cfg.nbins);
    P.rebuildRoulette(); P.appState.rouletteChips = cfg.chips.slice();
    const q = P.getQuantiles(); const err = P.validateQuantiles(q);
    out.input = q ? { vals: encA([q.lower, q.q1, q.median, q.q3, q.upper]), probs: STD } : null;
    if (err) { out.refused = true; out.reason = err; return out; }
    const fits = P.fitAllDistributions(q); res = { fits, best: P.selectBestFit(fits) };
    $('elicitMethod').value = 'quantile';
  } else {
    if (!sameStd(cfg.probs) || cfg.tdf !== 3 || cfg.raw) { out.representable = false; out.refused = null; return out; }
    res = origFit(cfg.vals);
    out.input = { vals: encA(cfg.vals), probs: STD };
    if (res.err) { out.refused = true; out.reason = res.err; return out; }
  }
  out.representable = true; out.refused = false;
  const lower = lim(cfg.lower, -Infinity), upper = lim(cfg.upper, Infinity);
  const byKey = {}; res.fits.forEach(f => { if (f.ks < 900) byKey[ORIG_KEY[f.family]] = f; });
  out.best = ORIG_KEY[res.best.family];
  out.families = {}; out.cond = {}; out.e2e = {};
  for (const f of FAM) {
    const of = byKey[f];
    out.families[f] = of ? { fitted: true, params: origParams(of), ssq: null } : { fitted: false };
    if (r && !r.refused && r.families[f].fitted && cfg.fv) {
      const c = origFns(f, r.families[f].params, lower, upper, cfg.tdf, null);
      if (c) out.cond[f] = origEval(c, cfg);
      if (of) { const e = origFns(f, origParams(of), lower, upper, cfg.tdf, of.params.df); if (e) out.e2e[f] = origEval(e, cfg); }
    }
  }
  const bf = res.best, bk = ORIG_KEY[bf.family];
  const be = bk !== 'halfcauchy' ? origFns(bk, origParams(bf), lower, upper, cfg.tdf, bf.params.df) : { d: x => P.halfCauchyPDF(x, bf.params.scale) };
  const xe = cfg.xexport || [];
  out.export = { family: bk, rcode: P.generateRCode({ family: bf.family, params: bf.params, parameter: 'theta' }), x: xe, d: be ? encA(xe.map(be.d)) : null };
  return out;
}
const origFitCache = new Map();
function captureOriginalPool(cfg) {
  const r = refPool[cfg.id];
  const out = { id: cfg.id };
  if (cfg.kind === 'poolprobe') {
    // the original page's aggregation path with two experts and the probe weights
    P.loadExample('baseline_risk');
    P.__alerts.length = 0;
    let threw = false;
    cfg.w.forEach((w, i) => { P.appState.experts[i].weight = w; });
    try { P.updateAggregation(); } catch (e) { threw = true; }
    out.refused = threw || P.__alerts.length > 0;
    out.reason = out.refused ? 'refused' : 'no weight check: pooled with weights ' + JSON.stringify(P.appState.aggregated && P.appState.aggregated.weights);
    return out;
  }
  const wn = cfg.w.map(w => w / cfg.w.reduce((s, x) => s + x, 0));
  // conditional: the original's density functions at SHELF's fits, pooled by its linearPool on the reference grid
  const lower = e => lim(e.lower, -Infinity), upper = e => lim(e.upper, Infinity);
  const cf = r.experts.map(e => origFns(e.family, e.params, lower(e), upper(e), cfg.tdf, null));
  out.cond = { pcdf: null, pq: null, pdens: cf.every(Boolean) ? encA(P.linearPool(cf.map(f => cfg.xd.map(f.d)), cfg.xd, wn)) : null };
  // end-to-end: the original's own fits (its best fit only: no family choice), pooled by its linearPool
  if (cfg.d !== 'best' || !cfg.members.every(m => sameStd(m.probs))) { out.e2e = null; out.representable = false; return out; }
  const fits = cfg.members.map(m => { const k = JSON.stringify(m.vals); if (!origFitCache.has(k)) origFitCache.set(k, origFit(m.vals)); return origFitCache.get(k); });
  if (fits.some(f => f.err)) { out.e2e = null; out.refused = true; return out; }
  out.representable = true; out.refused = false;
  out.families_used = fits.map(f => ORIG_KEY[f.best.family]);
  const ef = fits.map((f, i) => { const k = ORIG_KEY[f.best.family]; const m = cfg.members[i];
    return k === 'halfcauchy' ? { d: x => P.halfCauchyPDF(x, f.best.params.scale) } : origFns(k, origParams(f.best), lim(m.lower, -Infinity), lim(m.upper, Infinity), cfg.tdf, f.best.params.df); });
  out.e2e = { pcdf: null, pq: null, pdens: ef.every(Boolean) ? encA(P.linearPool(ef.map(f => cfg.xd.map(f.d)), cfg.xd, wn)) : null };
  return out;
}

const t0 = Date.now();
const single = corpus.single.map(cfg => variant === 'fixed' ? captureFixedSingle(cfg) : captureOriginalSingle(cfg));
const pools = corpus.pools.map(cfg => variant === 'fixed' ? capturePool(cfg) : captureOriginalPool(cfg));
const html = fs.readFileSync(htmlPath);
const sha = require('crypto').createHash('sha256').update(html).digest('hex');
fs.writeFileSync(outPath, JSON.stringify({ variant, page_sha256: sha, node: process.version, single, pools }));
console.log(`${variant}: ${single.length} single, ${pools.length} pools captured in ${((Date.now() - t0) / 1000).toFixed(1)} s; page sha256 ${sha}`);
