// Ortak yardımcılar: kayıt, simgeler, küçük HTML parçaları
import { kucuk } from './api.js';

const VARS = { takim: [], mac: {}, lig: [], kapali: {}, tahmin: {}, bild: { gol: true, bas: true, dev: false, bit: true, kir: true }, tema: 'koyu', onbir: { diz: '4-2-3-1', oy: {} }, tanis: false, spor: 'futbol', ses: true, anons: false, oran: false, yas: false, golEkran: true };
let kayit = {};
try { kayit = JSON.parse(localStorage.tribuncep || '{}'); } catch { /* bozuk kayıt: varsayılanla başla */ }
export const D = { ...structuredClone(VARS), ...kayit, bild: { ...VARS.bild, ...kayit.bild } };
export const yaz = () => { try { localStorage.tribuncep = JSON.stringify(D); } catch { /* kota dolu */ } };

export const $ = (s, k = document) => k.querySelector(s);
const KAC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
export const e = s => String(s ?? '').replace(/[&<>"']/g, c => KAC[c]);

const P = {
  top: '<circle cx="12" cy="12" r="9"/><path d="m12 7.500 4.300 3.100-1.600 5H9.300l-1.600-5zM12 3v4.500M20.500 9.500l-4.200 1.100M17.300 19.300l-2.600-3.700M6.700 19.300l2.600-3.700M3.500 9.500l4.200 1.100"/>',
  canli: '<circle cx="12" cy="12" r="2.500"/><path d="M7.500 16.500a6.400 6.400 0 0 1 0-9M16.500 7.500a6.400 6.400 0 0 1 0 9M4.600 19.400a10.500 10.500 0 0 1 0-14.800M19.400 4.600a10.500 10.500 0 0 1 0 14.800"/>',
  yildiz: '<path d="m12 3.500 2.600 5.400 5.900.8-4.300 4.100 1 5.900-5.200-2.800-5.200 2.800 1-5.900L3.500 9.700l5.900-.8z"/>',
  haber: '<rect x="4" y="4.500" width="16" height="15" rx="2.500"/><path d="M8 9h8M8 12.500h8M8 16h5"/>',
  kupa: '<path d="M8 4h8v6a4 4 0 0 1-8 0zM8 5.500H4.500c0 3.500 1.500 5 3.700 5.200M16 5.500h3.500c0 3.500-1.500 5-3.700 5.200M12 14v3.500M8.500 20h7M10 17.500h4V20h-4z"/>',
  ara: '<circle cx="11" cy="11" r="6.500"/><path d="m16 16 4.500 4.500"/>', menu: '<path d="M4 7h16M4 12h16M4 17h10"/>', geri: '<path d="M14.500 5 8 12l6.500 7"/>', asagi: '<path d="m6 9.500 6 6 6-6"/>', ileri: '<path d="m9.500 5 6.500 7-6.500 7"/>',
  takvim: '<rect x="4" y="5.500" width="16" height="14.500" rx="2.500"/><path d="M4 10.500h16M8.500 3.500v4M15.500 3.500v4"/>', zil: '<path d="M6.500 16.500V11a5.500 5.500 0 0 1 11 0v5.500l1.500 1.500H5zM10 20.500h4"/>', paylas: '<path d="M12 15V4M8 7.500 12 3.800l4 3.700M6 11.500H5V20h14v-8.500h-1"/>', artı: '<path d="M12 6v12M6 12h12"/>',
  degis: '<path d="M8 19V6M4.500 9.500 8 6l3.500 3.500" stroke="var(--iyi)"/><path d="M16 5v13M12.500 14.500 16 18l3.500-3.500" stroke="var(--kotu)"/>', pen: '<circle cx="12" cy="12" r="8"/><path d="m9 9 6 6M15 9l-6 6"/>', var: '<rect x="3.500" y="5.500" width="17" height="12" rx="2"/><path d="M9 20.500h6"/>', disari: '<path d="M14 5h5v5M19 5l-8 8M17 14v5H5V7h5"/>', forma: '<path d="m8.500 4-5 3 2 4.500 2-1V20h9v-9.500l2 1 2-4.500-5-3a3.500 3.500 0 0 1-7 0z"/>', hedef: '<circle cx="12" cy="12" r="8.500"/><circle cx="12" cy="12" r="4"/><circle cx="12" cy="12" r=".5"/>', oran: '<path d="M4 18 9.500 12l3.500 3.500L20 8M15.500 8H20v4.500"/>', ayar: '<path d="M5 7h8M17 7h2M5 12h2M11 12h8M5 17h6M15 17h4"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="13" cy="17" r="2"/>', cop: '<path d="M5 7h14M9.500 7V4.500h5V7M7 7l1 13h8l1-13"/>',
};
export const ik = (n, c = '') => `<svg class="i ${c}" viewBox="0 0 24 24" aria-hidden="true">${P[n]}</svg>`;
// Logo: cebe yerleşen tribün sıraları
export const LOGO = '<svg viewBox="0 0 48 48" aria-hidden="true"><g fill="none" stroke="#e6c27c" stroke-linecap="round" stroke-width="3.600"><path d="M9 18.500a16.500 16.500 0 0 1 30 0"/><path d="M15 19.500a10.200 10.200 0 0 1 18 0" opacity=".72"/><path d="M20.800 20a4.200 4.200 0 0 1 6.400 0" opacity=".5"/></g><path d="M6 23.500h36V30a18 18 0 0 1-36 0z" fill="#e6c27c"/><path d="M10.500 28v2a13.500 13.500 0 0 0 27 0v-2" fill="none" stroke="#07211b" stroke-width="1.600" stroke-dasharray="3 2.600" stroke-linecap="round"/></svg>';

// Logosu olmayan takıma adından üretilen forma renkli amblem
const amblem = n => { let h = 0; for (const c of n) h = (h * 31 + c.charCodeAt(0)) % 360; const k = n.replace(/\(K\)|\d+/g, '').trim().split(/\s+/).filter(x => x.length > 2 || n.length < 5); const t = (k.length > 1 ? k[0][0] + k[1][0] : (k[0] || n).slice(0, 2)).toLocaleUpperCase('tr'); return `<svg class="bos am" viewBox="0 0 40 40" aria-hidden="true"><path d="M4 4h32v17c0 9-7 14-16 17C11 35 4 30 4 21z" fill="hsl(${h} 48% 34%)"/><path d="M20 4h16v17c0 9-7 14-16 17z" fill="hsl(${h} 46% 42%)"/><text x="20" y="25" text-anchor="middle" font-size="15" font-weight="800" fill="#fff">${e(t)}</text></svg>`; };
export const img = (u, w = 72, s = '', n = '') => u ? `<img src="${e(kucuk(u, w))}" alt="" loading="lazy" class="${s}" ${n ? `data-n="${e(n)}"` : ''}>` : n ? amblem(n) : `<i class="bos ${s}"></i>`;
document.addEventListener('error', x => { const t = x.target; if (t.tagName === 'IMG') { if (t.closest('.hb')) t.style.visibility = 'hidden'; else { const i = document.createElement('div'); i.innerHTML = t.dataset.n ? amblem(t.dataset.n) : `<i class="bos ${t.className}"></i>`; t.replaceWith(i.firstElementChild); } } }, true);
export const isk = n => '<div class="isk"></div>'.repeat(n);
export const bosluk = (b, t, d = '') => `<div class="bosluk"><b>${b}</b>${t}${d ? `<div>${d}</div>` : ''}</div>`;
export const form = f => f ? `<span class="form" aria-label="Son maçlar">${[...f].slice(0, 5).map(c => { const h = { W: 'G', D: 'B', L: 'M' }[c] || c; return `<i class="${h}">${h}</i>`; }).join('')}</span>` : '';

export const SAHA = '<svg class="cz" viewBox="0 0 400 180" preserveAspectRatio="none" aria-hidden="true"><path vector-effect="non-scaling-stroke" d="M200 0V180M0 40H46V140H0M400 40H354V140H400M0 66H18V114H0M400 66H382V114H400"/></svg>';
export function tost(b, k = '', a = '') {
  const d = document.createElement(a ? 'button' : 'div');
  d.className = 'ts'; if (a) d.dataset.a = a;
  d.innerHTML = e(b) + (k ? `<small>${e(k)}</small>` : '');
  $('#tost').append(d); setTimeout(() => d.remove(), a ? 6500 : 2800);
}
export function panel(html) { const p = $('#perde'); p.innerHTML = `<div class="panel" role="dialog" aria-modal="true">${html}</div>`; p.hidden = false; return p.firstElementChild; }
export const panelKapat = () => { const p = $('#perde'), a = !p.hidden; p.hidden = true; p.innerHTML = ''; return a; };
