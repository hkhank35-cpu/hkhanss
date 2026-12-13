// Veri katmanı: ESPN (futbol, NBA, F1, tenis), EuroLeague ve RSS. Hepsini tek maç biçimine indirger.
import { LIG } from './ligler.js';
import { ad, kisaAd, ASAMA, gunKey, norm } from './tr.js';

const S = 'https://site.api.espn.com/apis/site/v2/sports/', S2 = 'https://site.api.espn.com/apis/v2/sports/', W = 'https://site.web.api.espn.com/apis/common/v3/';
const ELA = { Real: 'Real Madrid', Crvena: 'Kızılyıldız', Barca: 'Barcelona', Virtus: 'Virtus Bologna', Hapoel: 'Hapoel Tel Aviv', Maccabi: 'Maccabi Tel Aviv', Paris: 'Paris Basketball', Bayern: 'Bayern Münih', Milan: 'Olimpia Milano' }, elAd = x => ELA[x] || ad(x);
const EL = 'https://feeds.incrowdsports.com/provider/euroleague-feeds/';
export const LIGLER = Object.entries(LIG).map(([id, l]) => ({ id, ...l }));
export const SLUG = Object.fromEntries(LIGLER.map(l => [l.s, l]));
export const yerel = () => !!window.Capacitor?.isNativePlatform?.();
export const eklenti = (p, m, o = {}) => window.Capacitor.nativePromise(p, m, o);

const bellek = new Map(), ucan = new Map();
const coz = (b, k) => new TextDecoder(k === true ? 'utf-8' : k).decode(b);
async function ag(url, metin) {
  const c = new AbortController(), z = setTimeout(() => c.abort(), 15000);
  try {
    const r = await fetch(url, { signal: c.signal });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    return metin ? coz(await r.arrayBuffer(), metin) : await r.json();
  } finally { clearTimeout(z); }
}
// CORS izni vermeyen kaynaklar telefonda yerel HTTP ile alınır
async function agYerel(url, metin) {
  if (!yerel()) return ag(url, metin);
  const r = await eklenti('CapacitorHttp', 'request', { url, method: 'GET', headers: { 'User-Agent': 'Mozilla/5.0' }, responseType: metin ? 'arraybuffer' : 'json', connectTimeout: 12000, readTimeout: 15000 });
  if (r.status >= 400) throw new Error('HTTP ' + r.status);
  if (metin) return /[<{]/.test(String(r.data).slice(0, 400)) ? String(r.data) : coz(Uint8Array.from(atob(r.data), c => c.charCodeAt(0)), metin);
  return typeof r.data === 'string' ? JSON.parse(r.data) : r.data;
}
/** sn saniye boyunca bellekten verir; ağ hatasında varsa eski veriyi döndürür */
export function al(url, sn = 60, { metin = false, dis = false } = {}) {
  const b = bellek.get(url);
  if (b && Date.now() - b.t < sn * 1000) return Promise.resolve(b.v);
  if (ucan.has(url)) return ucan.get(url);
  const p = (dis ? agYerel(url, metin) : ag(url, metin).catch(x => { if (!yerel()) throw x; return agYerel(url, metin); })).then(v => {
    bellek.set(url, { v, t: Date.now() });
    if (bellek.size > 90) bellek.delete(bellek.keys().next().value);
    return v;
  }, e => { if (b) return b.v; throw e; }).finally(() => ucan.delete(url));
  ucan.set(url, p);
  return p;
}
export const kucuk = (u, w = 72) => !u ? '' : u.includes('a.espncdn.com/i/') ? `https://a.espncdn.com/combiner/i?img=${u.split('espncdn.com')[1]}&w=${w}&h=${w}` : u;
export const bayrak = f => f ? kucuk(`https://a.espncdn.com/i/teamlogos/countries/500/${f}.png`, 48) : '';
const ligOz = l => ({ id: l.id, s: l.s, n: l.n, u: l.u, f: l.f, o: l.o });

// ---------------------------------------------------------------- Maç
const DUR = { STATUS_HALFTIME: 'Devre', STATUS_END_OF_REGULATION: '90 bitti', STATUS_END_OF_EXTRATIME: '120 bitti', STATUS_SHOOTOUT: 'Penaltılar', STATUS_POSTPONED: 'Ertelendi', STATUS_CANCELED: 'İptal', STATUS_ABANDONED: 'Yarıda kaldı', STATUS_SUSPENDED: 'Durdu', STATUS_DELAYED: 'Gecikti', STATUS_FINAL_AET: 'Uzatma', STATUS_FINAL_PEN: 'Penaltı', STATUS_FORFEIT: 'Hükmen' };
function durum(s, sp) {
  const n = s?.type?.name || '', st = s?.type?.state || 'pre';
  let y = DUR[n] || '';
  if (sp === 'basket' && st === 'in') y = n === 'STATUS_HALFTIME' ? 'Devre' : n === 'STATUS_END_PERIOD' ? `${s.period}. çeyrek sonu` : `${s.period > 4 ? 'Uzatma' : s.period + '.Ç'} ${s.displayClock || ''}`;
  else if (!y && st === 'in') y = (s.displayClock || '').replace(/'\+(\d+)'?/, "+$1'");
  else if (!y && st === 'post') y = 'MS';
  return { st, y, dk: s?.clock || 0, iptal: /POSTPONED|CANCEL|ABANDON|SUSPEND/.test(n) };
}
const skor = s => s == null ? null : typeof s === 'object' ? (s.displayValue ?? null) : s;
function taraf(c) {
  const t = c?.team || {};
  return { id: String(t.id || c?.id || ''), n: kisaAd(t.shortDisplayName, t.displayName || t.name), tam: ad(t.displayName || t.name), k: t.abbreviation || '', logo: t.logo || t.logos?.[0]?.href || '', s: skor(c?.score), pen: c?.shootoutScore ?? null, kaz: !!c?.winner, form: c?.form || c?.team?.form || '', kk: 0, q: (c?.linescores || []).map(l => l.displayValue ?? l.value) };
}
export function mac(e, lg, sp = 'futbol') {
  const c = e.competitions?.[0] || e, cs = c.competitors || [];
  const h = taraf(cs.find(x => x.homeAway === 'home') || cs[0]), a = taraf(cs.find(x => x.homeAway === 'away') || cs[1]);
  const lid = lg?.id || e.league?.id || (e.uid || '').match(/l:(\d+)/)?.[1] || '', L = LIG[lid];
  const lig = lg || (L ? ligOz({ id: lid, ...L }) : { id: lid, s: e.league?.slug || 'all', n: e.league?.name || c.altGameNote?.split(',')[0] || 'Diğer', u: '', f: '', o: 999 });
  const d = durum(c.status || e.status, sp), not = c.altGameNote?.includes(',') ? ASAMA(c.altGameNote.split(',').slice(1).join(',').trim()) : '';
  if (d.st === 'pre') h.s = a.s = null;
  const ol = (c.details || []).filter(x => !x.shootout && (x.scoringPlay || x.redCard)).map(x => ({ t: x.redCard ? 'kirmizi' : x.ownGoal ? 'kk' : 'gol', pen: x.penaltyKick, dk: x.clock?.displayValue, ev: String(x.team?.id) === h.id, kim: x.athletesInvolved?.[0]?.shortName || x.athletesInvolved?.[0]?.displayName || '' }));
  h.kk = ol.filter(x => x.t === 'kirmizi' && x.ev).length;
  a.kk = ol.filter(x => x.t === 'kirmizi' && !x.ev).length;
  return { id: String(e.id), sp, lig, t: e.date || c.date, saatYok: e.timeValid === false, ...d, h, a, ol, not, yer: c.venue?.fullName || '' };
}
const ekle = (d, n) => { d = new Date(d); d.setDate(d.getDate() + n); return d; };

// ESPN günü ABD doğu saatine göredir: yerel gün iki ESPN gününe yayılır
export async function gunFutbol(gun, taze = 20) {
  const k = gunKey(gun), bugun = k === gunKey(new Date()), u = d => `${S}soccer/all/scoreboard?dates=${gunKey(d)}&limit=500`, sn = bugun ? taze : 300;
  const r = await Promise.allSettled([al(u(ekle(gun, -1)), bugun && new Date().getHours() >= 10 ? 600 : sn), al(u(gun), sn)]);
  if (r.every(x => x.status === 'rejected')) throw r[1].reason;
  const g = new Map();
  for (const x of r) for (const e of x.value?.events || []) { const m = mac(e); if (gunKey(m.t) === k) g.set(m.id, m); }
  return [...g.values()];
}
export async function ligMaclari(slug, ay, sn = 120) {
  const j = await al(`${S}soccer/${slug}/scoreboard?dates=${ay}&limit=400`, sn), l = SLUG[slug];
  return (j.events || []).map(e => mac(e, l && ligOz(l)));
}
export const ozet = (id, slug = 'all', sn = 12) => al(`${S}soccer/${slug}/summary?event=${id}`, sn);

export const tabloSatir = es => (es || []).map(e => {
  const v = n => e.stats?.find(s => s.name === n)?.displayValue ?? '0', t = typeof e.team === 'string' ? { id: e.id, displayName: e.team, logo: e.logo?.[0]?.href } : e.team || {};
  return { id: String(t.id), n: kisaAd(t.shortDisplayName, t.displayName), logo: t.logos?.[0]?.href || t.logo || '', sira: +v('rank') || 0, o: v('gamesPlayed'), g: v('wins'), b: v('ties'), m: v('losses'), a: v('pointsFor'), y: v('pointsAgainst'), av: v('pointDifferential'), p: v('points'), not: e.note?.description || '', renk: e.note?.color || '' };
}).sort((a, b) => a.sira - b.sira);
export async function puan(slug) {
  const j = await al(`${S2}soccer/${slug}/standings`, 120), g = j.children?.length ? j.children : j.standings ? [j] : [];
  return g.map(x => ({ n: ASAMA(x.name), r: tabloSatir(x.standings?.entries) })).filter(x => x.r.length);
}
export async function krallik(slug) {
  const j = await al(`${S}soccer/${slug}/statistics`, 900);
  const f = n => ((j.stats || []).find(s => s.name === n)?.leaders || []).map(l => {
    const t = l.athlete.team || {};
    return { id: l.athlete.id, n: l.athlete.displayName, t: kisaAd(t.shortDisplayName, t.displayName || t.name), logo: t.logos?.[0]?.href || (t.id ? `https://a.espncdn.com/i/teamlogos/soccer/500/${t.id}.png` : ''), v: l.value, mac: l.shortDisplayValue?.match(/M: (\d+)/)?.[1] };
  });
  return { gol: f('goalsLeaders'), asist: f('assistsLeaders') };
}
export async function takimlar(slug) {
  const j = await al(`${S}soccer/${slug}/teams`, 86400);
  return j.sports[0].leagues[0].teams.map(({ team: t }) => ({ id: String(t.id), n: kisaAd(t.shortDisplayName, t.displayName), logo: t.logos?.[0]?.href || '', s: slug }));
}
export async function takimFikstur(id, sn = 600) {
  const u = `${S}soccer/all/teams/${id}/schedule`, [x, y] = await Promise.allSettled([al(u, sn), al(u + '?fixture=true', sn)]);
  if (x.status === 'rejected' && y.status === 'rejected') throw x.reason;
  const g = new Map();
  for (const r of [x, y]) for (const e of r.value?.events || []) g.set(String(e.id), mac(e));
  return { l: [...g.values()].sort((a, b) => new Date(a.t) - new Date(b.t)), t: x.value?.team || y.value?.team || {} };
}
export async function kadro(id, slug) {
  const j = await al(`${S}soccer/${slug}/teams/${id}/roster`, 3600);
  const v = (a, n) => { for (const c of a.statistics?.splits?.categories || []) { const s = c.stats.find(s => s.name === n); if (s) return +s.value || 0; } return 0; };
  return (j.athletes || []).map(a => ({ id: a.id, n: a.displayName, kisa: a.shortName, no: a.jersey || '', mv: a.position?.abbreviation || '', yas: a.age, ulke: ad(a.citizenship), flag: a.flag?.href, gol: v(a, 'totalGoals'), asist: v(a, 'goalAssists'), mac: v(a, 'appearances') }));
}
export async function oyuncu(id, slug) {
  const u = `${W}sports/soccer/${slug}/athletes/${id}`, [a, o, b] = await Promise.allSettled([al(u, 3600), al(u + '/overview', 900), al(u + '/bio', 86400)]);
  if (a.status === 'rejected') throw a.reason;
  return { a: a.value.athlete, o: o.value || {}, b: b.value || {} };
}
export async function ara(q) {
  const n = norm(q), j = await al(`${W}search?query=${encodeURIComponent(n)}&type=team,player&sport=soccer&limit=24`, 600), i = j.items || [];
  return {
    lig: LIGLER.filter(l => norm(`${l.n} ${l.u} ${l.s}`).includes(n)).sort((a, b) => a.o - b.o).slice(0, 8),
    takim: i.filter(x => x.type === 'team').map(x => ({ id: String(x.id), n: ad(x.displayName), logo: x.logos?.[0]?.href || '', s: x.defaultLeagueSlug || x.league || 'all' })),
    oyuncu: i.filter(x => x.type === 'player').map(x => ({ id: x.id, n: x.displayName, s: x.defaultLeagueSlug || x.league || 'all', t: ad(x.teamRelationships?.[0]?.displayName) })),
  };
}

// ---------------------------------------------------------------- Basketbol
export const BLIG = { E: { id: 'E', s: 'E', n: 'EuroLeague', u: 'Avrupa', f: '', o: 1 }, U: { id: 'U', s: 'U', n: 'EuroCup', u: 'Avrupa', f: '', o: 2 }, nba: { id: 'nba', s: 'nba', n: 'NBA', u: 'ABD', f: 'usa', o: 3 } };
const sezon = k => { const d = new Date(); return k + (d.getMonth() >= 7 ? d.getFullYear() : d.getFullYear() - 1); };
function elMac(g, k) {
  const t = x => ({ id: k + x.code, n: elAd(x.editorialName?.length > 3 ? x.editorialName : x.abbreviatedName || x.name), tam: ad(x.name), k: x.tla, logo: x.imageUrls?.crest || '', s: x.score, pen: null, kaz: false, form: '', kk: 0, q: Object.values(x.quarters || {}).filter(v => v != null) });
  const h = t(g.home), a = t(g.away), st = g.status === 'result' ? 'post' : g.status !== 'confirmed' && (g.quarter || /live|play|progress/i.test(g.status)) ? 'in' : 'pre';
  if (st === 'pre') { h.s = a.s = null; h.q = []; a.q = []; }
  if (st === 'post') { h.kaz = +h.s > +a.s; a.kaz = !h.kaz; }
  return { id: `${k}-${g.code}`, sp: 'basket', lig: BLIG[k], t: g.date, st, y: st === 'post' ? 'MS' : st === 'in' ? `${g.quarter || ''}.Ç ${g.remainingTime || ''}`.trim() : '', h, a, ol: [], not: g.round?.round ? `${g.round.round}. hafta` : '', yer: g.venue?.name || '' };
}
export async function elSezon(k, sn = 600) {
  const j = await al(`${EL}v2/competitions/${k}/seasons/${sezon(k)}/games?limit=400`, sn, { dis: true });
  return (j.data || []).map(g => elMac(g, k));
}
export async function gunBasket(gun) {
  const k = gunKey(gun), bugun = k === gunKey(new Date()), u = d => `${S}basketball/nba/scoreboard?dates=${gunKey(d)}`;
  const r = await Promise.allSettled([elSezon('E', bugun ? 45 : 600), elSezon('U', bugun ? 45 : 600), ...[-1, 0].map(n => al(u(ekle(gun, n)), bugun ? 25 : 300).then(j => (j.events || []).map(e => mac(e, BLIG.nba, 'basket'))))]);
  if (r.every(x => x.status === 'rejected')) throw r[0].reason;
  const g = new Map();
  for (const m of r.flatMap(x => x.value || [])) if (gunKey(m.t) === k) g.set(m.id, m);
  return [...g.values()];
}
export async function basketDetay(id) {
  if (!/^[EU]-/.test(id)) {
    const j = await al(`${S}basketball/nba/summary?event=${id}`, 15), c = j.header.competitions[0], m = mac({ id, date: c.date, competitions: [c] }, BLIG.nba, 'basket');
    m.yer = j.gameInfo?.venue?.fullName || '';
    const oy = i => { const s = (j.boxscore?.players || []).find(t => String(t.team.id) === i)?.statistics?.[0]; if (!s) return []; const ix = n => s.names.indexOf(n); return s.athletes.filter(a => a.stats?.length).map(a => ({ n: a.athlete.shortName, dk: a.stats[ix('MIN')], s: a.stats[ix('PTS')], r: a.stats[ix('REB')], a: a.stats[ix('AST')] })).sort((x, y) => y.s - x.s); };
    const tk = i => Object.fromEntries(((j.boxscore?.teams || []).find(t => String(t.team.id) === i)?.statistics || []).map(s => [s.name, s.displayValue])), H = tk(m.h.id), A = tk(m.a.id);
    const ist = [['Saha içi', 'fieldGoalsMade-fieldGoalsAttempted'], ['Üç sayı', 'threePointFieldGoalsMade-threePointFieldGoalsAttempted'], ['Serbest atış', 'freeThrowsMade-freeThrowsAttempted'], ['Ribaunt', 'totalRebounds'], ['Asist', 'assists'], ['Top çalma', 'steals'], ['Blok', 'blocks'], ['Top kaybı', 'turnovers']].filter(([, k]) => H[k] != null).map(([n, k]) => [n, H[k].replace('-', '/'), A[k].replace('-', '/')]);
    return { m, h: oy(m.h.id), a: oy(m.a.id), ist: m.st === 'pre' ? [] : ist };
  }
  const [k, kod] = id.split('-'), y = `${EL}v2/competitions/${k}/seasons/${sezon(k)}/games/${kod}`, m = elMac((await al(y, 20, { dis: true })).data, k);
  const s = m.st === 'pre' ? null : await al(y + '/stats', 20, { dis: true }).catch(() => null);
  const isim = n => { const [a, b] = n.split(','), f = x => (x || '').trim().toLowerCase().replace(/(^|[\s'-])\p{L}/gu, c => c.toUpperCase()); return (b ? f(b)[0] + '. ' : '') + f(a); };
  const L = t => (t?.players || []).filter(p => p.stats?.timePlayed > 0).map(p => ({ n: isim(p.player.person.name), dk: Math.round(p.stats.timePlayed / 60), s: p.stats.points, r: p.stats.totalRebounds, a: p.stats.assistances })).sort((a, b) => b.s - a.s);
  const H = s?.local?.total, A = s?.road?.total, o = (t, x) => `${t['fieldGoalsMade' + x]}/${t['fieldGoalsAttempted' + x]}`;
  return { m, h: L(s?.local), a: L(s?.road), ist: H && A ? [['İki sayı', o(H, 2), o(A, 2)], ['Üç sayı', o(H, 3), o(A, 3)], ['Serbest atış', `${H.freeThrowsMade}/${H.freeThrowsAttempted}`, `${A.freeThrowsMade}/${A.freeThrowsAttempted}`], ['Ribaunt', H.totalRebounds, A.totalRebounds], ['Asist', H.assistances, A.assistances], ['Top çalma', H.steals, A.steals], ['Blok', H.blocksFavour, A.blocksFavour], ['Top kaybı', H.turnovers, A.turnovers]] : [] };
}
export async function basketPuan(k) {
  if (k === 'nba') {
    const j = await al(`${S2}basketball/nba/standings`, 600);
    return j.children.map(c => ({ n: /East/.test(c.name) ? 'Doğu Konferansı' : 'Batı Konferansı', r: c.standings.entries.map(e => { const v = n => e.stats.find(s => s.name === n)?.displayValue; return { id: String(e.team.id), n: e.team.shortDisplayName, logo: e.team.logos?.[0]?.href, sira: +v('playoffSeed'), o: +v('wins') + +v('losses'), g: v('wins'), m: v('losses'), av: v('pointDifferential'), p: '%' + Math.round(+v('winPercent') * 100) }; }).sort((a, b) => a.sira - b.sira) }));
  }
  const ms = (await elSezon(k)).filter(m => m.st === 'post'), hafta = Math.max(1, ...ms.map(m => parseInt(m.not) || 1));
  const j = await al(`${EL}v3/competitions/${k}/seasons/${sezon(k)}/rounds/${hafta}/basicstandings`, 600, { dis: true }), t = new Map();
  for (const g of Array.isArray(j) ? j : j.data || [j]) for (const x of g.teams || []) {
    const n = /Group ([A-Z])$/.exec(x.groupName)?.[1], G = n ? `${n} Grubu` : 'Normal sezon';
    if (!t.has(G)) t.set(G, []);
    t.get(G).push({ id: k + x.club.code, n: elAd(x.club.editorialName || x.club.abbreviatedName), logo: x.club.images?.crest, sira: x.position, o: x.gamesPlayed, g: x.gamesWon, m: x.gamesLost, av: x.pointsDifference, p: '%' + Math.round(parseFloat(x.winPercentage)) });
  }
  return [...t].map(([n, r]) => ({ n, r })).sort((a, b) => a.n.localeCompare(b.n));
}

// ---------------------------------------------------------------- Formula 1 ve tenis
const OT = { FP1: '1. antrenman', FP2: '2. antrenman', FP3: '3. antrenman', Qual: 'Sıralama turları', SS: 'Sprint sıralaması', SQ: 'Sprint sıralaması', SR: 'Sprint', Sprint: 'Sprint', Race: 'Yarış' };
const gp = n => (n || '').replace(/ Grand Prix$/, ' GP');
export async function f1() {
  const [a, b] = await Promise.all([al(`${S}racing/f1/scoreboard`, 30), al(`${S2}racing/f1/standings`, 1800).catch(() => null)]), ev = a.events?.[0];
  const R = c => (c?.standings?.entries || []).map(e => { const v = n => e.stats.find(s => s.name === n); return { n: e.athlete?.displayName || e.team?.displayName, f: e.athlete?.flag?.href || '', p: (v('championshipPts') || v('points'))?.displayValue, sira: +v('rank')?.value || 0 }; }).sort((x, y) => x.sira - y.sira);
  return {
    ad: gp(ev?.name), pilot: R(b?.children?.[0]), takim: R(b?.children?.[1]),
    otur: (ev?.competitions || []).map(c => ({ n: OT[c.type.abbreviation] || c.type.abbreviation, t: c.date, st: c.status.type.state, r: (c.competitors || []).slice().sort((x, y) => x.order - y.order).map(x => ({ sira: x.order, n: x.athlete?.displayName, f: x.athlete?.flag?.href })) })),
    takvim: (a.leagues?.[0]?.calendar || []).map(c => ({ n: gp(c.label), t: c.startDate, s: c.endDate })),
  };
}
export async function tenis(gun) {
  const k = gunKey(gun), r = await Promise.allSettled(['atp', 'wta'].map(t => al(`${S}tennis/${t}/scoreboard?dates=${k}`, 30))), g = new Map();
  if (r.every(x => x.status === 'rejected')) throw r[0].reason;
  r.forEach((x, i) => {
    for (const e of x.value?.events || []) for (const gr of e.groupings || []) for (const c of gr.competitions || []) {
      if (gunKey(c.date) !== k || g.has(c.id)) continue;
      const p = c.competitors.map(q => ({ n: q.athlete?.shortName || q.athlete?.displayName || q.roster?.shortDisplayName || 'Belli değil', f: q.athlete?.flag?.href, kaz: q.winner, o: q.order, set: (q.linescores || []).map(l => ({ v: l.value, tb: l.tiebreak, k: l.winner })) })).sort((a, b) => a.o - b.o);
      const st = c.status.type.state;
      if (p.length === 2) g.set(c.id, { id: c.id, t: c.date, st, y: st === 'post' ? 'Bitti' : st === 'in' ? `${c.status.period}. set` : '', p, tur: e.name, kat: /double/.test(gr.grouping?.slug) ? 'çiftler' : 'tekler', dev: ['ATP', 'WTA'][i] });
    }
  });
  return [...g.values()].sort((a, b) => new Date(a.t) - new Date(b.t));
}

// ---------------------------------------------------------------- Haberler: yayıncıların herkese açık RSS akışları
const RSS = [['Hürriyet', 'https://www.hurriyet.com.tr/rss/spor'], ['Anadolu Ajansı', 'https://www.aa.com.tr/tr/rss/default?cat=spor'], ['CNN Türk', 'https://www.cnnturk.com/feed/rss/spor/news'], ['TRT Haber', 'https://www.trthaber.com/spor_articles.rss'], ['NTV Spor', 'https://www.ntvspor.net/rss/kategori/futbol']];
const temiz = s => (new DOMParser().parseFromString(s || '', 'text/html').body.textContent || '').replace(/\s+/g, ' ').trim();
export async function haberler() {
  const r = await Promise.allSettled(RSS.map(([, u]) => al(u, 300, { metin: true, dis: true }))), out = [], gor = new Set();
  r.forEach((x, i) => {
    if (!x.value) return;
    const d = new DOMParser().parseFromString(x.value, 'text/xml');
    for (const n of [...d.querySelectorAll('item,entry')].slice(0, 40)) {
      const c = [...n.children], g = s => c.find(e => e.localName === s), b = temiz(g('title')?.textContent), link = g('link')?.textContent.trim() || g('link')?.getAttribute('href');
      if (!b || !/^https?:/.test(link || '') || gor.has(norm(b))) continue;
      gor.add(norm(b));
      const ham = g('description')?.textContent || g('summary')?.textContent || g('content')?.textContent || '';
      let img = g('thumbnail')?.getAttribute('url') || c.find(e => e.localName === 'content' && e.getAttribute('url'))?.getAttribute('url') || g('enclosure')?.getAttribute('url') || g('image')?.textContent.trim() || ham.match(/<img[^>]+src="([^"]+)/)?.[1] || '';
      if (!/^https:/.test(img)) img = '';
      const t = +new Date((g('pubDate') || g('published') || g('updated'))?.textContent.replace(/ Z$/, ' GMT') || 0);
      if (!t || Date.now() - t > 5 * 864e5) continue;
      out.push({ b, o: temiz(ham).slice(0, 180), link, img, t, k: RSS[i][0] });
    }
  });
  if (!out.length) throw new Error('haber yok');
  return out.sort((a, b) => b.t - a.t);
}
export const guncelleme = () => al('https://raw.githubusercontent.com/hkhank35-cpu/hkhanss/tribuncep/update.json', 3600);
