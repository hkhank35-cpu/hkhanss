// GÖKTÜRKSS EPG servisi: kaynak XMLTV dosyalarını indirir, birleştirir, kanal adlarını eşleştirmek
// için normalleştirir ve epg-out/ altına tr.xml.gz + index.json yazar. Bağımlılık yok (Node 18+).
// Kullanım: node epg/build.mjs [çıktı klasörü]
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { gunzipSync, gzipSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = process.argv[2] || join(here, '..', 'epg-out');
const sources = readFileSync(join(here, 'sources.txt'), 'utf8').split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith('#'));

/** Same rule in every app (Android GlobalEpg.key, desktop/iOS): TR fold, drop quality tags. */
export function key(name) {
  let s = String(name).toLocaleLowerCase('tr')
    .replace(/ı/g, 'i').replace(/ş/g, 's').replace(/ğ/g, 'g').replace(/ü/g, 'u').replace(/ö/g, 'o').replace(/ç/g, 'c')
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  s = s.replace(/^\s*(\[[^\]]*\]|\([^)]*\)|[a-z]{2,3}\s*[:|]|\|[a-z]{2,3}\|)\s*/, '');
  s = s.replace(/\b(uhd|fhd|hd|sd|4k|8k|hevc|h\.?26[45]|tr|turk|turkiye|backup|yedek|raw)\b/g, ' ');
  return s.replace(/&amp;/g, '&').replace(/[^a-z0-9&+]/g, '');
}

const unesc = s => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&');

function parseTime(t) {
  const m = /^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)\s*([+-]\d{4})?/.exec(t || '');
  if (!m) return 0;
  const [, y, mo, d, h, mi, se, tz] = m;
  let ms = Date.UTC(+y, +mo - 1, +d, +h, +mi, +se);
  if (tz) ms -= (tz[0] === '-' ? -1 : 1) * ((+tz.slice(1, 3)) * 60 + (+tz.slice(3, 5))) * 60000;
  return ms;
}

async function fetchXml(url) {
  const r = await fetch(url, { headers: { 'User-Agent': 'GOKTURKSS-EPG/1.0' } });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  let buf = Buffer.from(await r.arrayBuffer());
  if (buf[0] === 0x1f && buf[1] === 0x8b) buf = gunzipSync(buf);
  return buf.toString('utf8').replace(/^\uFEFF/, '');
}

const now = Date.now();
const from = now - 6 * 3600e3, to = now + 4 * 86400e3;
const channels = new Map();   // id -> {id, names:Set, icon, xml, progs:[]}
const byKey = new Map();      // key -> id
const report = [];

for (const url of sources) {
  let xml;
  try { xml = await fetchXml(url); } catch (e) { report.push(`${url}: HATA ${e.message}`); continue; }
  const local = new Map();
  for (const m of xml.matchAll(/<channel\s+id="([^"]+)"[^>]*>([\s\S]*?)<\/channel>/g)) {
    const id = unesc(m[1]);
    const names = [...m[2].matchAll(/<display-name[^>]*>([^<]*)<\/display-name>/g)].map(x => unesc(x[1]).trim()).filter(Boolean);
    const icon = /<icon\s+src="([^"]+)"/.exec(m[2])?.[1] || '';
    local.set(id, { id, names: new Set(names), icon, progs: [] });
  }
  let n = 0;
  for (const m of xml.matchAll(/<programme\s+([^>]*)>([\s\S]*?)<\/programme>/g)) {
    const attrs = m[1];
    const ch = unesc(/channel="([^"]+)"/.exec(attrs)?.[1] || '');
    const c = local.get(ch);
    if (!c) continue;
    const start = parseTime(/start="([^"]+)"/.exec(attrs)?.[1]);
    const stop = parseTime(/stop="([^"]+)"/.exec(attrs)?.[1]);
    if (!start || !stop || stop < from || start > to) continue;
    c.progs.push({ start, stop, body: m[2].trim() });
    n++;
  }
  let added = 0;
  for (const c of local.values()) {
    if (!c.progs.length) continue;
    const keys = [...c.names].map(key).filter(Boolean);
    const clash = keys.map(k => byKey.get(k)).find(Boolean);
    if (clash) {
      const old = channels.get(clash);
      if (old.progs.length >= c.progs.length) { keys.forEach(k => byKey.has(k) || byKey.set(k, clash)); c.names.forEach(x => old.names.add(x)); continue; }
      channels.delete(clash);
      for (const [k, v] of byKey) if (v === clash) byKey.delete(k);
      c.names = new Set([...old.names, ...c.names]);
    }
    let id = c.id;
    while (channels.has(id)) id += '_';
    c.id = id;
    channels.set(id, c);
    [...c.names].map(key).filter(Boolean).forEach(k => byKey.has(k) || byKey.set(k, id));
    added++;
  }
  report.push(`${url}: ${local.size} kanal, ${n} program, ${added} kanal eklendi`);
}

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const fmt = ms => { const d = new Date(ms); const p = n => String(n).padStart(2, '0'); return `${d.getUTCFullYear()}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())} +0000`; };
const parts = ['<?xml version="1.0" encoding="UTF-8"?>\n<tv generator-info-name="GOKTURKSS EPG">\n'];
const list = [...channels.values()].sort((a, b) => a.id.localeCompare(b.id));
for (const c of list) {
  parts.push(`<channel id="${esc(c.id)}">${[...c.names].map(n => `<display-name>${esc(n)}</display-name>`).join('')}${c.icon ? `<icon src="${esc(c.icon)}"/>` : ''}</channel>\n`);
}
let total = 0;
for (const c of list) {
  c.progs.sort((a, b) => a.start - b.start);
  let last = 0;
  for (const p of c.progs) {
    if (p.start < last) continue; // overlap from a second source
    last = p.stop;
    parts.push(`<programme start="${fmt(p.start)}" stop="${fmt(p.stop)}" channel="${esc(c.id)}">${p.body}</programme>\n`);
    total++;
  }
}
parts.push('</tv>\n');
const index = { generated: new Date(now).toISOString(), channels: list.length, programmes: total, keys: Object.fromEntries([...byKey].sort()), names: Object.fromEntries(list.map(c => [c.id, [...c.names]])) };

mkdirSync(out, { recursive: true });
writeFileSync(join(out, 'tr.xml.gz'), gzipSync(Buffer.from(parts.join(''), 'utf8'), { level: 9 }));
writeFileSync(join(out, 'index.json'), JSON.stringify(index));
writeFileSync(join(out, 'README.md'), `# GÖKTÜRKSS EPG\n\nOtomatik üretilir (${index.generated}). ${list.length} kanal, ${total} program.\n\n` + report.map(r => `- ${r}`).join('\n') + '\n');
console.log(report.join('\n'));
console.log(`Toplam: ${list.length} kanal, ${total} program → ${out}`);
if (!list.length) process.exit(1);
