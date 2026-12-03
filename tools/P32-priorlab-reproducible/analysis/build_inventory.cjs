// Node equivalent of build_inventory.R: writes SOURCE_SHA256.json (all files except .git/, .validate-work/ and the inventory).
//   node analysis/build_inventory.cjs      (run from the archive root)
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const out = {};
(function walk(d) {
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    const p = d === '.' ? e.name : d + '/' + e.name;
    if (e.isDirectory()) { if (e.name === '.git' || e.name === '.validate-work') continue; walk(p); }
    else if (p !== 'SOURCE_SHA256.json') out[p] = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
  }
})('.');
const sorted = Object.fromEntries(Object.keys(out).sort().map(k => [k, out[k]]));
fs.writeFileSync('SOURCE_SHA256.json', JSON.stringify(sorted, null, 2) + '\n');
console.log(Object.keys(sorted).length, 'files hashed');
