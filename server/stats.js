// Usage summary from the relay's session log (data/sessions.jsonl).
//
//   node stats.js [days=14] [data/sessions.jsonl]
//
// On the server: ssh ubuntu@severance.lol 'node ~/space-relay/stats.js 7'
// Test pilots (names starting with Test/Тест) are left out.

const fs = require('fs');
const path = require('path');

const days = Number(process.argv[2]) || 14;
const file = process.argv[3] || path.join(__dirname, 'data', 'sessions.jsonl');
if (!fs.existsSync(file)) {
  console.log(`no sessions yet (${file})`);
  process.exit(0);
}

let systemNames = {};
try {
  const g = JSON.parse(fs.readFileSync(path.join(__dirname, 'galaxy.json'), 'utf8'));
  systemNames = Object.fromEntries(g.systems.map((s) => [s.id, s.name_en || s.name || String(s.id)]));
} catch {}

const since = Date.now() - days * 86400e3;
const sessions = fs
  .readFileSync(file, 'utf8')
  .split('\n')
  .filter(Boolean)
  .map((line) => {
    try {
      return JSON.parse(line);
    } catch {
      return null;
    }
  })
  .filter((s) => s && Date.parse(s.start) >= since && !/^(test|тест)/i.test(s.name || ''))
  .sort((a, b) => Date.parse(a.start) - Date.parse(b.start));

function hours(seconds) {
  const m = Math.round(seconds / 60);
  return m >= 60 ? `${Math.floor(m / 60)}h${String(m % 60).padStart(2, '0')}m` : `${m}m`;
}

function median(values) {
  if (!values.length) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor(sorted.length / 2)];
}

function top(list, key, weight = () => 1, n = 6) {
  const totals = new Map();
  for (const item of list) {
    for (const k of [].concat(key(item))) {
      if (k !== '' && k != null) totals.set(k, (totals.get(k) || 0) + weight(item));
    }
  }
  return [...totals].sort((a, b) => b[1] - a[1]).slice(0, n);
}

function summary(list) {
  const pilots = new Set(list.map((s) => s.name));
  const total = list.reduce((sum, s) => sum + s.seconds, 0);
  const together = list.filter((s) => s.maxOnline > 1).length;
  return (
    `${String(list.length).padStart(4)} sessions  ${String(pilots.size).padStart(3)} pilots  ` +
    `${hours(total).padStart(7)} played  median ${hours(median(list.map((s) => s.seconds))).padStart(4)}  ` +
    `${together} with others`
  );
}

// Local (server) calendar day.
const day = (s) => new Date(Date.parse(s.start) - new Date().getTimezoneOffset() * 60e3).toISOString().slice(0, 10);

console.log(`Last ${days} days, ${file}\n`);
console.log(`total       ${summary(sessions)}\n`);
for (const [d] of top(sessions, day, () => 1, 999).sort((a, b) => a[0].localeCompare(b[0]))) {
  const list = sessions.filter((s) => day(s) === d);
  const countries = top(list, (s) => s.country, () => 1, 4)
    .map(([c, n]) => `${c} ${n}`)
    .join(', ');
  console.log(`${d}  ${summary(list)}  | ${countries}`);
}

const fmt = (rows, f = (v) => v) => rows.map(([k, v]) => `${k} ${f(v)}`).join(', ') || '-';
console.log(`\ncountries  ${fmt(top(sessions, (s) => s.countryName || s.country, (s) => s.seconds, 10), hours)}`);
console.log(`devices    ${fmt(top(sessions, (s) => s.os, (s) => s.seconds), hours)}`);
console.log(`versions   ${fmt(top(sessions, (s) => s.version || '?', () => 1, 5))}`);
console.log(`pilots     ${fmt(top(sessions, (s) => s.name, (s) => s.seconds, 15), hours)}`);
console.log(`sessions   ${fmt(top(sessions, (s) => s.name, () => 1, 15))}`);
const fresh = sessions.filter((s) => s.fresh).map((s) => `${s.name} (${s.country}, ${day(s)})`);
console.log(`new        ${fresh.join(', ') || '-'}`);
const systems = top(sessions, (s) => (s.systems || []).map((id) => systemNames[id] || `#${id}`), () => 1, 10);
if (systems.length) console.log(`systems    ${fmt(systems)}`);
const ships = top(sessions, (s) => s.ships || [], () => 1, 6);
if (ships.length) console.log(`ships      ${fmt(ships)}`);
const crimes = top(sessions, (s) => s.name, (s) => s.crimes || 0, 10).filter(([, n]) => n > 0);
if (crimes.length) console.log(`wanted     ${fmt(crimes)}`);
const kills = top(sessions, (s) => s.name, (s) => s.kills || 0, 10).filter(([, n]) => n > 0);
if (kills.length) console.log(`pvp kills  ${fmt(kills)}`);
const trades = top(sessions, (s) => s.name, (s) => s.trades || 0, 10).filter(([, n]) => n > 0);
if (trades.length) console.log(`trades     ${fmt(trades)}`);
const says = top(sessions, (s) => s.name, (s) => s.says || 0, 10).filter(([, n]) => n > 0);
if (says.length) console.log(`phrases    ${fmt(says)}`);
const visitors = new Set(sessions.filter((s) => s.visitor).map((s) => s.visitor));
if (visitors.size) console.log(`\nunique devices/addresses (salted hash): ${visitors.size}`);
const old = sessions.filter((s) => s.backfill).length;
if (old) console.log(`(${old} early sessions rebuilt from the journal: no device hash, systems or PvP detail)`);
