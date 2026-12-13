// Canlı saha: maç olaylarını eğik bir sahada top hareketiyle oynatır. Konum verisi ESPN anlatımından gelir.
import { olayTur, anlat } from './tr.js';
import { e, ik } from './ui.js';

const AD = { gol: 'Gol', kk: 'Kendi kalesine gol', penk: 'Penaltı kaçtı', sut: 'Şut', korner: 'Korner', ofsayt: 'Ofsayt', faul: 'Faul', sari: 'Sarı kart', kirmizi: 'Kırmızı kart', degis: 'Değişiklik', var: 'VAR', duduk: '' };
const sirala = (a, b) => a.sn - b.sn || a.i - b.i;

/** ESPN özetinden olay listesi. Konumsuz olaylar için türüne uygun temsili nokta üretir. */
export function olaylar(m, j) {
  const ht = j.header.competitions[0].competitors.find(c => c.homeAway === 'home').team.displayName;
  const kay = (j.commentary || []).length ? j.commentary : (j.keyEvents || []).map(k => ({ play: k, time: k.clock }));
  const l = kay.map((x, i) => {
    const p = x.play; if (!p || p.shootout) return null;
    const t = olayTur(p.type?.type), ev = (p.team?.displayName || '') === ht; if (!AD[t]) return null;
    const metin = anlat(x, m.h.n, m.a.n); if (!metin) return null;
    const gercek = p.fieldPositionX > 0, h = (i * 37) % 60; // aynı olay her çizimde aynı yere düşsün
    let x1 = gercek ? p.fieldPositionX : { gol: 88, kk: 92, penk: 88, sut: 82, korner: 99, ofsayt: 80, degis: 50, var: 50 }[t] ?? 35 + h / 2, y1 = gercek ? p.fieldPositionY : t === 'korner' ? (i % 2 ? 2 : 98) : t === 'degis' ? 100 : 22 + h;
    let x2 = p.fieldPosition2X > 0 ? p.fieldPosition2X : null, y2 = x2 ? p.fieldPosition2Y : null;
    if (t === 'gol') { x2 = 101.5; y2 = p.goalPositionY > 0 ? 45 + (p.goalPositionY - 45) / 2 : 50; } else if (t === 'sut' && /on-target|woodwork/.test(p.type.type)) { x2 = 99; y2 = 50 + (h - 30) / 8; } else if (t === 'sut' && !x2) { x2 = 102; y2 = i % 2 ? 38 : 62; } else if (t === 'korner') { x1 = 99.5; x2 = 90; y2 = 50; }
    const cev = (a, b) => ev ? [a, b] : [100 - a, 100 - b];
    return { i, t, ev, gercek, sn: p.clock?.value || 0, per: p.period?.number || 1, dk: (x.time?.displayValue || p.clock?.displayValue || '').replace(/'\+(\d+)'?/, "+$1'"), a: cev(x1, y1), b: x2 != null ? cev(x2, y2) : null, metin, id: String(p.id || i) };
  }).filter(Boolean);
  return l.sort((a, b) => a.per - b.per || sirala(a, b));
}

const CIZGI = '<path d="M50 0V64M0 13H15.700V51H0M100 13H84.300V51H100M0 23H5.200V41H0M100 23H94.800V41H100"/><circle cx="50" cy="32" r="8.700"/><path d="M15.700 25.500a8.700 8.700 0 0 1 0 13M84.300 25.500a8.700 8.700 0 0 0 0 13"/><rect width="100" height="64"/>';
export class Saha {
  constructor(m) {
    this.m = m; this.l = []; this.n = -1; this.oyna = false; this.kuyruk = [];
    const el = this.el = document.createElement('div'); el.className = 'cs';
    el.innerHTML = `<div class="cs-sahne"><div class="cs-zemin"><i class="cs-bas"></i><svg viewBox="-5 -3 110 70" class="cs-svg" aria-hidden="true"><g class="cs-cz">${CIZGI}</g><g class="cs-kale"><path d="M0 27.500h-3.600v9H0M100 27.500h3.600v9H100"/><path d="M-1.800 27.500v9M-3.600 30.500H0M-3.600 33.500H0M101.800 27.500v9M100 30.500h3.600M100 33.500h3.600" opacity=".5"/></g><path class="cs-iz"/><circle class="cs-dalga" r="3"/><g class="cs-top"><ellipse cx=".5" cy="1.100" rx="1.700" ry=".9" fill="#021811" opacity=".5"/><circle r="1.550" fill="#fff"/><path d="m0-.8.75.55-.3.9h-.9l-.3-.9z" fill="#13231d"/></g></svg></div><div class="cs-etiket" aria-live="polite"></div></div><div class="cs-kont"><button data-cs="oyna" aria-label="Oynat"></button><input type="range" min="0" value="0" aria-label="Maç zamanı"><span class="sayi"></span><button data-cs="son">Son an</button></div>`;
    const q = s => el.querySelector(s); this.top = q('.cs-top'); this.iz = q('.cs-iz'); this.dalga = q('.cs-dalga'); this.bas = q('.cs-bas'); this.et = q('.cs-etiket'); this.r = q('input'); this.sure = q('.cs-kont span'); this.btn = q('[data-cs=oyna]');
    this.btn.onclick = () => this.oyna ? this.dur() : this.basla(); q('[data-cs=son]').onclick = () => { this.dur(); this.git(this.l.length - 1); };
    this.r.oninput = () => { this.dur(); this.git(+this.r.value); }; this.dugme(); this.yer([50, 50], 0);
  }
  dugme() { this.btn.innerHTML = this.oyna ? '<svg viewBox="0 0 24 24" width="20"><path d="M7 5h3.500v14H7zM13.500 5H17v14h-3.500z" fill="currentColor"/></svg>' : '<svg viewBox="0 0 24 24" width="20"><path d="M8 5v14l11-7z" fill="currentColor"/></svg>'; this.btn.setAttribute('aria-label', this.oyna ? 'Duraklat' : 'Oynat'); }
  /** Yeni veriyi alır; canlı maçta yeni gelen olayları sırayla oynatır */
  veri(l, m) {
    const ilk = !this.l.length, eski = new Set(this.l.map(x => x.id)); this.m = m; const yeni = ilk ? [] : l.filter(x => !eski.has(x.id)); this.l = l; this.r.max = Math.max(0, l.length - 1);
    if (!l.length) { this.et.textContent = m.st === 'in' ? 'Maç sürüyor, ilk olay bekleniyor' : 'Olay verisi yok'; return; }
    if (ilk) { if (m.st === 'in') this.git(l.length - 1); else { this.git(0); this.basla(); } } else if (yeni.length && m.st === 'in' && !this.oyna) { this.kuyruk = yeni.slice(-5); this.sira(); }
  }
  sira() { const x = this.kuyruk.shift(); if (!x || !this.el.isConnected) return; this.git(this.l.findIndex(y => y.id === x.id)); setTimeout(() => this.sira(), 2600); }
  basla() { if (this.n >= this.l.length - 1) this.n = -1; this.oyna = true; this.dugme(); clearTimeout(this.z); this.adim(); }
  dur() { this.oyna = false; clearTimeout(this.z); this.kuyruk = []; this.dugme(); }
  adim() { if (!this.oyna) return; if (this.n >= this.l.length - 1) return this.dur(); if (this.el.isConnected && !document.hidden && this.el.offsetParent) this.git(this.n + 1); const x = this.l[this.n]; this.z = setTimeout(() => this.adim(), !x ? 900 : x.t === 'gol' || x.t === 'kk' ? 3400 : /faul|degis/.test(x.t) ? 1250 : 2000); }
  yer([x, y], ms) { this.top.style.transition = ms ? `transform ${ms}ms cubic-bezier(.3,.1,.25,1)` : 'none'; this.top.style.transform = `translate(${x}px,${y * .64}px)`; }
  git(n) {
    const x = this.l[n]; if (!x) return; this.n = n; this.r.value = n; this.sure.textContent = x.dk; clearTimeout(this.z2); clearTimeout(this.z3); const renk = x.ev ? 'var(--cs-ev)' : 'var(--cs-dep)';
    this.el.style.setProperty('--r', renk); this.bas.className = `cs-bas ${x.ev ? 'sag' : 'sol'} ${/gol|sut|korner|penk|kk/.test(x.t) ? 'var' : ''}`; this.iz.style.opacity = 0; this.yer(x.a, 620);
    this.dalga.setAttribute('cx', x.a[0]); this.dalga.setAttribute('cy', x.a[1] * .64); this.dalga.classList.remove('on'); void this.dalga.getBoundingClientRect(); this.dalga.classList.add('on');
    if (x.b) this.z2 = setTimeout(() => { const [a, b] = [x.a, x.b].map(([p, q]) => [p, q * .64]), mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2 - Math.min(9, Math.hypot(a[0] - b[0], a[1] - b[1]) * .22); this.iz.setAttribute('d', `M${a}Q${mx} ${my} ${b}`); const u = this.iz.getTotalLength(); this.iz.style.transition = 'none'; this.iz.style.strokeDasharray = u; this.iz.style.strokeDashoffset = u; this.iz.style.opacity = 1; void this.iz.getBoundingClientRect(); this.iz.style.transition = 'stroke-dashoffset .5s ease-out'; this.iz.style.strokeDashoffset = 0; this.yer(x.b, 520); }, 680);
    const gol = x.t === 'gol' || x.t === 'kk'; this.el.classList.remove('golvar'); if (gol) this.z3 = setTimeout(() => this.el.classList.add('golvar'), 1150);
    const sim = { sari: '<i class="kart s"></i>', kirmizi: '<i class="kart"></i>', gol: ik('top'), kk: ik('top'), degis: ik('degis') }[x.t] || '';
    this.et.innerHTML = `<div class="${gol ? 'g' : ''}"><b>${sim}${e(x.dk)} ${AD[x.t]}</b><span>${e(x.metin)}</span></div>`;
  }
}
