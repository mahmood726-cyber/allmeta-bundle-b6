// Context-speed probe (P56 lane, 3 Nov 2026): one analysis via require (plain V8), a vm context with host Math (vmhost) or its own (vmown).
//   node harness/probe_context_speed.cjs app/original/shared/robma.js corpus/corpus.json <dataset id> require|vmhost|vmown
const fs = require('fs'), vm = require('vm');
const corpus = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const d = corpus.datasets.find(x => x.id === process.argv[4]);
const mode = process.argv[5];
let A;
if (mode === 'require') A = require(require('path').resolve(process.argv[2]));
else { const ctx = mode === 'vmhost' ? { Math } : {}; ctx.window = ctx; vm.createContext(ctx); vm.runInContext(fs.readFileSync(process.argv[2], 'utf8'), ctx); A = ctx.AlmRoBMA; }
const t0 = Date.now(); const r = A.analysis(d.yi, d.sei);
console.log(mode, d.id, Date.now() - t0, 'ms', JSON.stringify(r.marginal));
