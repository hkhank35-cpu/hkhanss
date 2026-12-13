// Türkiye kaynakları: TFF (1., 2., 3. Lig ve Kadınlar Süper Ligi) ile resmî iddaa bülteni (oran, canlı skor, ESPN'de olmayan ligler)
import { al, SLUG, LIGLER } from './api.js';
import { gunKey, norm } from './tr.js';

const TFF = 'https://www.tff.org/default.aspx?pageID=', IDD = 'https://sportsbookv2.iddaa.com/sportsbook/';
for (const [s, n, sayfa, o] of [['tff.1', '1. Lig', 142, .1], ['tff.2', '2. Lig', 976, .2], ['tff.3', '3. Lig', 971, .3], ['tff.k1', 'Kadınlar Süper Ligi', 1000, .4]]) {
  const l = { id: s, s, n, u: 'Türkiye', f: 'tur', o, p: 1, tff: sayfa };
  LIGLER.push(l); SLUG[s] = l;
}

// ---------------------------------------------------------------- TFF
const baslik = s => s.toLocaleLowerCase('tr').replace(/(^|[\s.\-/(])(\p{L})/gu, (x, a, b) => a + b.toLocaleUpperCase('tr'));
// TFF adları büyük harfle yazar; yabancı adlarda I harfi "ı" değil "i" olur
const kisi = s => /I/.test(s) && !/[ÇĞİÖŞÜ]/.test(s) && (s.trim().split(/\s+/).length > 2 || /[QWX]|TH|PH|CH|CK|OU|IO|IA|IE|EI|AI|IU|LL|SS|TIS\b/.test(s)) ? s.toLowerCase().replace(/(^|[\s.\-'])([a-z])/g, (x, a, b) => a + b.toUpperCase()) : baslik(s);
const OZEL = [[/DEMİRSPOR/, 'Adana Demirspor'], [/ANKARAGÜCÜ/, 'Ankaragücü'], [/1461 TRABZON/, '1461 Trabzon'], [/KAHRAMANMARAŞ İSTİKLAL/, 'İstiklalspor'], [/ADANA 01/, 'Adana 01 FK'], [/KARAGÜMRÜK/, 'Karagümrük'], [/KEÇİÖRENGÜCÜ/, 'Keçiörengücü'], [/SARIYER/, 'Sarıyer'], [/MARDİN 1969/, 'Mardin 1969'], [/MANİSA FUTBOL/, 'Manisa FK'], [/FENERBAHÇE/, 'Fenerbahçe'], [/GALATASARAY/, 'Galatasaray'], [/BEŞİKTAŞ/, 'Beşiktaş'], [/ÜNYE KADIN/, 'Ünye Kadın'], [/IĞDIR/, 'Iğdır FK'], [/VAN SPOR|VANSPOR/, 'Vanspor'], [/BANDIRMA/, 'Bandırmaspor'], [/BATMAN PETROL/, 'Batman Petrolspor'], [/FOMGET/, 'Fomget']];
export function kulupAd(s) {
  s = s.replace(/&#(\d+);/g, (x, n) => String.fromCharCode(n)).replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();
  for (const [r, n] of OZEL) if (r.test(s)) return n;
  s = s.replace(/\s*(A\.?Ş\.?|SPORTİF.*|SPOR FAALİYETLERİ.*)$/g, '').replace(/ (FUTBOL|SPOR) KULÜBÜ$/, ' SK').replace(/ FUTBOL KULÜBÜ/, ' FK');
  const p = s.match(/(?:^|\s)(\d{4}\s)?(\S{3,}SPOR)(?=\s|$)/);
  if (p) return (p[1] || '') + baslik(p[2]);
  return baslik(s).replace(/\b(Fk|Sk|Fc)\b/g, x => x.toUpperCase());
}
const sayfaAl = (u, sn) => al(TFF + u, sn, { metin: 'windows-1254', dis: true }).then(t => t.replace(/<(script|style)[\s\S]*?<\/\1>/g, ''));
const ciplak = s => (s || '').replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&#(\d+);/g, (x, n) => String.fromCharCode(n)).replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();
const taraf = (id, n, s) => ({ id: 't' + id, n: kulupAd(n), tam: kulupAd(n), k: '', logo: '', s, pen: null, kaz: false, form: '', kk: 0, q: [] });
function tffMac(slug, id, hid, hn, hs, aid, an, as, t, saatYok) {
  const l = SLUG[slug], bitti = hs !== '' && as !== '' && hs != null, h = taraf(hid, hn, bitti ? hs : null), a = taraf(aid, an, bitti ? as : null);
  if (bitti) { h.kaz = +hs > +as; a.kaz = +as > +hs; }
  // Skor girilmemiş ama saati geçmiş maç: sonuç henüz açıklanmadı
  const gecti = !bitti && !saatYok && Date.now() > t + 125 * 6e4;
  return { id: 't' + id, sp: 'futbol', lig: { id: l.id, s: slug, n: l.n, u: l.u, f: l.f, o: l.o }, t: new Date(t).toISOString(), saatYok, st: bitti || gecti ? 'post' : 'pre', y: bitti ? 'MS' : gecti ? 'Sonuç bekleniyor' : '', dk: 0, iptal: false, h, a, ol: [], not: '', yer: '' };
}
function haftaCoz(slug, t) {
  const r = /lblTarih">([^<]*)[\s\S]*?lblSaat">([^<]*)[\s\S]*?kulupID=(\d+)[\s\S]*?<span[^>]*>([^<]*)[\s\S]*?macId=(\d+)[\s\S]*?<span[^>]*>([^<]*)<\/span>\s*-\s*<span[^>]*>([^<]*)[\s\S]*?kulupID=(\d+)[\s\S]*?<span[^>]*>([^<]*)/g;
  return [...t.matchAll(r)].map(m => { const [g, a, y] = m[1].trim().split('.').map(Number), [s, d] = (m[2].trim() || '12:00').split(':').map(Number); return tffMac(slug, m[5], m[3], m[4], m[6].trim(), m[8], m[9], m[7].trim(), Date.UTC(y, a - 1, g, s - 3, d), !m[2].trim()); });
}
/** Lig sayfası: gruplara göre puan durumu ve haftalık fikstür */
export async function tffLig(slug) {
  const L = SLUG[slug], ilk = await sayfaAl(L.tff, 180), gr = [...new Map([...ilk.matchAll(/grupID=(\d+)#grp">\s*([^<]*)/g)].map(x => [x[1], x[2].trim()]))];
  const sf = gr.length ? await Promise.all(gr.map(([id]) => sayfaAl(`${L.tff}&grupID=${id}`, 180))) : [ilk];
  return sf.map((t, i) => {
    const r = [...t.matchAll(/kulupID=(\d+)">(\d+)\.([^<]*)<\/a><\/b><\/td>([\s\S]*?)<\/tr>/g)].map(m => { const v = [...m[4].matchAll(/<span[^>]*>([^<]*)<\/span>/g)].map(x => x[1].trim()); return { id: 't' + m[1], n: kulupAd(m[3]), logo: '', sira: +m[2], o: v[0], g: v[1], b: v[2], m: v[3], a: v[4], y: v[5], av: +v[6] > 0 ? '+' + v[6] : v[6], p: v[7], not: '', renk: '' }; });
    const parca = t.split(/>\s*(\d+)\.\s*Hafta\s*</), hafta = [];
    for (let k = 1; k < parca.length; k += 2) {
      const l = [...parca[k + 1].matchAll(/kulupId=(\d+)">([^<]*)<\/a>[\s\S]*?macId=(\d+)">\s*([^<]*?)\s*-\s*([^<]*?)\s*<\/a>[\s\S]*?kulupId=(\d+)">([^<]*)/g)].map(m => ({ id: 't' + m[3], h: kulupAd(m[2]), a: kulupAd(m[7]), hid: 't' + m[1], aid: 't' + m[6], s: m[4] !== '' && m[5] !== '' ? [m[4], m[5]] : null }));
      if (l.length) hafta.push({ no: +parca[k], l });
    }
    return { n: gr[i]?.[1] ? (/^\d+$/.test(gr[i][1]) ? `${+gr[i][1]}. Grup` : `${baslik(gr[i][1])} Grup`) : '', r, hafta };
  });
}
export const tffHafta = slug => sayfaAl(SLUG[slug].tff, 120).then(t => haftaCoz(slug, t));
/** Maç sayfası: kadro, gol, kart, değişiklik, hakem */
export async function tffMacDetay(id) {
  const t = await sayfaAl('29&macId=' + id.slice(1), 60), g = {};
  for (const m of t.matchAll(/<(span|a)[^>]*id="[^"]*MPane_m_29_\d+_ctnr_m_29_\d+_([^"]*)"[^>]*>([\s\S]*?)<\/\1>/g)) g[m[2]] = ciplak(m[3]);
  const B = 'MacBilgiDisplay1_dtMacBilgisi_', liste = (k, ad, ek) => Object.keys(g).filter(x => x.startsWith(k) && x.endsWith(ad)).map(x => [g[x], ek ? g[x.slice(0, -ad.length) + ek] : '']), dk = s => ((s || '').match(/(\d+(?:\+\d+)?)\.?\s*dk/)?.[1] || '') + "'";
  const org = g[B + 'lblOrganizasyonAdi'] || '', slug = /Kadın/i.test(org) ? 'tff.k1' : /1\. Lig/.test(org) ? 'tff.1' : /2\. Lig/.test(org) ? 'tff.2' : /3\. Lig/.test(org) ? 'tff.3' : '';
  const [tr, st] = (g[B + 'lblTarih'] || '').split(' - '), [gg, aa, yy] = (tr || '').split('.').map(Number), [s, d] = (st || '12:00').split(':').map(Number);
  const tk = n => { const K = `grdTakim${n}_`; return { ilk: liste(K + 'rptKadrolar', 'lnkOyuncu', 'formaNo').map(([a, no]) => ({ n: kisi(a), no: no.replace('.', '') })), ye: liste(K + 'rptYedekler', 'lnkOyuncu', 'formaNo').map(([a, no]) => ({ n: kisi(a), no: no.replace('.', '') })), td: baslik(liste(K + 'rptTeknikKadro', 'lnkTeknikSorumlu')[0]?.[0] || ''),
    gol: liste(K + 'rptGoller', 'lblGol').map(([x]) => ({ kim: kisi(x.split(',')[0]), dk: dk(x), tip: x.match(/\((\w)\)/)?.[1] })), kart: liste(K + 'rptKartlar', 'lblKart', 'd').map(([x, y]) => ({ kim: kisi(x), dk: dk(y) })), cik: liste(K + 'rptCikanlar', 'lblCikan', 'oc').map(([x, y]) => ({ kim: kisi(x), dk: dk(y) })), gir: liste(K + 'rptGirenler', 'lblGiren', 'og').map(([x, y]) => ({ kim: kisi(x), dk: dk(y) })) }; };
  return { slug, t: yy ? Date.UTC(yy, aa - 1, gg, s - 3, d) : 0, saatYok: !st, stat: baslik((g[B + 'lnkStad'] || '').split(' - ')[0]), hakem: baslik((g[B + 'rpt_ctl00_lnkHakem'] || '').replace(/\(.*/, '')), h: { n: kulupAd(g[B + 'lnkTakim1'] || ''), ...tk(1) }, a: { n: kulupAd(g[B + 'lnkTakim2'] || ''), ...tk(2) } };
}

// ---------------------------------------------------------------- iddaa bülteni
const lig = () => al(IDD + 'competitions', 3600).then(j => new Map(j.data.map(x => [x.i, x])));
const CDK = { 2: 'bir', 3: 'iki', 4: 'Devre' };
const oran = (e, t, st, sov) => { const m = e.m?.find(m => m.t === t && m.st === st && (sov == null || +m.sov === sov)); return m ? m.o.map(o => o.odd > 1 ? o.odd : 0) : null; };
export const mbs = o => o ? o.toFixed(2) : '–';
function oranlar(e, canli) { const o = canli ? oran(e, 4, 4) : oran(e, 1, 1); return o?.some(Boolean) ? { o, canli, au: oran(e, canli ? 4 : 2, canli ? 14 : 101, 2.5), kg: oran(e, canli ? 4 : 2, canli ? 131 : 89) } : null; }
function canliDurum(s) {
  if (!s) return null;
  const y = CDK[s.s] === 'Devre' ? 'Devre' : s.s === 2 && s.min > 45 ? `45+${s.min - 45}'` : s.s === 3 && s.min > 90 ? `90+${s.min - 90}'` : s.min ? `${s.min}'` : 'Canlı', v = k => ({ korner: s[k].co || 0, sari: s[k].yc || 0, kirmizi: s[k].rc || 0, iy: s[k].ht || 0 });
  return { y, dk: (s.min || 0) * 60, h: s.ht.r, a: s.at.r, ih: v('ht'), ia: v('at') };
}
export async function iddaa(sn = 20) {
  const [b, c, l] = await Promise.allSettled([al(IDD + 'events?st=1&type=0&version=0', 90), al(IDD + 'events?st=1&type=1&version=0', sn), lig()]);
  const L = l.value || new Map(), g = new Map();
  const koy = (e, s) => { const k = L.get(e.ci), kad = /\(K\)|Women|Kadın/i.test(e.hn + (k?.n || '')); g.set(e.i, { i: e.i, h: e.hn.trim(), a: e.an.trim(), t: e.d * 1000, ci: e.ci, lig: k, kad, alt: (e.hn.match(/U\d\d/) || [])[0] || '', or: oranlar(e, !!s), c: canliDurum(s) }); };
  for (const e of b.value?.data?.events || []) koy(e);
  const sc = c.value?.data?.sc || {}; for (const e of c.value?.data?.events || []) if (sc[e.i]) koy(e, sc[e.i]);
  return [...g.values()];
}
const GENEL = new Set('fc cf sc ac afc fk sk cd ud ca as ss us if bk real united city sporting club athletic atletico deportivo san saint st de la el al the town rovers women kadin k county cska dinamo lokomotiv racing union inter nacional universidad spor'.split(' '));
const soz = n => norm(n.replace(/\((K|W)\)/g, '')).split(/[^a-z0-9]+/).filter(w => w.length > 2 && !GENEL.has(w) && !/^u\d\d$/.test(w));
const benzer = (x, y) => { const a = soz(x), b = soz(y); return a.some(p => b.some(q => p === q || (p.length > 4 && q.length > 4 && (p.startsWith(q.slice(0, 5)) && q.startsWith(p.slice(0, 5)))))) || (!a.length && !b.length && norm(x) === norm(y)); };
const kadin = m => /w\.|women|tff\.k/.test(m.lig.s) || /\(K\)|Women/.test(m.h.n), gencMi = m => (m.h.n.match(/U\d\d/) || [])[0] || '';
/** Bir günün maç listesine iddaa oranlarını bağlar, eksik maçları ekler */
export function birlestir(l, ids, gun) {
  const k = gunKey(gun);
  for (const e of ids) {
    if (gunKey(e.t) !== k) continue;
    const m = l.find(m => !m.iid && Math.abs(+new Date(m.t) - e.t) < 16 * 6e4 && kadin(m) === e.kad && gencMi(m) === e.alt && (benzer(m.h.n + ' ' + m.h.tam, e.h) || benzer(m.a.n + ' ' + m.a.tam, e.a)));
    if (m) {
      m.iid = e.i; if (m.st !== 'post') m.or = e.or; if (e.c) m.idc = e.c;
      if (e.c && m.id[0] === 't') { m.st = 'in'; m.y = e.c.y; m.dk = e.c.dk; m.h.s = e.c.h; m.a.s = e.c.a; m.h.kk = e.c.ih.kirmizi; m.a.kk = e.c.ia.kirmizi; }
    } else if (e.c || e.t > Date.now()) l.push(iddaaMac(e)); // başlamış ama canlı verisi olmayan maç gösterilmez
  }
  return l;
}
// iddaa ülke kodu (ISO) → ESPN bayrak kodu; farklı olanlar
const BAY = Object.fromEntries('ES:esp EN:eng GB:eng SCT:sco WLS:wal NIR:nir DE:ger IT:ita FR:fra NL:ned BE:bel PT:por GR:gre RO:rou BG:bul HR:cro RS:srb SI:svn SK:svk CZ:cze PL:pol HU:hun AT:aut CH:sui DK:den SE:swe NO:nor FI:fin IS:isl IE:irl UA:ukr RU:rus BY:blr GE:geo AM:arm AZ:aze KZ:kaz CY:cyp IL:isr AL:alb MK:mkd BA:bih ME:mne LT:ltu LV:lva EE:est LU:lux MT:mlt MD:mda XK:kos MA:mar DZ:alg TN:tun EG:egy ZA:rsa NG:nga GH:gha CM:cmr SN:sen KE:ken SA:ksa AE:uae QA:qat IR:irn IQ:irq JO:jor KW:kuw BH:bhr OM:oma UZ:uzb IN:ind ID:idn TH:tha VN:vie MY:mas SG:sgp PH:phi CN:chn JP:jpn KR:kor AU:aus NZ:nzl US:usa CA:can MX:mex GT:gua HN:hon SV:slv CR:crc PA:pan JM:jam BR:bra AR:arg CL:chi UY:uru PY:par BO:bol PE:per EC:ecu CO:col VE:ven TR:tur'.split(' ').map(x => x.split(':')));
export function iddaaMac(e) {
  const tr = e.lig?.cid === 'TR', n = e.lig?.n || 'Diğer', T = (n, s, kk) => ({ id: '', n, tam: n, k: '', logo: '', s, pen: null, kaz: false, form: '', kk: kk || 0, q: [] });
  return { id: 'i' + e.i, iid: e.i, sp: 'futbol', lig: { id: 'i' + e.ci, s: 'i' + e.ci, n: n.replace(/^Türkiye /, ''), u: tr ? 'Türkiye' : '', f: BAY[e.lig?.cid] || '', ic: '', o: tr ? .5 : 900 }, t: new Date(e.t).toISOString(), saatYok: false, st: e.c ? 'in' : 'pre', y: e.c?.y || '', dk: e.c?.dk || 0, iptal: false, h: T(e.h, e.c ? e.c.h : null, e.c?.ih.kirmizi), a: T(e.a, e.c ? e.c.a : null, e.c?.ia.kirmizi), ol: [], not: '', yer: '', or: e.or, idc: e.c };
}
export async function trGun(gun) {
  const r = await Promise.allSettled(['tff.1', 'tff.k1'].map(tffHafta)), k = gunKey(gun);
  return r.flatMap(x => x.value || []).filter(m => gunKey(m.t) === k);
}
const SIRA = ['1_1', '4_4', '2_92', '4_23', '2_101', '4_14', '2_89', '4_131', '4_34', '2_88', '2_60', '2_100', '2_603', '2_604', '2_91', '2_90', '2_4'];
export async function marketler(iid) {
  const [e, c] = await Promise.all([al(`${IDD}event/${iid}`, 15), al(IDD + 'get_market_config', 86400)]), C = c.data.m;
  const l = (e.data?.m || []).filter(m => m.o?.some(o => o.odd > 1)).map(m => { const k = `${m.t}_${m.st}`, s = String(m.sov ?? ''); return { id: m.i, k, n: (C[k]?.n || '').replace(/\(?\s*\{(0|h)\}\s*(\.)?/g, (x, a, b) => (x.startsWith('(') ? '(' : ' ') + s.replace(':', '-').replace('.', ',') + (b || '')).replace(/\s+/g, ' ').trim(), sov: parseFloat(s) || 0, p: C[k]?.p ?? 999, o: m.o.map(o => ({ n: o.n, v: o.odd > 1 ? o.odd : 0 })) }; }).filter(m => m.n);
  const i = k => { const x = SIRA.indexOf(k); return x < 0 ? 99 : x; };
  return l.sort((a, b) => i(a.k) - i(b.k) || a.p - b.p || a.n.localeCompare(b.n, 'tr') || a.sov - b.sov);
}
