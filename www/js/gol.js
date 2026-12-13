// Tam ekran gol animasyonu, stat sesi ve sesli anons
import { D, e, img, LOGO } from './ui.js';

let ses; // tarayıcı ilk dokunuştan önce ses açmaz
document.addEventListener('pointerdown', () => { ses ||= new (window.AudioContext || window.webkitAudioContext)(); if (ses.state === 'suspended') ses.resume(); }, { passive: true });
function tribunSesi() {
  if (!D.ses || !ses || ses.state !== 'running') return;
  const t = ses.currentTime, n = ses.sampleRate * 3, b = ses.createBuffer(1, n, ses.sampleRate), d = b.getChannelData(0);
  for (let i = 0, s = 0; i < n; i++) { s = s * .96 + (Math.random() * 2 - 1) * .04; d[i] = s * 9; }
  const k = ses.createBufferSource(), f = ses.createBiquadFilter(), g = ses.createGain();
  k.buffer = b; f.type = 'bandpass'; f.frequency.setValueAtTime(500, t); f.frequency.linearRampToValueAtTime(1100, t + .5); f.Q.value = .7;
  g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(.5, t + .25); g.gain.exponentialRampToValueAtTime(.001, t + 2.9); k.connect(f).connect(g).connect(ses.destination); k.start(t);
  for (const [h, z] of [[311, .08], [392, .08], [311, .5], [392, .5]]) { const o = ses.createOscillator(), v = ses.createGain(); o.type = 'sawtooth'; o.frequency.value = h; v.gain.setValueAtTime(0, t + z); v.gain.linearRampToValueAtTime(.05, t + z + .03); v.gain.setValueAtTime(.05, t + z + .28); v.gain.linearRampToValueAtTime(0, t + z + .36); o.connect(v).connect(ses.destination); o.start(t + z); o.stop(t + z + .4); }
}
export function anons(s) {
  if (!D.anons) return;
  if (window.TCNative) return window.TCNative.konus(s);
  const u = new SpeechSynthesisUtterance(s); u.lang = 'tr-TR'; window.speechSynthesis?.speak(u);
}
let acik = null; const kuyruk = [];
const kapat = () => { const a = acik; if (!a) return; acik = null; clearTimeout(a.z); a.el.classList.add('cik'); setTimeout(() => { a.el.remove(); if (kuyruk.length) golPatla(...kuyruk.shift()); }, 260); };
/** m: maç, ev: golü ev sahibi mi attı, onc: önceki skor [ev, deplasman], g: golcü */
export function golPatla(m, ev, onc, g, ac) {
  if (acik) { if (kuyruk.length < 3) kuyruk.push([m, ev, onc, g, ac]); return; }
  const t = ev ? m.h : m.a, el = document.createElement('div'); el.className = 'gp'; el.setAttribute('role', 'alert');
  const hane = (o, y) => `<span class="hane ${o !== y ? 'don' : ''}"><i>${o}</i><i>${y}</i></span>`;
  el.innerHTML = `<div class="gp-cim"></div><svg class="gp-ag" viewBox="0 0 360 200" aria-hidden="true"><g class="ag">${[...Array(15)].map((_, i) => `<path d="M${10 + i * 24.3} 20Q${12 + i * 24} 110 ${10 + i * 24.3} 200"/>`).join('')}${[...Array(8)].map((_, i) => `<path d="M10 ${30 + i * 23}Q180 ${36 + i * 23} 350 ${30 + i * 23}"/>`).join('')}</g><path class="direk" d="M10 200V20H350V200"/></svg><svg class="gp-top" viewBox="0 0 64 64" aria-hidden="true"><circle cx="32" cy="32" r="30" fill="#f7f5ec"/><g fill="#0b2a22"><path d="m32 20 11.400 8.300-4.400 13.400H25l-4.400-13.400z"/><path d="M32 2a30 30 0 0 1 10 1.700L32 10 22 3.700A30 30 0 0 1 32 2zM61 25a30 30 0 0 1-1.500 19l-7-8.500 2-11zM3 25l6.500-.5 2 11-7 8.500A30 30 0 0 1 3 25zM15 56.700l1.500-10.500 11 1 4.500 9.500-2 5.200A30 30 0 0 1 15 56.700zM49 56.700A30 30 0 0 1 34 62l-2-5.300 4.500-9.500 11-1z"/></g></svg><div class="gp-kon">${[...Array(26)].map((_, i) => `<i style="--x:${(i * 53) % 100};--d:${(i % 7) * .07}s;--a:${(i * 47) % 360}deg;--s:${i % 3}"></i>`).join('')}</div><div class="gp-ic"><div class="gp-gol" aria-label="Gol">${[...'GOL'].map((c, i) => `<b style="--i:${i}" aria-hidden="true">${c}</b>`).join('')}</div><div class="gp-tk">${img(t.logo, 200, '', t.n)}<strong>${e(t.n)}</strong>${g?.kim ? `<span>${e(g.kim)} ${e(g.dk || '')}</span>` : ''}</div><div class="gp-sk"><span>${e(m.h.n)}</span><em>${hane(onc[0], m.h.s)}<u>-</u>${hane(onc[1], m.a.s)}</em><span>${e(m.a.n)}</span></div></div>`;
  el.onclick = () => { kapat(); ac?.(); };
  document.body.append(el); acik = { el, z: setTimeout(kapat, 4600) };
  tribunSesi(); anons(`Gol! ${m.h.n} ${m.h.s}, ${m.a.n} ${m.a.s}.${g?.kim ? ` Golü atan ${g.kim}.` : ''}`);
}
