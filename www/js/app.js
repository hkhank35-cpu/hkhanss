import * as A from './api.js';
import { ad, anlat, olayTur, olayAd, BOLGE, MEVKI, ASAMA, saat, gunAy, gunKisa, uzunGun, ayYil, tamTarih, gunKey, gunFark, gunAd, once, norm } from './tr.js';
import * as T from './turk.js';
import { Saha, olaylar } from './saha.js';
import { golPatla, anons } from './gol.js';
import { D, yaz, $, e, ik, LOGO, img, isk, bosluk, form, SAHA, tost, panel, panelKapat } from './ui.js';

export const SURUM = '1.0.0', KOD = 10000;
const N = window.TCNative || null; // Android köprüsü
const M = new Map(); // id -> maç
const tut = l => { for (const m of l) M.set(m.id, m); return l; };
const bugun = () => new Date();
/** Günün maçları: ESPN + TFF + iddaa bülteni tek listede. Biri düşerse diğerleriyle devam eder. */
async function gunF(g, taze) {
  const f = gunFark(g), [l, tr, id] = await Promise.allSettled([A.gunFutbol(g, taze), f >= -8 && f <= 8 ? T.trGun(g) : [], f >= 0 && f <= 8 ? T.iddaa() : []]);
  if (l.status === 'rejected' && !tr.value?.length && !id.value?.length) throw l.reason;
  return T.birlestir([...(l.value || []), ...(tr.value || []).map(m => ({ ...m, h: { ...m.h }, a: { ...m.a } }))], id.value || [], g);
}
let sek = 'maclar', gun = bugun(), kutuk = [], haberSuz = 'hepsi';

// ---------------------------------------------------------------- Maç parçaları
const favTakim = id => D.takim.some(t => t.id === id);
const izlenen = m => !!D.mac[m.id] || favTakim(m.h.id) || favTakim(m.a.id);
const dkYaz = m => m.st === 'pre' ? (m.iptal ? m.y : m.saatYok ? '–' : saat(m.t)) : m.y;
function macSatir(m, tarihli) {
  const s = t => `<b class="${t.kaz && m.st === 'post' ? 'kz' : ''}">${t.s ?? ''}${t.pen != null ? `<sup>${t.pen}</sup>` : ''}</b>`;
  const t = x => `<div class="${x.kaz && m.st === 'post' ? 'kz' : ''}">${img(x.logo, 48, '', x.n)}<span>${e(x.n)}</span>${x.kk ? '<i class="kart"></i>'.repeat(Math.min(x.kk, 3)) : ''}</div>`;
  const ust = tarihli ? `${gunAy(m.t)}<br>${dkYaz(m)}` : e(dkYaz(m)), y = !!D.mac[m.id];
  return `<div class="mac ${m.st === 'in' ? 'can' : ''}" data-a="mac:${m.id}" data-m="${m.id}" role="button" tabindex="0"><div class="dk">${ust}</div><div class="tk">${t(m.h)}${t(m.a)}</div><div class="sk">${s(m.h)}${s(m.a)}</div><button class="yl" data-a="macYildiz:${m.id}" aria-pressed="${y}" aria-label="${y ? 'Maçı takipten çıkar' : 'Maçı takip et'}">${ik('yildiz')}</button>${m.not && m.sp === 'futbol' ? `<div class="ek">${e(m.not)}</div>` : ''}${D.oran && m.or?.o && m.st !== 'post' ? oranSatir(m.or.o) : ''}</div>`;
}
const oranSatir = o => `<div class="ors">${['1', 'X', '2'].map((n, i) => `<span>${n}<b>${T.mbs(o[i])}</b></span>`).join('')}</div>`;
const ligSira = l => { const i = D.lig.indexOf(l.s); return i >= 0 ? i - 1000 : l.o; };
function gruplar(l) {
  const g = new Map();
  for (const m of l) { const k = m.lig.id; if (!g.has(k)) g.set(k, { lig: m.lig, l: [] }); g.get(k).l.push(m); }
  for (const x of g.values()) x.l.sort((a, b) => new Date(a.t) - new Date(b.t) || a.h.n.localeCompare(b.h.n, 'tr'));
  return [...g.values()].sort((a, b) => ligSira(a.lig) - ligSira(b.lig) || (a.lig.u || 'ž').localeCompare(b.lig.u || 'ž', 'tr') || a.lig.n.localeCompare(b.lig.n, 'tr'));
}
const ligLogo = l => l.ic ? img(l.ic, 48, 'bay yv') : l.f ? img(A.bayrak(l.f), 48, 'bay yv') : `<i class="bay">${ik('kupa')}</i>`;
function ligHtml({ lig, l }, hepAcik) {
  const can = l.filter(m => m.st === 'in').length, kap = !hepAcik && (D.kapali[lig.s] ?? (lig.o >= 900 && !D.lig.includes(lig.s) && !l.some(izlenen)));
  return `<section class="lig ${kap ? 'kap' : ''}"><div class="ligb"><button class="ad" data-a="lig:${lig.s}:${l[0].sp}">${ligLogo(lig)}<span><b>${e(lig.n)}</b>${lig.u ? `<small>${e(lig.u)}</small>` : ''}</span></button>${hepAcik ? '' : `<button class="ac" data-a="ligAc:${lig.s}:${kap ? 0 : 1}" aria-expanded="${!kap}" aria-label="${kap ? 'Maçları göster' : 'Maçları gizle'}">${kap ? `${can ? `<span class="canr">${can} canlı</span>` : l.length}` : ''}${ik('asagi')}</button>`}</div>${kap ? '' : l.map(m => macSatir(m)).join('')}</section>`;
}
const yuvar = m => {
  const pre = m.st === 'pre', skor = pre ? (m.saatYok ? '–' : saat(m.t)) : `${m.h.s ?? 0}-${m.a.s ?? 0}`;
  const alt = pre ? (m.iptal ? m.y : gunAd(m.t)) : m.h.pen != null ? `Pen. ${m.h.pen}-${m.a.pen}` : m.st === 'post' && m.y === 'MS' ? (gunFark(m.t) ? gunAd(m.t) : 'Maç sonu') : m.y;
  return `<div class="yuvar"><span class="sk ${pre ? 'saatli' : ''}">${skor}</span><small class="${m.st === 'in' ? 'can' : ''}">${e(alt)}</small></div>`;
};
function oneCikan(m, t) {
  return `<button class="saha one" data-a="mac:${m.id}">${SAHA}<span class="yarilar"><span class="yari">${img(m.h.logo, 144, '', m.h.n)}${e(m.h.n)}</span>${yuvar(m)}<span class="yari">${img(m.a.logo, 144, '', m.a.n)}${e(m.a.n)}</span></span><span class="alt">${e(m.lig.n)}${m.st === 'pre' && gunFark(m.t) > 0 ? `, ${gunFark(m.t) === 1 ? 'yarın' : gunFark(m.t) + ' gün sonra'}` : t ? `, ${e(t)}` : ''}</span></button>`;
}

// ---------------------------------------------------------------- Ana sekmeler
const SEK = [['maclar', 'Maçlar', 'top'], ['canli', 'Canlı', 'canli'], ['favori', 'Favoriler', 'yildiz'], ['haber', 'Haberler', 'haber'], ['ligler', 'Ligler', 'kupa']];
let canliSay = 0;
function kabuk() {
  $('#ust').innerHTML = `<div class="marka">${LOGO}Tribüncep</div><button class="ib" data-a="araAc" aria-label="Ara">${ik('ara')}</button><button class="ib" data-a="menu" aria-label="Menü">${ik('menu')}</button>`;
  $('#alt').innerHTML = SEK.map(([k, n, i]) => `<button data-a="sek:${k}" ${k === sek ? 'aria-current="page"' : ''}>${ik(i)}${n}${k === 'canli' && canliSay ? `<span class="rz">${canliSay}</span>` : ''}</button>`).join('');
}
const hata = k => bosluk('Bağlantı kurulamadı', 'İnternet bağlantını kontrol edip yeniden dene.', `<button class="dgm" data-a="${k}">Yeniden dene</button>`);
const ana = $('#ana');
let anaNo = 0, anaKey = '';
async function anaCiz(sessiz) {
  const no = ++anaNo, key = sek + D.spor + gunKey(gun);
  if (key !== anaKey) { sessiz = false; ana.scrollTop = 0; } anaKey = key;
  const F = { maclar: vMaclar, canli: vCanli, favori: vFavori, haber: vHaber, ligler: vLigler }[sek];
  const bas = F.bas?.() || '';
  if (!sessiz) ana.innerHTML = bas + isk(9);
  let h; try { h = await F(); } catch (x) { console.warn(x); if (sessiz) return; h = hata('yenile'); }
  if (no !== anaNo) return;
  const gx = $('.gunler', ana)?.scrollLeft; ana.innerHTML = bas + h;
  const gs = $('.gunler', ana); if (gs) { if (gx != null && sessiz) gs.scrollLeft = gx; else $('[aria-pressed=true]', gs)?.scrollIntoView({ inline: 'center', block: 'nearest' }); }
}
const SPOR = { futbol: 'Futbol', basket: 'Basketbol', tenis: 'Tenis', f1: 'Formula 1' };
const gunVeri = (g = gun) => D.spor === 'basket' ? A.gunBasket(g) : gunF(g);
async function vMaclar() {
  if (D.spor === 'f1') return f1Html(await A.f1());
  if (D.spor === 'tenis') return tenisHtml(await A.tenis(gun));
  const l = tut(await gunVeri()); golBak(l); let one = '';
  if (D.spor === 'futbol' && gunFark(gun) === 0 && D.takim[0]) { const m = await siradaki(D.takim[0], l).catch(() => null); if (m) { M.set(m.id, m); one = oneCikan(m); } }
  if (!l.length) return one + bosluk('Bu gün maç yok', 'Başka bir gün seçerek devam edebilirsin.');
  const iz = l.filter(izlenen), b = iz.length ? `<h2>Takip ettiklerin</h2><section class="lig" style="margin-top:0">${iz.map(m => macSatir(m)).join('')}</section>` : '';
  return one + b + (b || one ? '<h2>Tüm maçlar</h2>' : '') + gruplar(l).map(g => ligHtml(g)).join('');
}
vMaclar.bas = () => {
  const s = `<div class="sporlar">${Object.entries(SPOR).map(([k, n]) => `<button class="cip" data-a="spor:${k}" aria-pressed="${k === D.spor}">${n}</button>`).join('')}</div>`;
  if (D.spor === 'f1') return s;
  const g = []; const f0 = gunFark(gun), a = Math.min(-7, f0 - 3), z = Math.max(7, f0 + 3);
  for (let i = a; i <= z; i++) { const d = bugun(); d.setDate(d.getDate() + i); g.push(`<button data-a="gun:${i}" aria-pressed="${i === f0}"><b>${{ 0: 'Bugün', 1: 'Yarın', '-1': 'Dün' }[i] || gunAy(d)}</b>${gunKisa(d)}</button>`); }
  const k = gunKey(gun);
  return s + `<div class="gunler"><label>${ik('takvim')}<input type="date" id="tarih" aria-label="Tarih seç" value="${k.slice(0, 4)}-${k.slice(4, 6)}-${k.slice(6)}"></label>${g.join('')}</div>`;
};
const takimMac = async t => t.id[0] === 't' ? { l: (await T.tffHafta(t.s)).filter(m => m.h.id === t.id || m.a.id === t.id) } : A.takimFikstur(t.id);
async function siradaki(t, l) {
  const b = l.filter(m => m.h.id === t.id || m.a.id === t.id); const c = b.find(m => m.st === 'in') || b.find(m => m.st === 'pre') || b[0]; if (c) return c;
  const f = (await takimMac(t)).l, s = f.filter(m => !m.iptal); return s.find(m => m.st !== 'post' && new Date(m.t) > Date.now() - 4 * 36e5) || s.filter(m => m.st === 'post').at(-1);
}
async function vCanli() {
  const r = await Promise.allSettled([gunF(bugun()), A.gunBasket(bugun())]); if (r.every(x => x.status === 'rejected')) throw r[0].reason;
  const l = tut(r.flatMap(x => x.value || [])); golBak(r[0].value || []); const c = l.filter(m => m.st === 'in');
  if (!c.length) { const s = l.filter(m => m.st === 'pre' && !m.iptal && new Date(m.t) > Date.now()).sort((a, b) => new Date(a.t) - new Date(b.t)).slice(0, 12); return bosluk('Şu an canlı maç yok', s.length ? `İlk maç saat ${saat(s[0].t)}.` : 'Bugünün maçları tamamlandı.') + (s.length ? `<h2>Sıradaki maçlar</h2><section class="lig" style="margin-top:0">${s.map(m => macSatir(m)).join('')}</section>` : ''); }
  const f = c.filter(m => m.sp === 'futbol'), b = c.filter(m => m.sp === 'basket');
  return (f.length ? gruplar(f).map(g => ligHtml(g, true)).join('') : '') + (b.length ? `<h2>Basketbol</h2>${gruplar(b).map(g => ligHtml(g, true)).join('')}` : '');
}
async function vFavori() {
  const ids = Object.keys(D.mac); let l = [];
  const r = await Promise.allSettled([gunF(bugun()), ...D.takim.map(takimMac)]); const g = new Map();
  for (const [i, x] of r.entries()) for (const m of i ? x.value?.l || [] : x.value || []) if (!g.has(m.id)) g.set(m.id, m);
  l = [...g.values()]; golBak(r[0].value || []);
  for (const i of ids) if (!g.has(i)) { const m = M.get(i) || D.mac[i]; if (m?.h) { g.set(i, m); l.push(m); } }
  tut(l); l = l.filter(izlenen).sort((a, b) => new Date(a.t) - new Date(b.t));
  const tk = `<h2>Takımların</h2>${D.takim.map(t => `<button class="satir" data-a="takim:${t.id}:${t.s}">${img(t.logo, 72, '', t.n)}<span><b>${e(t.n)}</b></span>${ik('ileri')}</button>`).join('')}<button class="satir" data-a="takimSec">${ik('artı')}<span><b>Takım ekle</b></span></button>`;
  if (!D.takim.length && !ids.length) return bosluk('Henüz favorin yok', 'Takımını seç; maçları burada toplansın, gol olunca haberin olsun.', '<button class="dgm" data-a="takimSec">Takım seç</button>');
  const can = l.filter(m => m.st === 'in'), bug = l.filter(m => m.st !== 'in' && gunFark(m.t) === 0), son = l.filter(m => m.st === 'post' && gunFark(m.t) < 0).slice(-5).reverse(), gel = l.filter(m => m.st === 'pre' && gunFark(m.t) > 0).slice(0, 8);
  const b = (n, x, t) => x.length ? `<h2>${n}</h2><section class="lig" style="margin-top:0">${x.map(m => macSatir(m, t)).join('')}</section>` : '';
  return b('Canlı', can) + b('Bugün', bug) + b('Sıradaki', gel, true) + b('Son sonuçlar', son, true) + tk;
}
async function vHaber() {
  const l = await A.haberler(); kutuk = l; const suz = haberSuz === 'takim' ? l.filter(h => D.takim.some(t => norm(h.b + h.o).includes(norm(t.n)))) : haberSuz === 'futbol' ? l.filter(h => !/basket|voley|tenis|formula|euroleague|nba|güreş|atlet|yüz(me|ücü)/i.test(h.b + h.o)) : haberSuz === 'basket' ? l.filter(h => /basket|euroleague|nba|potanın/i.test(h.b + h.o)) : l;
  if (!suz.length) return bosluk('Bu başlıkta haber yok', haberSuz === 'takim' && !D.takim.length ? 'Takımını seçince haberleri burada görünür.' : 'Yayıncılar yeni haber ekledikçe burada görünecek.', haberSuz === 'takim' && !D.takim.length ? '<button class="dgm" data-a="takimSec">Takım seç</button>' : '');
  return suz.slice(0, 70).map((h, i) => `<button class="hb ${i === 0 && h.img ? 'bas' : h.img ? '' : 'yok'}" data-a="haber:${l.indexOf(h)}">${i === 0 && h.img ? `<img src="${e(h.img)}" alt="">` : ''}<span><b>${e(h.b)}</b><small>${h.k}, ${once(h.t)}</small></span>${i && h.img ? `<img src="${e(h.img)}" alt="" loading="lazy">` : ''}</button>`).join('');
}
vHaber.bas = () => `<div class="sporlar">${[['hepsi', 'Tümü'], ['takim', 'Takımlarım'], ['futbol', 'Futbol'], ['basket', 'Basketbol']].map(([k, n]) => `<button class="cip" data-a="haberSuz:${k}" aria-pressed="${k === haberSuz}">${n}</button>`).join('')}</div>`;
async function vLigler() {
  const L = A.LIGLER.slice().sort((a, b) => a.o - b.o), s = (l, sp = 'futbol') => `<div class="satir" style="padding-right:4px"><button class="satir" style="flex:1;border:0;padding:0;min-height:40px;min-width:0" data-a="lig:${l.s}:${sp}">${ligLogo(l)}<span><b>${e(l.n)}</b>${l.u ? `<small>${e(l.u)}</small>` : ''}</span></button>${sp === 'futbol' ? `<button class="yl" data-a="ligYildiz:${l.s}" aria-pressed="${D.lig.includes(l.s)}" aria-label="Ligi üste sabitle">${ik('yildiz')}</button>` : ''}</div>`;
  const sb = D.lig.map(x => A.SLUG[x]).filter(Boolean), g = new Map(); for (const l of L.filter(l => l.o > 24 || l.u === 'Türkiye')) { if (!g.has(l.u)) g.set(l.u, []); g.get(l.u).push(l); }
  return `${sb.length ? `<h2>Sabitlediğin ligler</h2>${sb.map(l => s(l)).join('')}` : ''}<h2>Öne çıkanlar</h2>${L.filter(l => l.o <= 24).map(l => s(l)).join('')}<h2>Basketbol</h2>${Object.values(A.BLIG).map(l => s(l, 'basket')).join('')}<h2>Ülkeye göre</h2>${[...g].sort((a, b) => (b[0] === 'Türkiye') - (a[0] === 'Türkiye') || a[0].localeCompare(b[0], 'tr')).map(([u, l]) => `<button class="satir" data-a="ulke:${e(u)}">${l[0].f ? img(A.bayrak(l[0].f), 48, 'bay yv') : ik('kupa')}<span><b>${e(u)}</b></span><small>${l.length}</small>${ik('ileri')}</button>`).join('')}`;
}

// ---------------------------------------------------------------- F1 ve tenis
let f1Sek = 'hafta';
function f1Html(f) {
  const s = [['hafta', 'Yarış'], ['pilot', 'Pilotlar'], ['takim', 'Takımlar'], ['takvim', 'Takvim']], u = `<div class="sekme" role="tablist">${s.map(([k, n]) => `<button role="tab" data-a="f1:${k}" aria-selected="${k === f1Sek}">${n}</button>`).join('')}</div>`;
  const sat = x => `<div class="satir"><span class="no">${x.sira}</span>${x.f ? img(x.f, 48) : ''}<span><b>${e(x.n)}</b></span>${x.p != null ? `<b class="dg">${x.p}</b>` : ''}</div>`;
  if (f1Sek === 'pilot' || f1Sek === 'takim') return u + (f[f1Sek].length ? f[f1Sek].map(sat).join('') : bosluk('Puan durumu henüz yok', 'Sezonun ilk yarışından sonra burada görünecek.'));
  if (f1Sek === 'takvim') return u + f.takvim.map((t, i) => `<div class="satir"><span class="no">${i + 1}</span><span><b>${e(t.n)}</b><small>${gunAy(t.t)} - ${gunAy(t.s)}</small></span>${new Date(t.s) < Date.now() ? '<small>Bitti</small>' : ''}</div>`).join('');
  return u + `<h2>${e(f.ad)}</h2>` + f.otur.slice().reverse().map(o => `<section class="lig"><div class="ligb"><span class="ad"><span><b>${e(o.n)}</b><small>${uzunGun(o.t)} ${saat(o.t)}</small></span></span>${o.st === 'in' ? '<span class="canr" style="padding-right:16px">Canlı</span>' : ''}</div>${o.st === 'pre' ? '' : o.r.slice(0, o.n === 'Yarış' ? 20 : 5).map(sat).join('')}</section>`).join('');
}
function tenisHtml(l) {
  if (!l.length) return bosluk('Bu gün tenis maçı yok', 'ATP ve WTA turnuvaları olan bir gün seç.');
  const g = new Map(); for (const m of l) { const k = `${m.tur}|${m.dev} ${m.kat}`; if (!g.has(k)) g.set(k, []); g.get(k).push(m); }
  return [...g].map(([k, x]) => `<section class="lig"><div class="ligb"><span class="ad"><span><b>${e(k.split('|')[0])}</b><small>${k.split('|')[1]}</small></span></span></div>${x.map(m => `<div class="mac ${m.st === 'in' ? 'can' : ''}" style="cursor:default;grid-template-columns:54px minmax(0,1fr) auto 16px"><div class="dk">${m.st === 'pre' ? saat(m.t) : m.y}</div><div class="tk">${m.p.map(p => `<div class="${p.kaz ? 'kz' : ''}">${img(p.f, 48)}<span>${e(p.n)}</span></div>`).join('')}</div><div class="sk">${m.p.map(p => `<b style="display:flex;gap:11px;justify-content:flex-end">${p.set.map(s => `<span class="${s.k ? 'kz' : ''}" style="min-width:12px">${s.v}${s.tb != null && !s.k ? `<sup>${s.tb}</sup>` : ''}</span>`).join('')}</b>`).join('')}</div></div>`).join('')}</section>`).join('');
}

// ---------------------------------------------------------------- Sayfa yığını
const yigin = [];
function sayfa(d) {
  const el = document.createElement('div'); el.className = 'sayfa'; el.innerHTML = `<div class="sb"><button class="ib" data-a="geri" aria-label="Geri">${ik('geri')}</button><h1>${e(d.ad || '')}</h1><span class="sag" style="display:flex">${d.sag?.() || ''}</span></div><div class="ic">${isk(7)}</div>`;
  d.el = el; d.ic = $('.ic', el); $('#sayfalar').append(el); yigin.push(d); if (yigin.length > 1) setTimeout(() => { if (yigin.includes(d)) yigin.at(-2) && yigin.slice(0, -1).forEach(x => x.el.style.visibility = 'hidden'); }, 260);
  ciz(d); return d;
}
async function ciz(d, sessiz) {
  d.no = (d.no || 0) + 1; const no = d.no;
  try { const h = await d.html(); if (no !== d.no || !d.el.isConnected) return; const sx = $('.sekme', d.ic)?.scrollLeft; d.ic.innerHTML = h; if (sx) $('.sekme', d.ic).scrollLeft = sx; d.hazir = true; $('h1', d.el).textContent = d.ad || ''; $('.sag', d.el).innerHTML = d.sag?.() || ''; d.sonra?.(); } catch (x) { console.warn(x); if (!sessiz && no === d.no) d.ic.innerHTML = hata('sayfaYenile'); }
}
const ustSayfa = () => yigin.at(-1);
function geri() {
  if (panelKapat()) return true; const d = yigin.pop(); if (!d) return false;
  const a = yigin.at(-1); if (a) a.el.style.visibility = ''; d.el.classList.add('cik'); setTimeout(() => d.el.remove(), 190); if (a?.hazir) ciz(a, true); else if (!a) anaCiz(true); return true;
}
window.__geri = () => geri() || (sek !== 'maclar' ? (H.sek('maclar'), true) : false);
const sekmeler = (d, l) => `<div class="sekme" role="tablist">${l.map(([k, n]) => `<button role="tab" data-a="sayfaSek:${k}" aria-selected="${k === d.sek}">${n}</button>`).join('')}</div>`;

// ---------------------------------------------------------------- Maç sayfası
function macSayfa(id) {
  let m = M.get(id) || D.mac[id]; if (!m) m = { id, sp: /^[EU]-/.test(id) ? 'basket' : 'futbol', lig: { s: 'all', n: '' }, h: {}, a: {}, st: 'pre', ol: [] };
  const d = { tur: 'mac', sek: 'ozet', m, ad: m.lig.n, kt: 'h', sag: () => `<button class="ib" data-a="macPaylas" aria-label="Paylaş">${ik('paylas')}</button><button class="yl" data-a="macYildiz:${id}" aria-pressed="${!!D.mac[id]}" aria-label="Maçı takip et">${ik('yildiz')}</button>`, sn: () => d.m.st === 'in' ? 15 : 60 };
  d.html = m.sp === 'basket' ? () => basketHtml(d) : id[0] === 't' ? () => tffHtml(d) : id[0] === 'i' ? () => iddaaHtml(d) : () => futbolHtml(d);
  d.sonra = () => sahaTak(d);
  return sayfa(d);
}
const macBas = (m, ek = '') => `<div class="saha">${SAHA}${m.not ? `<div class="bilgi">${e(m.not)}</div>` : ''}<div class="yarilar"><button class="yari" data-a="takim:${m.h.id}:${m.lig.s}:${m.sp}">${img(m.h.logo, 144, '', m.h.n)}${e(m.h.n)}</button>${yuvar(m)}<button class="yari" data-a="takim:${m.a.id}:${m.lig.s}:${m.sp}">${img(m.a.logo, 144, '', m.a.n)}${e(m.a.n)}</button></div>${ek}</div>`;
async function futbolHtml(d) {
  const j = await A.ozet(d.m.id), c = j.header.competitions[0]; d.j = j;
  const y = A.mac({ id: d.m.id, uid: j.header.uid, date: c.date, competitions: [c] }); y.not ||= d.m.not || ''; y.yer = j.gameInfo?.venue?.fullName || '';
  for (const k of ['h', 'a']) { y[k].n = d.m[k].n || y[k].n; y[k].logo ||= d.m[k].logo; }
  y.iid = d.m.iid; y.or = d.m.or; d.ol = y.st === 'pre' ? [] : olaylar(y, j); const key = j.keyEvents || [], goller = key.filter(k => k.scoringPlay && !k.shootout);
  y.ol = goller.map(k => ({ t: olayTur(k.type.type), ev: String(k.team?.id) === y.h.id, dk: k.clock?.displayValue, kim: k.participants?.[0]?.athlete?.displayName || '', pen: /penalty/.test(k.type.type) }));
  key.filter(k => olayTur(k.type.type) === 'kirmizi').forEach(k => y[String(k.team?.id) === y.h.id ? 'h' : 'a'].kk++);
  d.m = y; M.set(y.id, y); if (D.mac[y.id]) { D.mac[y.id] = y; yaz(); } d.ad = y.lig.n; tahminBak(y);
  const g = ev => { const q = new Map(); y.ol.filter(o => o.ev === ev).forEach(o => { const k = o.kim + (o.t === 'kk' ? ' (kk)' : ''); q.set(k, [...(q.get(k) || []), o.dk + (o.pen ? ' pen.' : '')]); }); return [...q].map(([k, v]) => `${e(k)} ${v.join(', ')}`).join('<br>'); };
  const kom = (j.commentary || []).length > 0, ist = j.boxscore?.teams?.[0]?.statistics?.length && y.st !== 'pre', kad = j.rosters?.some(r => r.roster?.length), s = [['ozet', 'Özet'], ...(ist ? [['ist', 'İstatistik']] : []), ...(kad ? [['kadro', 'Kadro']] : []), ...(kom ? [['anlatim', 'Anlatım']] : []), ...oranSek(y), ['h2h', 'Geçmiş'], ...(j.standings?.groups?.length ? [['puan', 'Puan durumu']] : [])];
  if (!s.some(x => x[0] === d.sek)) d.sek = 'ozet';
  if (d.sek === 'oran') return macBas(y, y.ol.length ? `<div class="golcu"><div>${g(true)}</div><div>${g(false)}</div></div>` : '') + sekmeler(d, s) + await oranHtml(d, y);
  const B = { ozet: mOzet, ist: mIst, kadro: mKadro, anlatim: mAnlatim, h2h: mGecmis, puan: mPuan }[d.sek];
  return macBas(y, y.ol.length ? `<div class="golcu"><div>${g(true)}</div><div>${g(false)}</div></div>` : '') + sekmeler(d, s) + B(d, y, j);
}
function mOzet(d, m, j) {
  const key = (j.keyEvents || []).filter(k => ['gol', 'kk', 'sari', 'kirmizi', 'degis', 'penk', 'var'].includes(olayTur(k.type.type))); let h = 0, a = 0, per = 0, out = '';
  for (const k of key) {
    if (k.shootout) continue; const t = olayTur(k.type.type), ev = String(k.team?.id) === m.h.id, o = (k.participants || []).map(p => p.athlete?.displayName);
    if (k.period?.number !== per) { per = k.period?.number; out += `<div class="ara">${{ 1: 'İlk yarı', 2: 'İkinci yarı', 3: 'Uzatma', 4: 'Uzatma 2. yarı' }[per] || 'Penaltılar'}</div>`; }
    if (k.scoringPlay) ev ? h++ : a++;
    const sim = t === 'gol' || t === 'kk' ? `<span class="sn">${h}-${a}</span>${ik('top')}` : t === 'sari' ? '<i class="kart s"></i>' : t === 'kirmizi' ? '<i class="kart"></i>' : ik({ degis: 'degis', penk: 'pen', var: 'var' }[t]);
    const alt = t === 'degis' ? (o[1] ? `${e(o[1])} çıktı` : '') : t === 'gol' && o[1] ? `Asist: ${e(o[1])}${/penalty/.test(k.type.type) ? ', penaltı' : ''}` : t === 'sari' || k.type.type === 'goal' ? '' : olayAd(k.type.type);
    out += `<div class="ak"><div class="o ${ev ? '' : 'd2'}">${sim}<div>${e(o[0] || olayAd(k.type.type))}${alt ? `<small>${alt}</small>` : ''}</div></div><div class="d" style="grid-row:1;grid-column:2">${e((k.clock?.displayValue || '').replace(/'\+(\d+)'?/, "+$1'"))}</div></div>`;
  }
  const b = [['Başlama', `${uzunGun(m.t)}, ${saat(m.t)}`], ['Stat', m.yer && `${m.yer}${j.gameInfo?.venue?.address?.city ? ', ' + ad(j.gameInfo.venue.address.city) : ''}`], ['Seyirci', j.gameInfo?.attendance ? j.gameInfo.attendance.toLocaleString('tr-TR') : ''], ['Hakem', j.gameInfo?.officials?.[0]?.displayName]].filter(x => x[1]);
  return (m.st === 'pre' ? tahminHtml(m) : d.ol?.length ? sahaYer(d) : '') + baski(m, j) + (out ? `<h2>Maç olayları</h2><div style="background:var(--kat)">${out}</div>` : m.st === 'pre' ? '' : `<h2>Maç olayları</h2><div class="kutu">Henüz önemli bir olay yok.</div>`) + (m.st !== 'pre' ? tahminHtml(m) : '') + formKars(m, j) + `<h2>Maç bilgisi</h2>${b.map(([n, v]) => `<div class="satir"><span><small>${n}</small>${e(v)}</span></div>`).join('')}`;
}
// Baskı grafiği: anlatımdaki şut, korner ve gollerden 3 dakikalık dilimlerle hesaplanır
function baski(m, j) {
  const P = { gol: 5, sut: 2, korner: 1.4, ofsayt: .6 }, l = (j.commentary || []).filter(x => x.play && P[olayTur(x.play.type.type)]); if (l.filter(x => olayTur(x.play.type.type) === 'sut').length < 3) return '';
  const ht = j.header.competitions[0].competitors.find(c => c.homeAway === 'home').team.displayName, son = Math.max(90, m.dk / 60), n = Math.ceil(son / 3), H = Array(n).fill(0), K = Array(n).fill(0), g = [];
  for (const x of l) { const p = x.play, i = Math.min(n - 1, Math.floor((p.clock?.value || 0) / 180)), t = olayTur(p.type.type), v = P[t] + (/on-target|woodwork/.test(p.type.type) ? 1.2 : 0), ev = p.team?.displayName === ht; (ev ? H : K)[i] += v; if (t === 'gol') g.push([i, ev]); }
  const yum = a => a.map((v, i) => v * .7 + ((a[i - 1] || 0) + (a[i + 1] || 0)) * .15), h = yum(H), k = yum(K), mx = Math.max(...h, ...k, 1), w = 340 / n;
  const bar = (a, r, y) => a.map((v, i) => { const u = v / mx * 44; return u > .5 ? `<rect x="${(10 + i * w + .8).toFixed(1)}" y="${(y ? 56 - u : 58).toFixed(1)}" width="${(w - 1.6).toFixed(1)}" height="${u.toFixed(1)}" rx="1.500" fill="var(--${r})"/>` : ''; }).join('');
  const dx = 10 + 45 / 3 * w;
  return `<h2>Baskı grafiği</h2><div class="kutu" style="padding-bottom:4px"><svg class="grf" viewBox="0 0 360 130" role="img" aria-label="Dakikalara göre hücum baskısı"><path d="M10 57H350" stroke="var(--cizgi)"/><path d="M${dx} 6V108" stroke="var(--cizgi)" stroke-dasharray="3 3"/>${bar(h, 'pirinc', 1)}${bar(k, 'buz', 0)}${g.map(([i, ev]) => `<circle cx="${10 + (i + .5) * w}" cy="${ev ? 7 : 107}" r="4.500" fill="var(--yazi)"/>`).join('')}${[0, 15, 30, 45, 60, 75, 90].map(t => `<text x="${10 + t / 3 * w}" y="126" text-anchor="${t ? t === 90 ? 'end' : 'middle' : 'start'}">${t}'</text>`).join('')}</svg></div><div class="gost" style="background:var(--kat)"><span><i></i>${e(m.h.n)}</span><span><i></i>${e(m.a.n)}</span></div>`;
}
const IST = { possessionPct: 'Topla oynama', totalShots: 'Şut', shotsOnTarget: 'İsabetli şut', blockedShots: 'Engellenen şut', wonCorners: 'Korner', totalPasses: 'Pas', accuratePasses: 'İsabetli pas', totalCrosses: 'Orta', accurateCrosses: 'İsabetli orta', totalLongBalls: 'Uzun top', effectiveTackles: 'Başarılı top kapma', interceptions: 'Pas arası', totalClearance: 'Uzaklaştırma', saves: 'Kurtarış', foulsCommitted: 'Faul', offsides: 'Ofsayt', yellowCards: 'Sarı kart', redCards: 'Kırmızı kart' };
const ond = x => String(x).replace('.', ','), istSat = (n, x, y, yz = '') => { const a = parseFloat(x) || 0, b = parseFloat(y) || 0, t = a + b || 1; return `<div class="ist"><div><b class="${a > b ? 'bu' : ''}">${yz}${e(ond(x))}</b>${n}<b class="${b > a ? 'bu' : ''}">${yz}${e(ond(y))}</b></div><div class="cub"><i><u style="width:${a / t * 100}%"></u></i><i><u style="width:${b / t * 100}%"></u></i></div></div>`; };
function mIst(d, m, j) {
  const T = i => j.boxscore.teams.find(t => String(t.team.id) === i)?.statistics || [], H = T(m.h.id), K = T(m.a.id), v = (l, n) => l.find(s => s.name === n)?.displayValue;
  const g = `<div class="gost" style="background:var(--kat);margin-top:10px;padding-top:12px;color:var(--yazi);font-weight:650"><span><i></i>${e(m.h.n)}</span><span><i></i>${e(m.a.n)}</span></div>`;
  return g + `<div style="background:var(--kat)">${Object.entries(IST).filter(([k]) => v(H, k) != null && (+v(H, k) || +v(K, k))).map(([k, n]) => istSat(n, v(H, k), v(K, k), k === 'possessionPct' ? '%' : '')).join('')}</div>` + sutHarita(m, j) + enler(m, j);
}
function sutHarita(m, j) {
  const ht = j.header.competitions[0].competitors.find(c => c.homeAway === 'home').team.displayName, s = (j.commentary || []).filter(x => x.play?.fieldPositionX > 0 && /gol|sut|penk/.test(olayTur(x.play.type.type)) && !x.play.shootout); if (s.length < 3) return '';
  const n = s.map(({ play: p }) => { const ev = p.team?.displayName === ht, x = ev ? p.fieldPositionX : 100 - p.fieldPositionX, y = ev ? p.fieldPositionY : 100 - p.fieldPositionY, t = p.type.type, g = olayTur(t) === 'gol', i = /on-target|saved/.test(t), r = ev ? '#f0d08e' : '#9fdcea'; return `<circle cx="${(x * 3.4 + 10).toFixed(1)}" cy="${(y * 2.1 + 10).toFixed(1)}" r="${g ? 7 : 4.6}" fill="${g || i ? r : 'none'}" stroke="${g ? '#fff' : r}" stroke-width="${g ? 2 : 1.7}"><title>${e(p.participants?.[0]?.athlete?.displayName || '')} ${p.clock?.displayValue || ''}</title></circle>`; }).join('');
  return `<h2>Şut haritası</h2><div class="saha" style="margin:0 16px;border-radius:14px"><svg viewBox="0 0 360 230" style="width:100%;height:auto;position:relative" role="img" aria-label="Şutların sahadaki yeri"><g fill="none" stroke="var(--cim-cizgi)" stroke-width="1.500"><rect x="10" y="10" width="340" height="210"/><path d="M180 10V220M10 54H66V176H10M350 54H294V176H350M10 88H29V142H10M350 88H331V142H350"/><circle cx="180" cy="115" r="30"/></g>${n}</svg></div><div class="gost"><span><i></i>${e(m.h.n)}</span><span><i></i>${e(m.a.n)}</span></div><p class="ack">Büyük ve beyaz çerçeveli noktalar gol, dolu noktalar isabetli şut, boş noktalar isabetsiz veya engellenen şut.</p>`;
}
function enler(m, j) {
  const N2 = { totalShots: 'En çok şut', accuratePasses: 'En çok isabetli pas', defensiveInterventions: 'En çok savunma katkısı', shotsOnTarget: 'En çok isabetli şut', saves: 'En çok kurtarış' }, L = i => j.leaders?.find(l => String(l.team.id) === i)?.leaders || [], H = L(m.h.id), K = L(m.a.id);
  const s = Object.entries(N2).map(([k, n]) => { const f = l => l.find(x => x.name === k)?.leaders?.[0], a = f(H), b = f(K); return a && b ? `<div class="ak"><div class="o"><b class="sn">${e(a.displayValue)}</b><div>${e(a.athlete.displayName)}</div></div><div></div><div class="o d2"><b class="sn">${e(b.displayValue)}</b><div>${e(b.athlete.displayName)}</div></div><small style="grid-column:1/4;text-align:center">${n}</small></div>` : ''; }).join('');
  return s ? `<h2>Maçın öne çıkanları</h2><div style="background:var(--kat)">${s}</div>` : '';
}
const DER = p => /^G/.test(p) ? 0 : /^DM/.test(p) ? 2 : /B|^CD|^D|^SW/.test(p) ? 1 : /^AM/.test(p) ? 4 : /^(LW|RW)/.test(p) ? 5 : /M/.test(p) ? 3 : 6, YAN = p => /^L|-L$/.test(p) ? (/^L/.test(p) ? -2 : -1) : /^R|-R$/.test(p) ? (/^R/.test(p) ? 2 : 1) : 0;
const oyStat = (o, n) => +(o.stats?.find(s => s.name === n)?.value || 0);
const rozet = o => { const g = oyStat(o, 'totalGoals'), r = [g ? ik('top') + (g > 1 ? `<em>${g}</em>` : '') : '', oyStat(o, 'redCards') ? '<i class="kart"></i>' : oyStat(o, 'yellowCards') ? '<i class="kart s"></i>' : '', o.subbedOut ? ik('degis') : ''].join(''); return r ? `<span class="rzt">${r}</span>` : ''; };
function mKadro(d, m, j) {
  const R = k => j.rosters.find(r => r.homeAway === (k === 'h' ? 'home' : 'away')) || j.rosters[k === 'h' ? 0 : 1], r = R(d.kt), l = r.roster || [], on = l.filter(o => o.starter), ye = l.filter(o => !o.starter);
  const dg = `<div class="segm">${['h', 'a'].map(k => `<button data-a="kadroTaraf:${k}" aria-pressed="${k === d.kt}">${e(m[k].n)}</button>`).join('')}</div>`; let s = '';
  if (r.formation && on.length === 11) {
    const k = on.find(o => /^G/.test(o.position?.abbreviation)) || on[0], di = on.filter(o => o !== k).sort((a, b) => DER(a.position.abbreviation) - DER(b.position.abbreviation)), hat = [[k]]; for (const n of r.formation.split('-').map(Number)) hat.push(di.splice(0, n).sort((a, b) => YAN(a.position.abbreviation) - YAN(b.position.abbreviation)));
    s = `<p class="ack" style="text-align:center;margin:auto">Diziliş ${r.formation}</p><div class="dizilis ${d.kt === 'a' ? 'dep' : ''}">${hat.map(h => `<div class="sr">${h.map(o => `<button class="oy" data-a="oyuncu:${o.athlete.id}:${m.lig.s}"><i class="forma" style="font-style:normal">${e(o.jersey)}</i><span>${e((o.athlete.shortName || o.athlete.displayName).replace(/^\S\. /, ''))}</span>${rozet(o)}</button>`).join('')}</div>`).join('')}</div>`;
  }
  const sat = o => { const dk = o.plays?.find(p => p.substitution)?.clock?.displayValue; return `<button class="satir" data-a="oyuncu:${o.athlete.id}:${m.lig.s}"><span class="no">${e(o.jersey || '')}</span><span><b>${e(o.athlete.displayName)}</b>${o.subbedIn || o.subbedOut ? `<small>${o.subbedIn ? `Oyuna girdi ${dk || ''}` : `Oyundan çıktı ${dk || ''}`}</small>` : ''}</span>${[...Array(oyStat(o, 'totalGoals'))].map(() => ik('top')).join('')}${oyStat(o, 'yellowCards') ? '<i class="kart s"></i>' : ''}${oyStat(o, 'redCards') ? '<i class="kart"></i>' : ''}</button>`; };
  if (!l.length) return dg + bosluk('Kadro açıklanmadı', 'Kadrolar genellikle maçtan bir saat önce açıklanır.');
  return dg + s + (s ? '' : `<h2>İlk 11</h2>${on.map(sat).join('')}`) + (ye.length ? `<h2>Yedekler</h2>${ye.map(sat).join('')}` : '');
}
const sahaYer = d => `<h2>${d.m.st === 'in' ? 'Canlı saha' : 'Maçı sahada izle'}</h2><div id="cs-yer"></div>${d.ol.filter(o => o.gercek).length < 4 ? '<p class="ack" style="padding-top:10px">Bu maçta olayların sahadaki yeri yayınlanmıyor; topun hareketi temsilidir.</p>' : ''}`;
// Saha öğesi sayfa yenilense de aynı kalır ki animasyon kesilmesin
function sahaTak(d) { const y = $('#cs-yer', d.ic); if (!y) return; d.saha ||= new Saha(d.m); y.replaceWith(d.saha.el); d.saha.veri(d.ol, d.m); }
function mAnlatim(d, m, j) { const l = (j.commentary || []).map(x => ({ dk: x.time?.displayValue || '', t: anlat(x, m.h.n, m.a.n), o: ['gol', 'kk', 'kirmizi', 'penk'].includes(olayTur(x.play?.type?.type)) })).filter(x => x.t).reverse(); return `<div style="background:var(--kat);margin-top:10px">${l.map(x => `<div class="anl ${x.o ? 'on' : ''}"><b>${e(x.dk.replace(/'\+(\d+)'?/, "+$1'"))}</b><span>${e(x.t)}</span></div>`).join('')}</div>`; }
function sonBes(j, id) { return (j.lastFiveGames || []).find(x => String(x.team.id) === id)?.events || []; }
function formKars(m, j) { const f = i => sonBes(j, i).map(x => x.gameResult).join(''), a = f(m.h.id), b = f(m.a.id); return a || b ? `<h2>Form durumu</h2>${[[m.h, a], [m.a, b]].map(([t, x]) => `<button class="satir" data-a="takim:${t.id}:${m.lig.s}">${img(t.logo, 72, '', t.n)}<span><b>${e(t.n)}</b></span>${form(x)}</button>`).join('')}` : ''; }
function mGecmis(d, m, j) {
  const ev = (j.seasonseries || []).flatMap(s => s.events || []).filter(x => String(x.id) !== m.id && (x.statusType?.completed ?? x.status === 'post')).sort((a, b) => new Date(b.date) - new Date(a.date)); let g = 0, b = 0, y = 0;
  const l = ev.map(x => { const h = x.competitors.find(c => c.homeAway === 'home'), a = x.competitors.find(c => c.homeAway === 'away'), z = String(h.team.id) === m.h.id ? +h.score - +a.score : +a.score - +h.score; z > 0 ? g++ : z < 0 ? y++ : b++; return `<button class="satir" data-a="mac:${x.id}"><span class="no" style="width:74px;font-size:13px;text-align:left">${gunAy(x.date)}<br>${new Date(x.date).getFullYear()}</span><span>${e(ad(h.team.displayName))}<br>${e(ad(a.team.displayName))}</span><b class="dg" style="text-align:right;font-size:17px">${e(h.score)}<br>${e(a.score)}</b></button>`; }).join('');
  const son = t => { const x = sonBes(j, t.id); return x.length ? `<h2>${e(t.n)}, son maçlar</h2>${x.map(s => `<button class="satir" data-a="mac:${s.id}">${img(s.opponent?.logo || s.opponentLogo, 72)}<span><b>${e(ad(s.opponent?.displayName))}</b><small>${gunAy(s.gameDate)}, ${String(s.homeTeamId) === t.id ? 'iç saha' : 'deplasman'}</small></span><b class="dg" style="font-size:17px">${e(s.homeTeamScore)}-${e(s.awayTeamScore)}</b>${form(s.gameResult)}</button>`).join('')}` : ''; };
  return (ev.length ? `<h2>Aralarındaki maçlar</h2><div class="ozl"><div><b>${g}</b>${e(m.h.n)}</div><div><b>${b}</b>Berabere</div><div><b>${y}</b>${e(m.a.n)}</div></div>${l}` : '<h2>Aralarındaki maçlar</h2><div class="kutu">Kayıtlı bir geçmiş maç bulunamadı.</div>') + son(m.h) + son(m.a);
}
function mPuan(d, m, j) { return j.standings.groups.map(g => tablo(A.tabloSatir(g.standings?.entries), { sec: [m.h.id, m.a.id], slug: m.lig.s, ad: j.standings.groups.length > 1 ? ASAMA(g.header || '') : '' })).join(''); }

function tablo(r, { sec = [], slug, ad: b = '', basket, can = {} } = {}) {
  const z = new Map(); r.forEach(x => x.not && z.set(BOLGE(x.not), x.renk)); const bs = basket ? ['O', 'G', 'M', 'Av', '%'] : ['O', 'G', 'B', 'M', 'Av', 'P'];
  return `${b ? `<h2>${e(b)}</h2>` : '<div style="height:10px"></div>'}<table class="tb"><thead><tr><th class="sr"></th><th>Takım</th>${bs.map((x, i) => `<th class="${i && i < 4 && !basket ? 'g3' : ''}">${x}</th>`).join('')}</tr></thead><tbody>${r.map((x, i) => `<tr class="${sec.includes(x.id) || favTakim(x.id) ? 'sec' : ''}" ${basket ? '' : `data-a="takim:${x.id}:${slug}"`}><td class="sr" style="${x.renk ? `--b:${e(x.renk)}` : ''}">${x.sira || i + 1}</td><td><div class="tm">${img(x.logo, 48, '', x.n)}<span>${e(x.n)}</span>${can[x.id] ? `<span class="canr">${can[x.id]}</span>` : ''}</div></td><td>${x.o}</td><td class="g3">${x.g}</td>${basket ? '' : `<td class="g3">${x.b}</td>`}<td class="g3">${x.m}</td><td>${x.av}</td><td>${x.p}</td></tr>`).join('')}</tbody></table>${z.size ? `<div class="anah">${[...z].map(([n, c]) => `<span><i style="background:${e(c)}"></i>${e(n)}</span>`).join('')}</div>` : ''}`;
}

// Basketbol maçı
async function basketHtml(d) {
  const x = await A.basketDetay(d.m.id), m = x.m; m.h.n = d.m.h.n || m.h.n; m.a.n = d.m.a.n || m.a.n; d.m = m; M.set(m.id, m); d.ad = m.lig.n;
  const s = [['ozet', 'Özet'], ...(x.ist.length ? [['ist', 'İstatistik']] : []), ...(x.h.length ? [['oyn', 'Oyuncular']] : [])]; if (!s.some(k => k[0] === d.sek)) d.sek = 'ozet'; let b;
  if (d.sek === 'ist') b = `<div style="background:var(--kat);margin-top:10px">${x.ist.map(([n, p, r]) => istSat(n, String(p), String(r))).join('')}</div>`;
  else if (d.sek === 'oyn') b = ['h', 'a'].map(k => `<h2>${e(m[k].n)}</h2><table class="tb"><thead><tr><th class="sr"></th><th>Oyuncu</th><th>Dk</th><th>Rib</th><th>Ast</th><th>Sayı</th></tr></thead><tbody>${x[k].map((o, i) => `<tr><td class="sr">${i + 1}</td><td>${e(o.n)}</td><td>${e(o.dk)}</td><td>${e(o.r)}</td><td>${e(o.a)}</td><td>${e(o.s)}</td></tr>`).join('')}</tbody></table>`).join('');
  else { const n = Math.max(m.h.q.length, m.a.q.length); b = (n ? `<h2>Çeyrekler</h2><table class="tb"><thead><tr><th class="sr"></th><th>Takım</th>${[...Array(n)].map((_, i) => `<th>${i < 4 ? i + 1 : 'Uz'}</th>`).join('')}<th>Top.</th></tr></thead><tbody>${['h', 'a'].map(k => `<tr><td class="sr"></td><td>${e(m[k].n)}</td>${[...Array(n)].map((_, i) => `<td>${m[k].q[i] ?? ''}</td>`).join('')}<td>${m[k].s}</td></tr>`).join('')}</tbody></table>` : '') + `<h2>Maç bilgisi</h2><div class="satir"><span><small>Başlama</small>${uzunGun(m.t)}, ${saat(m.t)}</span></div>${m.yer ? `<div class="satir"><span><small>Salon</small>${e(m.yer)}</span></div>` : ''}`; }
  return macBas(m) + sekmeler(d, s) + b;
}

// ---------------------------------------------------------------- Lig, takım, oyuncu
function ligSayfa(s, sp = 'futbol') {
  const L = sp === 'basket' ? A.BLIG[s] : A.SLUG[s]; if (s[0] === 'i' && !L) return iddaaLig(s); if (!L) return tost('Bu ligin sayfası yok');
  const d = { tur: 'lig', sek: sp === 'basket' || L.p ? 'puan' : 'mac', ad: L.n, ay: new Date(new Date().setDate(1)), sn: () => 45 };
  if (sp === 'futbol') d.sag = () => `<button class="yl" data-a="ligYildiz:${s}" aria-pressed="${D.lig.includes(s)}" aria-label="Ligi üste sabitle">${ik('yildiz')}</button>`;
  if (L.tff) return tffLigSayfa(d, L);
  const gunlu = l => { const g = new Map(); for (const m of l) { const k = gunKey(m.t); if (!g.has(k)) g.set(k, []); g.get(k).push(m); } return [...g.values()].map(x => `<h2 ${gunFark(x[0].t) >= 0 ? 'data-ileri' : ''}>${uzunGun(x[0].t)}</h2><section class="lig" style="margin:0">${x.map(m => macSatir(m)).join('')}</section>`).join(''); };
  const ayBas = () => `<div class="ligb" style="padding:0 4px"><button class="ac" data-a="ay:-1" aria-label="Önceki ay">${ik('geri')}</button><b style="flex:1;text-align:center">${ayYil(d.ay)}</b><button class="ac" data-a="ay:1" aria-label="Sonraki ay">${ik('ileri')}</button></div>`;
  d.html = async () => {
    const t = sekmeler(d, sp === 'basket' ? [['puan', 'Puan durumu'], ['mac', 'Maçlar']] : [...(L.p ? [['puan', 'Puan durumu']] : []), ['mac', 'Maçlar'], ['kral', 'Krallık'], ['tak', 'Takımlar']]);
    if (d.sek === 'mac') { const k = gunKey(d.ay).slice(0, 6); let l; if (sp === 'basket') l = s === 'nba' ? await A.gunBasket(bugun()).then(x => x.filter(m => m.lig.s === 'nba')) : (await A.elSezon(s)).filter(m => gunKey(m.t).slice(0, 6) === k); else l = await A.ligMaclari(s, k, 40); l = tut(l).sort((a, b) => new Date(a.t) - new Date(b.t)); return t + (s === 'nba' ? '' : ayBas()) + (l.length ? gunlu(l) : bosluk(s === 'nba' ? 'Bugün NBA maçı yok' : 'Bu ay maç yok', s === 'nba' ? 'Diğer günler için Maçlar sekmesinden tarih seç.' : 'Oklarla başka bir aya geçebilirsin.')); }
    if (d.sek === 'kral') { d.kr ||= 'gol'; const k = await A.krallik(s).catch(() => ({ gol: [], asist: [] })); return t + `<div class="segm">${[['gol', 'Gol'], ['asist', 'Asist']].map(([x, n]) => `<button data-a="kral:${x}" aria-pressed="${x === d.kr}">${n}</button>`).join('')}</div>` + (k[d.kr].length ? k[d.kr].map((o, i) => `<button class="satir" data-a="oyuncu:${o.id}:${s}"><span class="no">${i && k[d.kr][i - 1].v === o.v ? '' : i + 1}</span>${img(o.logo, 72)}<span><b>${e(o.n)}</b><small>${e(o.t)}${o.mac ? `, ${o.mac} maç` : ''}</small></span><b class="dg">${o.v}</b></button>`).join('') : bosluk('Krallık listesi yok', 'Bu organizasyon için veri henüz yayınlanmadı.')); }
    if (d.sek === 'tak') { const k = (await A.takimlar(s)).sort((a, b) => a.n.localeCompare(b.n, 'tr')); return t + k.map(x => `<button class="satir" data-a="takim:${x.id}:${s}">${img(x.logo, 72, '', x.n)}<span><b>${e(x.n)}</b></span>${ik('ileri')}</button>`).join(''); }
    const g = sp === 'basket' ? await A.basketPuan(s) : await A.puan(s), can = {}; if (sp === 'futbol') (await gunF(bugun()).catch(() => [])).filter(m => m.lig.s === s && m.st === 'in').forEach(m => { can[m.h.id] = `${m.h.s}-${m.a.s}`; can[m.a.id] = `${m.a.s}-${m.h.s}`; });
    return t + (g.length ? g.map(x => tablo(x.r, { slug: s, ad: g.length > 1 ? x.n : '', basket: sp === 'basket', can })).join('') : bosluk('Puan durumu yok', 'Bu organizasyon eleme usulüyle oynanıyor olabilir.'));
  };
  d.sonra = () => { if (d.sek === 'mac' && !d.kay) { d.kay = true; const x = $('[data-ileri]', d.ic); if (x) d.ic.scrollTop = x.offsetTop - d.ic.offsetTop - 56; } };
  sayfa(d);
}
function takimSayfa(id, s, sp) {
  if (id[0] === 't') return tffTakim(id, s); if (sp === 'basket' || /^[EU][A-Z]/.test(id)) return basketTakim(id);
  const t0 = D.takim.find(t => t.id === id) || {}; const d = { tur: 'takim', id, sek: 'mac', ad: '', sn: () => 60 }; let slug = s && s !== 'all' ? s : t0.s;
  d.sag = () => `<button class="yl" data-a="takimYildiz" aria-pressed="${favTakim(id)}" aria-label="Takımı favorilere ekle">${ik('yildiz')}</button>`;
  d.html = async () => {
    const f = await A.takimFikstur(id), T = f.t, l = tut(f.l); const ml = l.find(m => A.SLUG[m.lig.s]?.p && !/uefa|fifa|friendly/.test(m.lig.s)); if (!slug || /uefa|fifa|friendly|cup|fa$|copa|pokal|coppa|coupe/.test(slug)) slug = ml?.lig.s || slug || 'all';
    const y = l[0] && (l[0].h.id === id ? l[0].h : l[0].a) || {}; d.t = { id, n: ad(T.displayName) || y.n || t0.n || '', logo: T.logo || T.logos?.[0]?.href || y.logo || t0.logo || '', s: slug }; d.ad = '';
    const bit = l.filter(m => m.st === 'post' && !m.iptal), sf = bit.slice(-5).reverse().map(m => { const b = m.h.id === id; return m.h.kaz === m.a.kaz ? 'D' : (b ? m.h.kaz : m.a.kaz) ? 'W' : 'L'; }).join('');
    const bas = `<div class="saha"><div class="kim">${img(d.t.logo, 168, '', d.t.n)}<div><h1>${e(d.t.n)}</h1><p>${e([T.standingSummary && sira(T.standingSummary), T.recordSummary && `${T.recordSummary} (G-B-M)`].filter(Boolean).join(', ') || A.SLUG[slug]?.n || '')}</p>${form(sf)}</div></div></div>`;
    const st = sekmeler(d, [['mac', 'Maçlar'], ['kadro', 'Kadro'], ['puan', 'Puan durumu'], ['haber', 'Haberler']]); let b = '';
    if (d.sek === 'mac') { const gel = l.filter(m => m.st !== 'post'), k = (n, x) => x.length ? `<h2>${n}</h2><section class="lig" style="margin:0">${x.map(m => macSatir({ ...m, not: m.lig.n }, true)).join('')}</section>` : ''; b = k('Fikstür', gel.slice(0, d.hep ? 99 : 6)) + (gel.length > 6 && !d.hep ? '<div style="padding:12px 16px"><button class="dgm ik tam" data-a="hepsi">Tüm fikstürü göster</button></div>' : '') + k('Sonuçlar', bit.reverse()); if (!b) b = bosluk('Maç bulunamadı', 'Bu takım için yayınlanmış fikstür yok.'); }
    else if (d.sek === 'kadro') { const k = await A.kadro(id, slug).catch(() => []); b = k.length ? ['G', 'D', 'M', 'F'].map(p => { const x = k.filter(o => o.mv === p); return x.length ? `<h2>${{ G: 'Kaleciler', D: 'Defans', M: 'Orta saha', F: 'Forvet' }[p]}</h2>${x.sort((a, b) => +a.no - +b.no).map(o => `<button class="satir" data-a="oyuncu:${o.id}:${slug}"><span class="no">${e(o.no)}</span>${o.flag ? img(o.flag, 48) : ''}<span><b>${e(o.n)}</b><small>${[o.yas && `${o.yas} yaş`, o.mac && `${o.mac} maç`, o.gol && `${o.gol} gol`, o.asist && `${o.asist} asist`].filter(Boolean).join(', ')}</small></span></button>`).join('')}` : ''; }).join('') : bosluk('Kadro bilgisi yok', 'Bu takımın kadrosu yayınlanmadı.'); }
    else if (d.sek === 'puan') { const g = (await A.puan(slug).catch(() => [])), x = g.filter(q => q.r.some(r => r.id === id)); b = x.length ? x.map(q => tablo(q.r, { sec: [id], slug })).join('') : bosluk('Puan durumu yok', 'Takım şu an bir lig tablosunda yer almıyor.'); }
    else { const h = await A.haberler(); kutuk = h; const x = h.filter(q => norm(q.b + ' ' + q.o).includes(norm(d.t.n))); b = x.length ? x.map(q => `<button class="hb ${q.img ? '' : 'yok'}" data-a="haber:${h.indexOf(q)}"><span><b>${e(q.b)}</b><small>${q.k}, ${once(q.t)}</small></span>${q.img ? `<img src="${e(q.img)}" alt="" loading="lazy">` : ''}</button>`).join('') : bosluk('Yeni haber yok', `Son günlerde ${e(d.t.n)} ile ilgili haber yayınlanmadı.`); }
    return bas + st + b;
  };
  sayfa(d);
}
// ---------------------------------------------------------------- Türkiye alt ligleri (TFF)
const fixSat = (x, slug) => { M.has(x.id) || M.set(x.id, { id: x.id, sp: 'futbol', lig: A.SLUG[slug], t: 0, saatYok: true, st: x.s ? 'post' : 'pre', y: x.s ? 'MS' : '', h: { id: x.hid, n: x.h, s: x.s?.[0] ?? null }, a: { id: x.aid, n: x.a, s: x.s?.[1] ?? null }, ol: [], not: '' }); return `<button class="satir fx" data-a="mac:${x.id}"><span>${e(x.h)}</span><b class="dg">${x.s ? x.s.join('-') : '–'}</b><span>${e(x.a)}</span></button>`; };
function tffLigSayfa(d, L) {
  d.sek = 'puan';
  d.html = async () => {
    const g = await T.tffLig(L.s); d.gr = Math.min(d.gr || 0, g.length - 1); const x = g[d.gr], t = sekmeler(d, [['puan', 'Puan durumu'], ['mac', 'Maçlar']]) + (g.length > 1 ? `<div class="segm">${g.map((q, i) => `<button data-a="tffGrup:${i}" aria-pressed="${i === d.gr}">${e(q.n)}</button>`).join('')}</div>` : '');
    if (d.sek === 'puan') return t + (x.r.length ? tablo(x.r, { slug: L.s }) : bosluk('Puan durumu yok', 'TFF henüz yayınlamadı.'));
    const ilk = x.hafta.findIndex(h => h.l.some(m => !m.s)), sim = ilk < 0 ? x.hafta.length - 1 : Math.max(0, ilk); d.hf ??= sim; d.hf = Math.max(0, Math.min(x.hafta.length - 1, d.hf)); const h = x.hafta[d.hf]; if (!h) return t + bosluk('Fikstür yok', 'TFF henüz yayınlamadı.');
    const hm = L.s === 'tff.1' || L.s === 'tff.k1' ? tut(await T.tffHafta(L.s).catch(() => [])) : [], hep = h.l.every(m => hm.some(q => q.id === m.id));
    return t + `<div class="ligb" style="padding:0 4px"><button class="ac" data-a="hafta:-1" aria-label="Önceki hafta">${ik('geri')}</button><b style="flex:1;text-align:center">${h.no}. hafta</b><button class="ac" data-a="hafta:1" aria-label="Sonraki hafta">${ik('ileri')}</button></div>` + (hep ? `<section class="lig" style="margin:0">${h.l.map(m => macSatir(hm.find(q => q.id === m.id), true)).join('')}</section>` : h.l.map(m => fixSat(m, L.s)).join(''));
  };
  sayfa(d);
}
function tffTakim(id, s) {
  const d = { tur: 'takim', id, sek: 'mac', ad: '', sn: () => 120, sag: () => `<button class="yl" data-a="takimYildiz" aria-pressed="${favTakim(id)}" aria-label="Takımı favorilere ekle">${ik('yildiz')}</button>` }; const L = A.SLUG[s]; if (!L?.tff) return;
  d.html = async () => {
    const g = (await T.tffLig(s)).find(x => x.r.some(r => r.id === id)), r = g.r.find(x => x.id === id), l = g.hafta.flatMap(h => h.l.filter(m => m.hid === id || m.aid === id).map(m => ({ ...m, no: h.no }))), b = l.filter(m => m.s), f = b.slice(-5).reverse().map(m => { const x = m.s[0] - m.s[1], z = m.hid === id ? x : -x; return z > 0 ? 'W' : z < 0 ? 'L' : 'D'; }).join(''); d.t = { id, n: r.n, logo: '', s }; tut(await T.tffHafta(s).catch(() => []));
    const k = (n, x) => x.length ? `<h2>${n}</h2>${x.map(m => fixSat(m, s)).join('')}` : '';
    return `<div class="saha"><div class="kim"><i class="forma" style="font-style:normal">${e(r.n[0])}</i><div><h1>${e(r.n)}</h1><p>${e(L.n)} ${g.n ? e(g.n) + ', ' : ''}${r.sira}. sırada</p>${form(f)}</div></div></div>${sekmeler(d, [['mac', 'Maçlar'], ['puan', 'Puan durumu']])}` + (d.sek === 'puan' ? tablo(g.r, { sec: [id], slug: s }) : k('Sıradaki maçlar', l.filter(m => !m.s).slice(0, 6)) + k('Sonuçlar', b.slice().reverse()));
  };
  sayfa(d);
}
async function canliTaze(m) { const l = await T.iddaa(15).catch(() => []), x = l.find(q => q.i === m.iid); if (!x) return m; m = { ...m, h: { ...m.h }, a: { ...m.a }, or: x.or || m.or, idc: x.c || m.idc }; if (x.c) { m.st = 'in'; m.y = x.c.y; m.dk = x.c.dk; m.h.s = x.c.h; m.a.s = x.c.a; m.h.kk = x.c.ih.kirmizi; m.a.kk = x.c.ia.kirmizi; } return m; }
const idIst = m => m.idc ? `<h2>Canlı istatistik</h2><div style="background:var(--kat)">${[['Korner', 'korner'], ['Sarı kart', 'sari'], ['Kırmızı kart', 'kirmizi'], ['İlk yarı golü', 'iy']].map(([n, k]) => istSat(n, String(m.idc.ih[k]), String(m.idc.ia[k]))).join('')}</div>` : '';
// Konumsuz kaynaklarda sahadaki olaylar iki yenileme arasındaki farktan çıkarılır
function farkOlay(d, m) {
  const c = m.idc; d.ol ||= []; if (!c) return; const o = d.onc; d.onc = { ...c }; if (!o) return; const ekle = (t, ev, metin) => { const n = d.ol.length, y = 22 + (n * 37) % 60, p = { gol: [[88, y], [101.5, 50]], korner: [[99.5, n % 2 ? 2 : 98], [90, 50]], sari: [[45, y]], kirmizi: [[45, y]] }[t].map(([a, b]) => ev ? [a, b] : [100 - a, 100 - b]); d.ol = [...d.ol, { i: n, id: 'f' + n, t, ev, gercek: false, sn: m.dk, per: 1, dk: m.y, a: p[0], b: p[1] || null, metin }]; };
  for (const [k, ev, T2] of [['h', true, m.h.n], ['a', false, m.a.n]]) { const i = 'i' + k; if (c[k] > o[k]) ekle('gol', ev, `Gol! ${T2} ağları buldu.`); if (c[i].korner > o[i].korner) ekle('korner', ev, `${T2} korner kullanacak.`); if (c[i].sari > o[i].sari) ekle('sari', ev, `${T2} sarı kart gördü.`); if (c[i].kirmizi > o[i].kirmizi) ekle('kirmizi', ev, `${T2} kırmızı kart gördü.`); }
}
const canliYer = d => d.m.st === 'in' ? '<h2>Canlı saha</h2><div id="cs-yer"></div><p class="ack" style="padding-top:10px">Gol, korner ve kartlar geldikçe sahada canlanır. Topun hareketi temsilidir.</p>' : '';
async function iddaaHtml(d) {
  const m = d.m = await canliTaze(d.m); M.set(m.id, m); farkOlay(d, m); d.ad = m.lig.n; const s = [['ozet', 'Özet'], ...oranSek(m)]; if (!s.some(x => x[0] === d.sek)) d.sek = 'ozet';
  return macBas(m) + sekmeler(d, s) + (d.sek === 'oran' ? await oranHtml(d, m) : (m.st === 'pre' ? tahminHtml(m) : '') + canliYer(d) + idIst(m) + `<h2>Maç bilgisi</h2><div class="satir"><span><small>Başlama</small>${uzunGun(m.t)}, ${saat(m.t)}</span></div>`);
}
async function tffHtml(d) {
  const x = await T.tffMacDetay(d.m.id); let m = { ...d.m, lig: A.SLUG[x.slug] || d.m.lig, t: x.t || d.m.t, saatYok: x.saatYok && !x.t, yer: x.stat, h: { ...d.m.h, n: x.h.n || d.m.h.n }, a: { ...d.m.a, n: x.a.n || d.m.a.n } }; if (m.iid) m = await canliTaze(m); d.m = m; M.set(m.id, m); if (D.mac[m.id]) { D.mac[m.id] = m; yaz(); } d.ad = m.lig.n; farkOlay(d, m); tahminBak(m);
  const dk = s => { const [a, b] = s.split('+').map(parseFloat); return (a || 0) + (b || 0) / 100; }, ev = []; for (const [k, h] of [['h', true], ['a', false]]) { x[k].gol.forEach(g => ev.push({ t: 'gol', h: g.tip === 'K' ? h : h, ...g })); x[k].kart.forEach(g => ev.push({ t: 'sari', h, ...g })); x[k].gir.forEach(g => ev.push({ t: 'degis', h, ...g, cik: x[k].cik.filter(c => c.dk === g.dk)[x[k].gir.filter(q => q.dk === g.dk).indexOf(g)]?.kim })); }
  ev.sort((a, b) => dk(a.dk) - dk(b.dk)); let p = 0, q = 0; const olay = ev.map(o => { if (o.t === 'gol') o.h ? p++ : q++; const tip = { P: 'penaltı', K: 'kendi kalesine', H: 'kafa golü' }[o.tip]; return `<div class="ak"><div class="o ${o.h ? '' : 'd2'}">${o.t === 'gol' ? `<span class="sn">${p}-${q}</span>${ik('top')}` : o.t === 'sari' ? '<i class="kart s"></i>' : ik('degis')}<div>${e(o.kim)}${o.t === 'degis' && o.cik ? `<small>${e(o.cik)} çıktı</small>` : tip ? `<small>${tip}</small>` : ''}</div></div><div class="d" style="grid-row:1;grid-column:2">${e(o.dk)}</div></div>`; }).join('');
  const s = [['ozet', 'Özet'], ...(x.h.ilk.length ? [['kadro', 'Kadro']] : []), ...oranSek(m), ['puan', 'Puan durumu']]; if (!s.some(y => y[0] === d.sek)) d.sek = 'ozet'; let b;
  const gs = k => x[k].gol.map(g => `${e(g.kim)} ${g.dk}`).join('<br>'), bas = macBas(m, x.h.gol.length + x.a.gol.length ? `<div class="golcu"><div>${gs('h')}</div><div>${gs('a')}</div></div>` : '') + sekmeler(d, s);
  if (d.sek === 'oran') b = await oranHtml(d, m);
  else if (d.sek === 'puan') { const g = await T.tffLig(m.lig.s); b = g.filter(y => y.r.some(r => r.id === m.h.id)).map(y => tablo(y.r, { sec: [m.h.id, m.a.id], slug: m.lig.s })).join(''); }
  else if (d.sek === 'kadro') { const z = x[d.kt], o = l => l.map(y => `<div class="satir"><span class="no">${e(y.no)}</span><span><b>${e(y.n)}</b></span></div>`).join(''); b = `<div class="segm">${['h', 'a'].map(k => `<button data-a="kadroTaraf:${k}" aria-pressed="${k === d.kt}">${e(m[k].n)}</button>`).join('')}</div><h2>İlk 11</h2>${o(z.ilk)}<h2>Yedekler</h2>${o(z.ye)}${z.td ? `<h2>Teknik direktör</h2><div class="satir"><b>${e(z.td)}</b></div>` : ''}`; }
  else b = (m.st === 'pre' ? tahminHtml(m) : '') + canliYer(d) + idIst(m) + (olay ? `<h2>Maç olayları</h2><div style="background:var(--kat)">${olay}</div>` : '') + `<h2>Maç bilgisi</h2>${[['Başlama', m.t && !x.saatYok ? `${uzunGun(m.t)}, ${saat(m.t)}` : m.t ? uzunGun(m.t) : ''], ['Stat', x.stat], ['Hakem', x.hakem]].filter(y => y[1]).map(([n, v]) => `<div class="satir"><span><small>${n}</small>${e(v)}</span></div>`).join('')}`;
  return bas + b;
}

// ---------------------------------------------------------------- iddaa oranları (yalnızca bilgi, 18 yaş onayıyla)
const oranSek = m => m.iid && m.st !== 'post' ? [['oran', 'Oranlar']] : [];
const YAS = () => bosluk('iddaa oranları 18 yaş üstü içindir', 'Oranlar resmî iddaa bülteninden alınır ve yalnızca bilgi amaçlıdır. Tribüncep üzerinden bahis oynanmaz.', '<button class="dgm" data-a="yas">18 yaşından büyüğüm</button>');
const UYARI = '<p class="ack" style="padding-top:14px">Kaynak: resmî iddaa bülteni. Oranlar değişebilir. Bahis bağımlılık yapabilir, 18 yaşından küçükler oynayamaz.</p>';
const oranOnce = new Map();
/** Oran kutusu; değer değiştiyse yön oku ve kısa parlama gösterir */
function oranKutu(k, n, v) { const o = oranOnce.get(k); let y = ''; if (v && o && o.v !== v) { y = v > o.v ? 'art' : 'dus'; oranOnce.set(k, { v, y, t: Date.now() }); } else if (o && Date.now() - o.t < 9e4) y = o.y + ' eski'; else if (v) oranOnce.set(k, { v, y: '', t: 0 }); return `<span class="ok ${y}"><small>${e(n)}</small><b>${T.mbs(v)}</b></span>`; }
async function oranHtml(d, m) {
  if (!D.yas) return YAS(); const l = await T.marketler(m.iid).catch(() => []); if (!l.length) return bosluk('Oranlar şu an kapalı', 'Bülten güncellenince burada yeniden görünür.');
  return (d.hepOran ? l : l.slice(0, 12)).map(x => `<div class="mk"><div>${e(x.n)}</div><div class="oks">${x.o.map((o, i) => oranKutu(x.id + '_' + i, x.k === '1_1' || x.k === '4_4' ? { 1: 'Ev sahibi', 0: 'Beraberlik', 2: 'Deplasman' }[o.n] || o.n : o.n, o.v)).join('')}</div></div>`).join('') + (l.length > 12 && !d.hepOran ? `<div style="padding:12px 16px"><button class="dgm ik tam" data-a="hepOran">Tüm seçenekleri göster (${l.length})</button></div>` : '') + UYARI;
}
function bultenSayfa() {
  const d = { tur: 'bulten', ad: 'iddaa oranları', sek: 'bugun', sn: () => 30 };
  d.html = async () => {
    if (!D.yas) return YAS(); const l = (await T.iddaa(25)).filter(x => x.or && (d.sek === 'canli' ? x.c : !x.c && x.t > Date.now() && (d.sek === 'bugun' ? gunFark(x.t) === 0 : gunFark(x.t) > 0))).sort((a, b) => a.t - b.t), g = new Map(); for (const x of l) { const m = T.iddaaMac(x); M.has(m.id) && (m.ol = M.get(m.id).ol); M.set(m.id, m); if (!g.has(x.ci)) g.set(x.ci, { lig: m.lig, p: x.lig?.p ?? 9e9, l: [] }); g.get(x.ci).l.push([m, x]); }
    return sekmeler(d, [['bugun', 'Bugün'], ['canli', 'Canlı'], ['sonra', 'Sonraki günler']]) + (l.length ? [...g.values()].sort((a, b) => a.lig.o - b.lig.o || a.p - b.p).map(x => `<section class="lig"><div class="ligb"><span class="ad">${ligLogo(x.lig)}<span><b>${e(x.lig.n)}</b></span></span></div>${x.l.map(([m, q]) => `<button class="bl ${m.st === 'in' ? 'can' : ''}" data-a="macOran:${m.id}"><span class="bz">${m.st === 'in' ? `${e(m.y)} <b>${m.h.s}-${m.a.s}</b>` : `${gunFark(m.t) ? gunAy(m.t) + ' ' : ''}${saat(m.t)}`}</span><span class="bt">${e(m.h.n)} - ${e(m.a.n)}</span><span class="oks">${['1', 'X', '2'].map((n, i) => oranKutu(m.id + n, n, q.or.o?.[i])).join('')}${q.or.au ? oranKutu(m.id + 'u', '2,5 üst', q.or.au[1]) : ''}${q.or.kg ? oranKutu(m.id + 'k', 'KG var', q.or.kg[0]) : ''}</span></button>`).join('')}</section>`).join('') + UYARI : bosluk(d.sek === 'canli' ? 'Canlı oran yok' : 'Bültende maç yok', 'Başka bir sekmeye bakabilirsin.'));
  };
  sayfa(d);
}
function iddaaLig(s) {
  const d = { tur: 'ilig', ad: '', sn: () => 40 };
  d.html = async () => { const l = (await T.iddaa()).filter(x => 'i' + x.ci === s && (x.c || x.t > Date.now())).sort((a, b) => a.t - b.t).map(T.iddaaMac); tut(l); d.ad = l[0]?.lig.n || 'Lig'; return l.length ? `<h2>Yaklaşan ve canlı maçlar</h2><section class="lig" style="margin:0">${l.map(m => macSatir(m, true)).join('')}</section>` : bosluk('Yaklaşan maç yok', 'Bu ligin maçları bültene girince burada görünür.'); };
  sayfa(d);
}
const sira = s => { const m = s.match(/^(\d+)\S* in (.*)$/); return m ? `${A.LIGLER.find(l => m[2].includes(l.n))?.n || ''} ${m[1]}. sırada`.trim() : ''; };
function basketTakim(id) {
  const d = { tur: 'btakim', ad: '', sn: () => 60 }; if (!/^[EU][A-Z]/.test(id)) return tost('NBA takım sayfaları henüz yok');
  d.html = async () => { const l = tut((await A.elSezon(id[0])).filter(m => m.h.id === id || m.a.id === id)).sort((a, b) => new Date(a.t) - new Date(b.t)), t = l[0].h.id === id ? l[0].h : l[0].a, b = l.filter(m => m.st === 'post'), g = b.filter(m => (m.h.id === id ? m.h : m.a).kaz).length, k = (n, x) => x.length ? `<h2>${n}</h2><section class="lig" style="margin:0">${x.map(m => macSatir(m, true)).join('')}</section>` : ''; return `<div class="saha"><div class="kim">${img(t.logo, 72, '', t.n)}<div><h1>${e(t.n)}</h1><p>${g} galibiyet, ${b.length - g} yenilgi</p></div></div></div>${k('Fikstür', l.filter(m => m.st !== 'post').slice(0, 8))}${k('Sonuçlar', b.slice().reverse())}`; };
  sayfa(d);
}
function oyuncuSayfa(id, s) {
  const d = { tur: 'oyuncu', ad: '', sn: () => 600 };
  d.html = async () => {
    const { a, o, b } = await A.oyuncu(id, s), i = Object.fromEntries((a.statsSummary?.statistics || []).map(x => [x.name, x.displayValue])), G = { 'starts-subIns': 'İlk 11 (yedek)', totalGoals: 'Gol', goalAssists: 'Asist', totalShots: 'Şut', shotsOnTarget: 'İsabetli şut', cleanSheet: 'Gol yemediği', saves: 'Kurtarış', goalsConceded: 'Yediği gol' };
    const boy = (a.displayHeight || '').match(/(\d+)' (\d+)/), kl = (a.displayWeight || '').match(/(\d+)/), dt = a.displayDOB?.split('/'), bi = [['Takım', ad(a.team?.displayName)], ['Mevki', MEVKI[a.position?.name] || a.position?.displayName], ['Ülke', ad(a.citizenship)], ['Doğum tarihi', dt?.length === 3 && tamTarih(new Date(+dt[2], dt[0] - 1, +dt[1])) + (a.age ? ` (${a.age} yaş)` : '')], ['Boy', boy && `${Math.round((+boy[1] * 12 + +boy[2]) * 2.54)} cm`], ['Kilo', kl && `${Math.round(kl[1] * .4536)} kg`]].filter(x => x[1]);
    const st = o.statistics, ix = n => st?.names?.indexOf(n), sez = (st?.splits || []).map(x => { const L = A.SLUG[x.leagueSlug]; return `<tr><td class="sr"></td><td>${e(L ? L.n : x.displayName)}</td><td>${x.stats[ix('starts')] ?? ''}</td><td>${x.stats[ix('totalGoals')] ?? ''}</td><td>${x.stats[ix('goalAssists')] ?? ''}</td><td>${x.stats[ix('totalShots')] ?? ''}</td></tr>`; }).join('');
    const gl = o.gameLog, gs = gl?.statistics?.[0], mm = gs?.events?.map(x => { const v = gl.events?.[x.eventId] || {}, q = n => x.stats[gs.names.indexOf(n)]; const g = +q('totalGoals') || 0, as = +q('goalAssists') || 0; return `<button class="satir" data-a="mac:${x.eventId}">${img(v.opponent?.logo, 72)}<span><b>${e(ad(v.opponent?.displayName) || 'Maç')}</b><small>${v.gameDate ? gunAy(v.gameDate) : ''}${v.score ? `, ${e(v.score)}` : ''}</small></span><small>${[g && `${g} gol`, as && `${as} asist`].filter(Boolean).join(', ') || (q('appearances') === 'Started' ? 'İlk 11' : q('appearances') ? 'Yedek' : '')}</small></button>`; }).join('');
    return `<div class="saha"><div class="kim"><i class="forma" style="font-style:normal">${e(a.jersey || '–')}</i><div><h1>${e(a.displayName)}</h1><p>${e([ad(a.team?.displayName), MEVKI[a.position?.name]].filter(Boolean).join(', '))}</p></div></div></div>${Object.keys(i).length ? `<div class="ozl">${Object.entries(G).filter(([k]) => i[k] != null).slice(0, 4).map(([k, n]) => `<div><b>${e(i[k])}</b>${n}</div>`).join('')}</div>` : ''}${mm ? `<h2>Son maçları</h2>${mm}` : ''}${sez ? `<h2>Bu sezon</h2><table class="tb"><thead><tr><th class="sr"></th><th>Organizasyon</th><th>İlk 11</th><th>Gol</th><th>Asist</th><th>Şut</th></tr></thead><tbody>${sez}</tbody></table>` : ''}<h2>Oyuncu bilgisi</h2>${bi.map(([n, v]) => `<div class="satir"><span><small>${n}</small>${e(v)}</span></div>`).join('')}${b.teamHistory?.length ? `<h2>Kariyeri</h2>${b.teamHistory.map(t => `<button class="satir" data-a="takim:${t.id}:all">${img(t.logo, 72, '', t.n)}<span><b>${e(ad(t.displayName))}</b><small>${e((t.seasons || '').replace('CURRENT', 'bugün'))}</small></span></button>`).join('')}` : ''}`;
  };
  sayfa(d);
}

// ---------------------------------------------------------------- Arama
function araSayfa() {
  const d = { tur: 'ara', ad: 'Ara', sn: () => 1e6 }; let z, no = 0;
  const bos = () => `<h2>Popüler ligler</h2>${A.LIGLER.slice().sort((a, b) => a.o - b.o).filter(l => ['tur.1', 'uefa.champions', 'eng.1', 'esp.1', 'ita.1', 'ger.1'].includes(l.s)).map(lS).join('')}`, lS = l => `<button class="satir" data-a="lig:${l.s}">${ligLogo(l)}<span><b>${e(l.n)}</b><small>${e(l.u)}</small></span></button>`;
  d.html = async () => `<div class="ara-k">${ik('ara')}<input id="q" type="search" placeholder="Takım, oyuncu veya lig" autocomplete="off" autocorrect="off" enterkeyhint="search"></div><div id="son">${bos()}</div>`;
  d.sonra = () => { const q = $('#q', d.ic), s = $('#son', d.ic); q.focus(); q.oninput = () => { clearTimeout(z); const v = q.value.trim(), n = ++no; if (v.length < 2) { s.innerHTML = bos(); return; } z = setTimeout(async () => { s.innerHTML = isk(5); try { const r = await A.ara(v); if (n !== no) return; const h = (r.takim.length ? `<h2>Takımlar</h2>${r.takim.map(t => `<button class="satir" data-a="takim:${t.id}:${t.s}">${img(t.logo, 72, '', t.n)}<span><b>${e(t.n)}</b><small>${e(A.SLUG[t.s]?.n || '')}</small></span></button>`).join('')}` : '') + (r.lig.length ? `<h2>Ligler</h2>${r.lig.map(lS).join('')}` : '') + (r.oyuncu.length ? `<h2>Oyuncular</h2>${r.oyuncu.map(o => `<button class="satir" data-a="oyuncu:${o.id}:${o.s}">${ik('forma')}<span><b>${e(o.n)}</b><small>${e(o.t)}</small></span></button>`).join('')}` : ''); s.innerHTML = h || bosluk('Sonuç yok', `“${e(v)}” için bir şey bulunamadı. Daha kısa yazmayı dene.`); } catch { if (n === no) s.innerHTML = bosluk('Arama yapılamadı', 'Bağlantını kontrol edip yeniden yaz.'); } }, 320); }; };
  sayfa(d);
}

// ---------------------------------------------------------------- Tahmin
const tPuan = t => t.s == null ? null : t.h === t.s[0] && t.a === t.s[1] ? 5 : Math.sign(t.h - t.a) !== Math.sign(t.s[0] - t.s[1]) ? 0 : t.h - t.a === t.s[0] - t.s[1] ? 3 : 2;
function tahminHtml(m) {
  const t = D.tahmin[m.id]; if (m.st !== 'pre') { if (!t) return ''; const p = tPuan(t); return `<h2>Tahminin</h2><div class="satir"><span><b>${t.h}-${t.a}</b><small>${p == null ? 'Maç bitince puanlanacak' : p === 5 ? 'Tam isabet' : p ? 'Sonucu bildin' : 'Tutmadı'}</small></span>${p == null ? '' : `<b class="dg">+${p}</b>`}</div>`; }
  if (m.iptal) return ''; const k = (x, v) => `<div><button data-a="tah:${m.id}:${x}:-1" aria-label="Azalt">−</button><b>${v ?? 0}</b><button data-a="tah:${m.id}:${x}:1" aria-label="Artır">+</button></div>`;
  return `<h2>Skor tahminin</h2><div class="kutu" id="thm"><div class="thm">${k('h', t?.h)}<span style="color:var(--soluk)">:</span>${k('a', t?.a)}</div><p class="ack" style="padding:12px 0 0;text-align:center;margin:auto">${t ? 'Kaydedildi. Maç başlayana kadar değiştirebilirsin.' : 'Tam skor 5, fark 3, doğru sonuç 2 puan.'}</p></div>`;
}
function tahminBak(m) { const t = D.tahmin[m.id]; if (t && m.st === 'post' && !m.iptal && t.s == null) { t.s = [+m.h.s, +m.a.s]; yaz(); } }
function tahminSayfa() {
  sayfa({ tur: 'tahmin', ad: 'Tahminlerim', sn: () => 60, html: async () => {
    const L = Object.entries(D.tahmin); await Promise.allSettled(L.filter(([, t]) => t.s == null && new Date(t.t) < Date.now() - 105 * 6e4).slice(0, 12).map(async ([id]) => { const j = await A.ozet(id), c = j.header.competitions[0]; tahminBak(A.mac({ id, uid: j.header.uid, date: c.date, competitions: [c] })); }));
    if (!L.length) return bosluk('Henüz tahmin yapmadın', 'Başlamamış bir maçı aç ve skor tahminini gir. Tam skor 5 puan.', '<button class="dgm" data-a="geri">Maçlara dön</button>');
    const p = L.map(x => tPuan(x[1])).filter(x => x != null); return `<div class="ozl"><div><b>${p.reduce((a, b) => a + b, 0)}</b>Toplam puan</div><div><b>${p.filter(x => x === 5).length}</b>Tam isabet</div><div><b>${p.length ? '%' + Math.round(p.filter(Boolean).length / p.length * 100) : '–'}</b>Başarı</div></div><div style="height:10px"></div>${L.sort((a, b) => new Date(b[1].t) - new Date(a[1].t)).map(([id, t]) => { const q = tPuan(t); return `<button class="satir" data-a="mac:${id}"><span><b>${e(t.ev)} - ${e(t.dep)}</b><small>Tahmin ${t.h}-${t.a}, ${t.s ? `sonuç ${t.s.join('-')}` : `${gunAd(t.t)} ${saat(t.t)}`}</small></span>${q == null ? '' : `<b class="dg" style="color:var(--${q ? 'iyi' : 'soluk'})">+${q}</b>`}</button>`; }).join('')}`;
  } });
}

// ---------------------------------------------------------------- Benim 11'im
const DIZ = ['4-2-3-1', '4-3-3', '4-4-2', '3-5-2', '3-4-3', '4-1-4-1', '5-3-2'];
const hatlar = () => [1, ...D.onbir.diz.split('-').map(Number)];
function onbirSayfa() {
  sayfa({ tur: 'onbir', ad: 'Benim 11\'im', sn: () => 1e6, sag: () => `<button class="ib" data-a="onbirPaylas" aria-label="Kadroyu paylaş">${ik('paylas')}</button><button class="ib" data-a="onbirSil" aria-label="Kadroyu temizle">${ik('cop')}</button>`, html: async () => {
    let i = 0; return `<div class="sporlar" style="padding-top:4px">${DIZ.map(x => `<button class="cip" data-a="diz:${x}" aria-pressed="${x === D.onbir.diz}">${x}</button>`).join('')}</div><div class="dizilis">${hatlar().map(n => `<div class="sr">${[...Array(n)].map(() => { const k = i++, o = D.onbir.oy[k]; return `<button class="oy" data-a="yer:${k}"><i class="forma ${o ? '' : 'bk'}" style="font-style:normal">${o ? e(o.no || '•') : '+'}</i><span>${o ? e(o.kisa) : 'Seç'}</span></button>`; }).join('')}</div>`).join('')}</div><p class="ack" style="padding-top:14px">Bir yere dokunup istediğin takımdan oyuncu seç. Kadron hazır olunca paylaş düğmesiyle görsel olarak gönder.</p>`;
  } });
}
async function yerSec(k, t, s) {
  t ||= D.onbirTakim || D.takim[0]; const pn = panel(`<h2>Oyuncu seç</h2>${isk(5)}`); if (!t) { const l = await A.takimlar('tur.1'); t = l[0]; } const lg = s || (A.SLUG[t.s] ? t.s : 'tur.1');
  const L = ['tur.1', 'eng.1', 'esp.1', 'ita.1', 'ger.1', 'fra.1', 'ned.1', 'por.1']; if (!L.includes(lg)) L.unshift(lg);
  try { const tk = (await A.takimlar(lg)).sort((a, b) => a.n.localeCompare(b.n, 'tr')); if (!tk.some(x => x.id === t.id)) t = tk[0]; D.onbirTakim = { ...t, s: lg }; yaz(); const o = await A.kadro(t.id, lg).catch(() => []), h = hatlar(); let hat = 0, c = 0; while (c + h[hat] <= k) c += h[hat++]; const mv = hat === 0 ? 'G' : hat === 1 ? 'D' : hat === h.length - 1 ? 'F' : 'M';
    if (!pn.isConnected) return; o.sort((a, b) => (b.mv === mv) - (a.mv === mv) || b.mac - a.mac); pn.dataset.k = k; panel.oy = o;
    pn.innerHTML = `<h2>Oyuncu seç</h2><div class="sporlar">${L.map(x => `<button class="cip" data-a="yerLig:${k}:${x}" aria-pressed="${x === lg}">${e(A.SLUG[x]?.n)}</button>`).join('')}</div><div class="sporlar">${tk.map(x => `<button class="cip" data-a="yerTakim:${k}:${x.id}:${lg}" aria-pressed="${x.id === t.id}">${e(x.n)}</button>`).join('')}</div>${o.map((p, i) => `<button class="satir" data-a="yerOy:${k}:${i}"><span class="no">${e(p.no)}</span><span><b>${e(p.n)}</b><small>${MEVKI[p.mv] || ''}</small></span></button>`).join('') || bosluk('Kadro yok', 'Başka bir takım seç.')}`;
    pn.querySelectorAll('.sporlar').forEach(x => $('[aria-pressed=true]', x)?.scrollIntoView({ inline: 'center', block: 'nearest' }));
  } catch { if (pn.isConnected) pn.innerHTML = `<h2>Oyuncu seç</h2>${bosluk('Takımlar yüklenemedi', 'Bağlantını kontrol edip yeniden dene.', `<button class="dgm" data-a="yer:${k}">Yeniden dene</button>`)}`; }
}
async function gorselPaylas(cv, metin, dosya) {
  const u = cv.toDataURL('image/png');
  try { if (A.yerel()) { const r = await A.eklenti('Filesystem', 'writeFile', { path: dosya, data: u.split(',')[1], directory: 'CACHE' }); await A.eklenti('Share', 'share', { title: 'Tribüncep', text: metin, files: [r.uri] }); } else { const a = document.createElement('a'); a.href = u; a.download = dosya; a.click(); } } catch (x) { if (!/cancel/i.test(x?.message || '')) tost('Görsel paylaşılamadı'); }
}
const tuval = (g, y) => { const c = document.createElement('canvas'); c.width = g; c.height = y; const x = c.getContext('2d'); x.textAlign = 'center'; x.textBaseline = 'middle'; return [c, x]; };
const yazT = (x, t, a, b, px, ag = 700, r = '#f7f5ec', en) => { x.font = `${ag} ${px}px Archivo, sans-serif`; x.fillStyle = r; while (en && x.measureText(t).width > en && px > 14) x.font = `${ag} ${px -= 2}px Archivo, sans-serif`; x.fillText(t, a, b); };
async function onbirGorsel() {
  await document.fonts.ready; const [c, x] = tuval(1080, 1350); for (let i = 0; i < 10; i++) { x.fillStyle = i % 2 ? '#186049' : '#135240'; x.fillRect(0, i * 135, 1080, 135); }
  x.strokeStyle = 'rgba(244,241,230,.4)'; x.lineWidth = 4; x.strokeRect(50, 130, 980, 1170); x.beginPath(); x.moveTo(50, 715); x.lineTo(1030, 715); x.stroke(); x.beginPath(); x.arc(540, 715, 120, 0, 7); x.stroke(); x.strokeRect(290, 1120, 500, 180); x.strokeRect(290, 130, 500, 180); yazT(x, `Benim 11'im`, 540, 68, 54, 800);
  let k = 0; const h = hatlar(); h.forEach((n, i) => { const y = 1215 - i * (960 / (h.length - 1)); for (let j = 0; j < n; j++) { const o = D.onbir.oy[k++], X = 50 + 980 * (j + .5) / n; x.beginPath(); x.arc(X, y - 18, 48, 0, 7); x.fillStyle = o ? '#f0d08e' : 'rgba(5,32,24,.55)'; x.fill(); yazT(x, o?.no || '', X, y - 16, 46, 800, '#1d1604'); yazT(x, o?.kisa || '', X, y + 56, 30, 700, '#f7f5ec', 980 / n - 12); } });
  yazT(x, 'Tribüncep', 540, 1326, 28, 700, '#f0d08e'); gorselPaylas(c, 'Benim 11\'im', 'benim-11im.png');
}
async function macPaylas(m) {
  await document.fonts.ready; const [c, x] = tuval(1080, 1080); for (let i = 0; i < 8; i++) { x.fillStyle = i % 2 ? '#186049' : '#135240'; x.fillRect(i * 135, 0, 135, 1080); }
  x.strokeStyle = 'rgba(244,241,230,.4)'; x.lineWidth = 4; x.beginPath(); x.moveTo(540, 0); x.lineTo(540, 1080); x.stroke(); x.beginPath(); x.arc(540, 480, 190, 0, 7); x.fillStyle = '#0a3327'; x.fill(); x.stroke(); yazT(x, m.lig.n, 540, 90, 42, 700); yazT(x, m.st === 'pre' ? saat(m.t) : `${m.h.s}-${m.a.s}`, 540, 465, m.st === 'pre' ? 110 : 140, 800, '#f7f5ec', 330); yazT(x, m.st === 'pre' ? gunAd(m.t) : m.y === 'MS' ? 'Maç sonu' : m.y, 540, 570, 38, 600, '#cfe0d8', 300);
  const lg = u => new Promise(r => { const i = new Image(); i.crossOrigin = 'anonymous'; i.onload = () => r(i); i.onerror = () => r(null); i.src = A.kucuk(u, 300); }); const [h, a] = await Promise.all([lg(m.h.logo), lg(m.a.logo)]); try { if (h) x.drawImage(h, 75, 370, 220, 220); if (a) x.drawImage(a, 785, 370, 220, 220); } catch { /* logo çizilemezse adlar yeter */ }
  yazT(x, m.h.n, 185, 660, 48, 750, '#f7f5ec', 330); yazT(x, m.a.n, 895, 660, 48, 750, '#f7f5ec', 330);
  const g = ev => m.ol.filter(o => o.ev === ev && o.t !== 'kirmizi').slice(0, 7).forEach((o, i) => yazT(x, `${o.kim} ${o.dk}`, ev ? 270 : 810, 750 + i * 42, 30, 500, '#e4ede8', 500)); g(true); g(false); yazT(x, 'Tribüncep', 540, 1035, 32, 750, '#f0d08e');
  gorselPaylas(c, `${m.h.n} ${m.st === 'pre' ? '-' : `${m.h.s}-${m.a.s}`} ${m.a.n}`, 'tribuncep-mac.png');
}

// ---------------------------------------------------------------- Ayarlar, menü, takım seçimi
const temaUygula = () => { document.documentElement.dataset.tema = D.tema === 'acik' || (D.tema === 'sistem' && matchMedia('(prefers-color-scheme:light)').matches) ? 'acik' : 'koyu'; N?.tema?.(document.documentElement.dataset.tema); };
function ayarSayfa() {
  const B = [['gol', 'Goller'], ['bas', 'Maç başlangıcı'], ['dev', 'Devre sonu'], ['kir', 'Kırmızı kartlar'], ['bit', 'Maç sonucu']], ios = A.yerel() && !N;
  sayfa({ tur: 'ayar', ad: 'Ayarlar', sn: () => 1e6, html: async () => `<h2>Görünüm</h2><div class="segm" style="margin-top:0">${[['koyu', 'Koyu'], ['acik', 'Açık'], ['sistem', 'Telefona uy']].map(([k, n]) => `<button data-a="tema:${k}" aria-pressed="${D.tema === k}">${n}</button>`).join('')}</div><h2>Gol anı</h2>${[['golEkran', 'Gol animasyonu', 'Takip ettiğin maçta gol olunca tam ekran gösterir'], ['ses', 'Tribün sesi', ''], ['anons', 'Sesli gol anonsu', 'Skoru ve golcüyü okur']].map(([k, n, a]) => `<button class="satir" role="switch" aria-checked="${D[k]}" data-a="ac:${k}"><span>${n}${a ? `<small>${a}</small>` : ''}</span><i class="anaht"></i></button>`).join('')}<button class="satir" data-a="golDene"><span><b>Gol animasyonunu dene</b></span>${ik('ileri')}</button>${N ? `<button class="satir" data-a="bilDene"><span><b>Gol bildirimini dene</b></span>${ik('ileri')}</button>` : ''}<h2>iddaa</h2><button class="satir" role="switch" aria-checked="${D.oran}" data-a="oranAc"><span>Maç listesinde oranları göster<small>18 yaş üstü, yalnızca bilgi</small></span><i class="anaht"></i></button><h2>Bildirimler</h2><p class="ack">${ios ? 'iPhone\'da maç başlangıçları uygulama kapalıyken de bildirilir. Gol ve sonuç uyarıları uygulama açıkken gelir.' : 'Favori takımlarının ve yıldızladığın maçların bildirimleri. Uygulama kapalıyken de gelir.'}</p>${N && !N.izinVar() ? '<div style="padding:0 16px 14px"><button class="dgm tam" data-a="izin">Bildirimlere izin ver</button></div>' : ''}${B.map(([k, n]) => `<button class="satir" role="switch" aria-checked="${D.bild[k]}" data-a="bild:${k}"><span>${n}</span><i class="anaht"></i></button>`).join('')}${N ? `<button class="satir" data-a="pil"><span>Arka planda çalışma izni<small>Bildirimler gecikiyorsa pil kısıtlamasını kaldır</small></span>${ik('ileri')}</button>` : ''}<h2>Favori takımlar</h2>${D.takim.map(t => `<div class="satir">${img(t.logo, 72, '', t.n)}<span><b>${e(t.n)}</b></span><button class="ib" data-a="takimSil:${t.id}" aria-label="${e(t.n)} takımını kaldır">${ik('cop')}</button></div>`).join('')}<button class="satir" data-a="takimSec">${ik('artı')}<span><b>Takım ekle</b></span></button><h2>Hakkında</h2><div class="satir"><span>Sürüm<small>${SURUM}</small></span></div><p class="ack" style="padding-top:12px">Skorlar ESPN, TFF, iddaa ve EuroLeague'in, haberler yayıncıların herkese açık akışlarından gelir. Tribüncep bu kuruluşlarla bağlantılı değildir. Takım logoları sahiplerine aittir.</p>` });
}
async function takimSec(s = 'tur.1', ilk) {
  const pn = panel(`<h2>Takımını seç</h2><p class="ack">Maçı ana ekranda öne çıkar, gol olunca haber veririz.</p><div class="izg">${isk(3)}</div>`), L = ['tur.1', 'tff.1', 'tff.2', 'tff.3', 'eng.1', 'esp.1', 'ita.1', 'ger.1', 'fra.1', 'ned.1', 'uefa.nations'];
  let l; try { l = (s.startsWith('tff') ? (await T.tffLig(s)).flatMap(g => g.r.map(r => ({ id: r.id, n: r.n, logo: '', s }))) : await A.takimlar(s)).sort((a, b) => a.n.localeCompare(b.n, 'tr')); } catch { if (pn.isConnected) pn.innerHTML = `<h2>Takımını seç</h2>${bosluk('Takımlar yüklenemedi', 'Bağlantını kontrol et.', `<button class="dgm" data-a="takimLig:${s}">Yeniden dene</button>`)}`; return; }
  if (!pn.isConnected) return; panel.tk = l; pn.innerHTML = `<h2>Takımını seç</h2><p class="ack">Maçı ana ekranda öne çıkar, gol olunca haber veririz.</p><div class="sporlar">${L.map(x => `<button class="cip" data-a="takimLig:${x}" aria-pressed="${x === s}">${x === 'uefa.nations' ? 'Milli takımlar' : e(A.SLUG[x].n)}</button>`).join('')}</div><div class="izg">${l.map(t => `<button data-a="takimEkle:${t.id}" aria-pressed="${favTakim(t.id)}">${img(t.logo, 96, '', t.n)}<span>${e(t.n)}</span></button>`).join('')}</div><button class="dgm" data-a="takimTamam" style="position:sticky;bottom:0">${D.takim.length ? 'Tamam' : 'Takım seçmeden devam et'}</button>`;
}
const menuAc = () => panel(`<h2>Menü</h2>${[['bulten', 'oran', 'iddaa oranları', 'Bugünün bülteni ve canlı oranlar'], ['tahmin', 'hedef', 'Tahminlerim', 'Skorları tahmin et, puan topla'], ['onbir', 'forma', 'Benim 11\'im', 'Kadronu kur ve paylaş'], ['takimSec', 'yildiz', 'Favori takımlar', D.takim.map(t => t.n).join(', ') || 'Takımını seç'], ['ayar', 'ayar', 'Ayarlar', 'Tema ve bildirimler']].map(([a, i, n, k]) => `<button class="satir" data-a="${a}">${ik(i)}<span><b>${n}</b><small>${e(k)}</small></span>${ik('ileri')}</button>`).join('')}`);

// ---------------------------------------------------------------- Canlı izleme ve bildirim
const oncekiS = new Map();
function golBak(l) {
  const c = l.filter(m => m.st === 'in').length; if (gunFark(l[0]?.t || 0) === 0 && c !== canliSay) { canliSay = c; kabuk(); }
  for (const m of l) { if (m.sp !== 'futbol') continue; const y = [+(m.h.s ?? 0), +(m.a.s ?? 0), m.st], o = oncekiS.get(m.id); oncekiS.set(m.id, y); if (!o || m.st === 'pre') continue;
    if (y[0] > o[0] || y[1] > o[1]) { setTimeout(() => document.querySelectorAll(`[data-m="${m.id}"]`).forEach(x => x.classList.add('gol')), 60); if (izlenen(m) && D.bild.gol) { const g = m.ol.filter(x => x.t !== 'kirmizi').at(-1); if (D.golEkran) golPatla(m, y[0] > o[0], o, g, () => window.__macAc(m.id)); else tost(`Gol! ${m.h.n} ${y[0]}-${y[1]} ${m.a.n}`, g ? `${g.kim} ${g.dk}` : '', `mac:${m.id}`); titre(D.golEkran ? 400 : 120); } }
    else if (o[2] === 'in' && y[2] === 'post' && izlenen(m) && D.bild.bit) tost(`Maç bitti: ${m.h.n} ${y[0]}-${y[1]} ${m.a.n}`, m.lig.n, `mac:${m.id}`); }
}
const titre = ms => N ? N.titre(ms) : navigator.vibrate?.(ms);
/** Takip edilen maçların planını telefona verir: Android arka planda skor izler, iOS başlangıçları zamanlar */
let planZ; const planla = () => { clearTimeout(planZ); planZ = setTimeout(async () => {
  for (const [k, m] of Object.entries(D.mac)) if (!m.t || Date.now() - new Date(m.t) > 3 * 864e5) delete D.mac[k]; yaz(); if (!A.yerel()) return;
  const r = await Promise.allSettled(D.takim.map(takimMac)), g = new Map(); if (D.takim.length && r.every(x => x.status === 'rejected')) return;
  for (const m of [...r.flatMap(x => x.value?.l || []), ...Object.values(D.mac)]) { const z = +new Date(m.t); if (m.sp === 'futbol' && m.st !== 'post' && !m.iptal && !m.saatYok && z > Date.now() - 36e5 * 4 && z < Date.now() + 864e5 * 60) g.set(m.id, { id: m.id, i: m.iid || 0, s: /^[ti]/.test(m.id) ? 'iddaa' : m.lig.s, t: z, h: m.h.n, a: m.a.n, l: m.lig.n }); }
  const l = [...g.values()].sort((a, b) => a.t - b.t).slice(0, 60);
  if (N) N.takip(JSON.stringify({ l, b: D.bild })); else if (l.length) try { const p = await A.eklenti('LocalNotifications', 'requestPermissions'); if (p.display !== 'granted') return; const b = await A.eklenti('LocalNotifications', 'getPending'); if (b.notifications?.length) await A.eklenti('LocalNotifications', 'cancel', { notifications: b.notifications.map(n => ({ id: n.id })) }); const x = D.bild.bas ? l.filter(m => m.t > Date.now() + 6e4) : []; if (x.length) await A.eklenti('LocalNotifications', 'schedule', { notifications: x.map(m => ({ id: +m.id.replace(/\D/g, '') % 2147483647, title: `${m.h} - ${m.a}`, body: `${m.l}, maç başlıyor.`, schedule: { at: new Date(m.t).toISOString(), allowWhileIdle: true }, extra: { mac: m.id } })) }); } catch (x) { console.warn(x); }
}, 600); };
// Android servisi uygulama açıkken gördüğü golü buraya iletir; liste zaten gösterdiyse yinelenmez
window.__gol = g => { const o = oncekiS.get(g.id); if (o && o[0] === g.h.s && o[1] === g.a.s) return true; oncekiS.set(g.id, [g.h.s, g.a.s, 'in']); if (D.golEkran) golPatla(g, g.h.s > g.o[0], g.o, g, () => window.__macAc(g.id)); else tost(`Gol! ${g.h.n} ${g.h.s}-${g.a.s} ${g.a.n}`, g.kim, `mac:${g.id}`); titre(400); return true; };
window.__macAc = id => { panelKapat(); if (ustSayfa()?.m?.id !== id) macSayfa(id); };
const tarayici = u => A.yerel() ? A.eklenti('Browser', 'open', { url: u, toolbarColor: '#07211b' }) : window.open(u, '_blank', 'noopener');
async function guncelleBak() { if (!N) return; try { const g = await A.guncelleme(); if (g.kod > KOD && D.atla !== g.kod && $('#perde').hidden) { panel(`<h2>Yeni sürüm hazır: ${e(g.surum)}</h2><p class="ack">${e(g.notlar)}</p><button class="dgm" data-a="indir:${encodeURIComponent(g.apk)}">Güncelle</button><button class="dgm ik" data-a="atla:${g.kod}">Bu sürümü atla</button>`); } } catch { /* çevrimdışı */ } }

// ---------------------------------------------------------------- Eylemler
const yenile = () => ustSayfa() ? ciz(ustSayfa(), true) : anaCiz(true);
const basili = (b, v) => b?.setAttribute('aria-pressed', v);
const takimDegis = t => { const i = D.takim.findIndex(x => x.id === t.id); i < 0 ? D.takim.push({ id: t.id, n: t.n, logo: t.logo, s: t.s }) : D.takim.splice(i, 1); yaz(); planla(); return i < 0; };
const H = {
  sek(k) { if (k === sek) { ana.scrollTo({ top: 0, behavior: 'smooth' }); if (k === 'maclar' && gunFark(gun)) { gun = bugun(); anaCiz(); } return; } sek = k; kabuk(); anaCiz(); },
  spor(k) { D.spor = k; yaz(); anaCiz(); }, gun(n) { gun = bugun(); gun.setDate(gun.getDate() + +n); anaCiz(); }, yenile: () => anaCiz(), sayfaYenile: () => { ustSayfa().ic.innerHTML = isk(7); ciz(ustSayfa()); },
  geri, mac: id => macSayfa(id), lig: (s, sp) => { panelKapat(); ligSayfa(s, sp); }, takim: (id, s, sp) => { if (id && id !== 'undefined') takimSayfa(id, s, sp); }, oyuncu: (id, s) => oyuncuSayfa(id, s),
  ligAc(s, v) { D.kapali[s] = !!+v; yaz(); anaCiz(true); }, f1(k) { f1Sek = k; anaCiz(true); },
  macYildiz(id, b) { const m = M.get(id); if (D.mac[id]) delete D.mac[id]; else if (m) { D.mac[id] = m; tost('Maç takipte', 'Goller ve sonuç bildirilecek.'); N?.izin(); } yaz(); document.querySelectorAll(`[data-a="macYildiz:${id}"]`).forEach(x => basili(x, !!D.mac[id])); titre(15); planla(); },
  ligYildiz(s, b) { const i = D.lig.indexOf(s); i < 0 ? D.lig.push(s) : D.lig.splice(i, 1); yaz(); basili(b, i < 0); tost(i < 0 ? 'Lig üste sabitlendi' : 'Sabitleme kaldırıldı'); if (!ustSayfa() && sek === 'ligler') anaCiz(true); },
  takimYildiz(b) { const d = ustSayfa(); if (!d.t) return; const v = takimDegis(d.t); basili(b, v); tost(v ? `${d.t.n} favorilere eklendi` : `${d.t.n} favorilerden çıkarıldı`); if (v) N?.izin(); titre(15); },
  takimSil(id) { D.takim = D.takim.filter(t => t.id !== id); yaz(); planla(); yenile(); },
  haber: i => tarayici(kutuk[i].link), haberSuz(k) { haberSuz = k; ana.scrollTop = 0; anaCiz(); },
  ulke(u) { panel(`<h2>${e(u)}</h2>${A.LIGLER.filter(l => l.u === u).sort((a, b) => a.o - b.o).map(l => `<button class="satir" data-a="lig:${l.s}">${ligLogo(l)}<span><b>${e(l.n)}</b></span>${ik('ileri')}</button>`).join('')}`); },
  araAc: araSayfa, menu: menuAc, ayar() { panelKapat(); ayarSayfa(); }, tahmin() { panelKapat(); tahminSayfa(); }, onbir() { panelKapat(); onbirSayfa(); },
  sayfaSek(k) { const d = ustSayfa(); d.sek = k; d.ic.querySelectorAll('.sekme button').forEach(b => b.setAttribute('aria-selected', b.dataset.a === `sayfaSek:${k}`)); ciz(d).then(() => { const s = $('.sekme', d.ic); if (s) { const y = s.offsetTop - d.ic.offsetTop; if (d.ic.scrollTop > y) d.ic.scrollTop = y; $('[aria-selected=true]', s)?.scrollIntoView({ inline: 'center', block: 'nearest' }); } }); },
  kadroTaraf(k) { ustSayfa().kt = k; ciz(ustSayfa()); }, kral(k) { ustSayfa().kr = k; ciz(ustSayfa()); }, hepsi() { ustSayfa().hep = true; ciz(ustSayfa()); },
  ay(n) { const d = ustSayfa(); d.ay.setMonth(d.ay.getMonth() + +n); d.ic.scrollTop = 0; ciz(d); }, macPaylas: () => { const m = ustSayfa().m; if (m.h.n) macPaylas(m); },
  tah(id, k, n) { const m = M.get(id); if (!m || new Date(m.t) < Date.now()) return tost('Maç başladı, tahmin kapandı'); const t = D.tahmin[id] ||= { h: 0, a: 0, t: m.t, ev: m.h.n, dep: m.a.n }; t[k] = Math.max(0, Math.min(15, t[k] + +n)); yaz(); titre(10); const x = $('#thm'); if (x) { const q = document.createElement('div'); q.innerHTML = tahminHtml(m); x.replaceWith($('#thm', q)); } },
  diz(x) { D.onbir.diz = x; yaz(); ciz(ustSayfa()); }, yer: k => yerSec(+k), yerLig: (k, s) => yerSec(+k, { id: '' }, s), yerTakim: (k, id, s) => yerSec(+k, { id, s }, s),
  yerOy(k, i) { const p = panel.oy[i]; for (const [q, o] of Object.entries(D.onbir.oy)) if (o.id === p.id) delete D.onbir.oy[q]; D.onbir.oy[k] = { id: p.id, no: p.no, kisa: (p.kisa || p.n).replace(/^\S\. /, '') }; yaz(); panelKapat(); ciz(ustSayfa()); }, onbirSil() { D.onbir.oy = {}; yaz(); ciz(ustSayfa()); }, onbirPaylas: onbirGorsel,
  tema(k) { D.tema = k; yaz(); temaUygula(); ciz(ustSayfa()); }, bild(k) { D.bild[k] = !D.bild[k]; yaz(); planla(); ciz(ustSayfa()); }, izin() { D.izinS ? N?.izinAyar() : N?.izin(); D.izinS = true; yaz(); }, pil() { N?.pil(); },
  takimSec: () => takimSec(), takimLig: s => takimSec(s), takimEkle(id, b) { const t = panel.tk.find(x => x.id === id), v = takimDegis(t); basili(b, v); titre(15); const d = $('[data-a=takimTamam]'); if (d) d.textContent = D.takim.length ? 'Tamam' : 'Takım seçmeden devam et'; },
  tffGrup(i) { const d = ustSayfa(); d.gr = +i; d.hf = null; ciz(d); }, hafta(n) { const d = ustSayfa(); d.hf += +n; ciz(d); },
  bulten() { panelKapat(); bultenSayfa(); }, yas() { D.yas = true; yaz(); ciz(ustSayfa()); }, hepOran() { ustSayfa().hepOran = true; ciz(ustSayfa()); }, macOran(id) { macSayfa(id); ustSayfa().sek = 'oran'; },
  oranAc() { const ac = () => { D.yas = true; D.oran = !D.oran; yaz(); ciz(ustSayfa()); }; if (D.yas) return ac(); panel(`<h2>18 yaşından büyük müsün?</h2><p class="ack">Oranlar yalnızca bilgi amaçlıdır. Bahis bağımlılık yapabilir.</p><button class="dgm" data-a="oranOnay">18 yaşından büyüğüm</button><button class="dgm ik" data-a="panelKapat">Vazgeç</button>`); }, oranOnay() { panelKapat(); D.yas = D.oran = true; yaz(); ciz(ustSayfa()); }, panelKapat: () => panelKapat(),
  ac(k) { D[k] = !D[k]; yaz(); if (k === 'anons' && D.anons) anons('Sesli gol anonsu açıldı'); ciz(ustSayfa()); },
  golDene() { const t = D.takim[0] || { n: 'Ev sahibi', logo: '' }; titre(400); golPatla({ h: { ...t, s: 2 }, a: { n: 'Deplasman', logo: '', s: 1 } }, true, [1, 1], { kim: 'Deneme', dk: "67'" }); },
  bilDene() { if (!N.izinVar()) return H.izin(); N.golDene(D.takim[0]?.n || 'Ev sahibi', 'Deplasman'); },
  takimTamam() { D.tanis = true; yaz(); panelKapat(); if (D.takim.length) N?.izin(); yenile(); },
  indir(u) { panelKapat(); tarayici(decodeURIComponent(u)); }, atla(k) { D.atla = +k; yaz(); panelKapat(); },
};
document.addEventListener('click', x => { if (x.target.id === 'perde') { D.tanis = true; yaz(); panelKapat(); return; } const b = x.target.closest('[data-a]'); if (!b) return; const [a, ...p] = b.dataset.a.split(':'); if (a === 'takimYildiz') H.takimYildiz(b); else H[a]?.(...p, b); });
document.addEventListener('keydown', x => { if (x.key === 'Escape') geri(); if ((x.key === 'Enter' || x.key === ' ') && x.target.matches?.('div[data-a]')) { x.preventDefault(); x.target.click(); } });
document.addEventListener('change', x => { if (x.target.id === 'tarih' && x.target.value) { const [y, a, g] = x.target.value.split('-').map(Number); gun = new Date(y, a - 1, g, 12); anaCiz(); } });
// Kenardan sağa kaydırınca geri
let tx = null; document.addEventListener('touchstart', x => { const t = x.touches[0]; tx = t.clientX < 24 ? [t.clientX, t.clientY] : null; }, { passive: true });
document.addEventListener('touchend', x => { if (!tx) return; const t = x.changedTouches[0]; if (t.clientX - tx[0] > 80 && Math.abs(t.clientY - tx[1]) < 60 && yigin.length) geri(); tx = null; }, { passive: true });

let sonT = Date.now(), gunu = gunKey(new Date());
setInterval(() => { if (document.hidden || !$('#perde').hidden) return; const d = ustSayfa(), sn = d ? d.sn?.() || 60 : ['maclar', 'canli', 'favori'].includes(sek) ? (canliSay ? 25 : 60) : 300; if (Date.now() - sonT < sn * 1000) return; sonT = Date.now(); if (d?.tur === 'ara') return; yenile(); if (d && canliSay) gunF(bugun()).then(golBak).catch(() => { }); }, 2500);
document.addEventListener('visibilitychange', () => { if (document.hidden) return; if (gunKey(new Date()) !== gunu) { gunu = gunKey(new Date()); gun = bugun(); anaKey = ''; } sonT = Date.now(); if (ustSayfa()?.tur !== 'ara' && $('#perde').hidden) yenile(); planla(); });
matchMedia('(prefers-color-scheme:light)').addEventListener('change', temaUygula);

temaUygula(); kabuk(); anaCiz(); planla(); setTimeout(guncelleBak, 4000);
if (!D.tanis) takimSec();
const ac = N?.acilis?.(); if (ac) setTimeout(() => window.__macAc(ac), 300);
try { window.Capacitor?.Plugins?.LocalNotifications?.addListener?.('localNotificationActionPerformed', x => x.notification?.extra?.mac && window.__macAc(x.notification.extra.mac)); } catch { /* eski köprü */ }
window.__tc = { D, M, H, yigin, golBak, A };
