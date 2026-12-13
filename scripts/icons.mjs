// Uygulama ikonu, bildirim ikonu, gol bildirimi kareleri ve gol sesi: node scripts/icons.mjs
import puppeteer from 'puppeteer-core';
import fs from 'node:fs'; import path from 'node:path';
const NAT = path.resolve(import.meta.dirname, '../native'), RES = path.join(NAT, 'res');
const w = (f, s) => { f = path.join(RES, f); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, '<?xml version="1.0" encoding="utf-8"?>\n' + s + '\n'); };
// 108 birimlik uyarlanabilir ikon; güvenli alan ortadaki 66. Cep + tribün yayları
const art = `<g transform="translate(54 53) scale(1.22) translate(-24 -27)"><g fill="none" stroke="#f0d08e" stroke-linecap="round" stroke-width="3.6"><path d="M9 18.5a16.5 16.5 0 0 1 30 0"/><path d="M15 19.5a10.2 10.2 0 0 1 18 0" opacity=".8"/><path d="M20.8 20a4.2 4.2 0 0 1 6.4 0" opacity=".6"/></g><path d="M6 23.5h36V30a18 18 0 0 1-36 0z" fill="#f0d08e"/><path d="M10.5 28v2a13.5 13.5 0 0 0 27 0v-2" fill="none" stroke="#0b3426" stroke-width="1.7" stroke-dasharray="3 2.6" stroke-linecap="round"/></g>`;
const cim = [...Array(9)].map((_, i) => `<rect x="${i * 12}" width="12.2" height="108" fill="${i % 2 ? '#14563f' : '#0f4735'}"/>`).join('') + '<radialGradient id="g" cx=".5" cy=".42" r=".72"><stop stop-color="#1c7c58" stop-opacity=".55"/><stop offset="1" stop-color="#04150f" stop-opacity=".6"/></radialGradient><rect width="108" height="108" fill="url(#g)"/>';
const S = (vb, ic) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}">${ic}</svg>`;
const full = r => S('18 18 72 72', `<clipPath id="c"><rect x="18.5" y="18.5" width="71" height="71" rx="${r}"/></clipPath><g clip-path="url(#c)">${cim}${art}</g>`);
const br = await puppeteer.launch({ executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true }), p = await br.newPage();
async function png(svg, en, f, boy = en, tip) { f = path.join(RES, f); fs.mkdirSync(path.dirname(f), { recursive: true }); await p.setViewport({ width: en, height: boy }); await p.setContent(`<style>*{margin:0}svg{display:block;width:${en}px;height:${boy}px}</style>${svg}`); await p.evaluate(() => document.fonts.ready.then(() => 1)); await p.screenshot({ path: f, omitBackground: true, ...(tip ? { type: tip, quality: 82 } : {}) }); }
for (const [d, k] of [['mdpi', 1], ['hdpi', 1.5], ['xhdpi', 2], ['xxhdpi', 3], ['xxxhdpi', 4]]) {
  const m = 'mipmap-' + d;
  await png(full(16), 48 * k, m + '/ic_launcher.png'); await png(full(35.5), 48 * k, m + '/ic_launcher_round.png');
  await png(S('0 0 108 108', art), 108 * k, m + '/ic_launcher_foreground.png'); await png(S('0 0 108 108', cim), 108 * k, m + '/ic_launcher_background.png');
}
await png(full(16), 512, '../icon-512.png'); await png(S('18 18 72 72', cim + art), 1024, '../icon-ios.png');
for (const n of ['ic_launcher', 'ic_launcher_round']) w(`mipmap-anydpi-v26/${n}.xml`, '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@mipmap/ic_launcher_background"/><foreground android:drawable="@mipmap/ic_launcher_foreground"/><monochrome android:drawable="@mipmap/ic_launcher_foreground"/></adaptive-icon>');
w('drawable/ic_bildirim.xml', '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="48" android:viewportHeight="48"><path android:pathData="M8,18a17,17 0,0 1,32 0M16.5,19a9,9 0,0 1,15 0" android:strokeColor="#fff" android:strokeWidth="4" android:strokeLineCap="round"/><path android:pathData="M5,23h38v6a19,18 0,0 1,-38 0z" android:fillColor="#fff"/></vector>');
w('drawable/gol_zemin.xml', '<shape xmlns:android="http://schemas.android.com/apk/res/android"><solid android:color="#0b3426"/><corners android:radius="14dp"/></shape>');
w('values/tribuncep.xml', '<resources><color name="zemin">#07211b</color></resources>');

// Gol bildirimi: top ağlara gider, GOL harfleri sırayla çakılır, konfeti düşer
const font = fs.readFileSync(path.resolve(NAT, '../www/fonts/archivo-latin-wdth-normal.woff2'), 'base64'), N = 22, TUT = 26;
const kis = t => Math.max(0, Math.min(1, t)), ara = (a, b, t) => a + (b - a) * kis(t);
const cik = t => { t = kis(t); return t === 0 ? 0 : 1 + 2.2 * (t - 1) ** 3 + 1.2 * (t - 1) ** 2; };
const top = (x, y, r, d) => `<g transform="translate(${x} ${y}) rotate(${d}) scale(${r / 32}) translate(-32 -32)"><circle cx="32" cy="32" r="30" fill="#f7f5ec"/><g fill="#0b2a22"><path d="m32 20 11.4 8.3-4.4 13.4H25l-4.4-13.4z"/><path d="M32 2a30 30 0 0 1 10 1.7L32 10 22 3.7A30 30 0 0 1 32 2zM61 25a30 30 0 0 1-1.5 19l-7-8.5 2-11zM3 25l6.5-.5 2 11-7 8.5A30 30 0 0 1 3 25zM15 56.7l1.5-10.5 11 1 4.5 9.5-2 5.2A30 30 0 0 1 15 56.7zM49 56.7A30 30 0 0 1 34 62l-2-5.3 4.5-9.5 11-1z"/></g></g>`;
function kare(i) {
  const t = i / (N - 1), u = Math.min(1, t / .3), e = Math.sin(kis((t - .28) / .3) * Math.PI) * 16, r = ara(62, 27, u);
  const bx = ara(-60, 592, u), by = ara(260, 92, u) - Math.sin(u * Math.PI) * 40 + (t > .5 ? (t - .5) ** 2 * 420 : 0);
  const it = (x, y) => { const m = Math.exp(-((x - 592) ** 2 + (y - 92) ** 2) / 9000); return [x + e * m * 1.6, y + e * m * .5]; };
  const ip = (n, f) => 'M' + [...Array(n)].map((_, k) => f(k).map(q => q.toFixed(1)).join(' ')).join('L');
  const ag = [...Array(13)].map((_, k) => ip(13, q => it(466 + k * 19.6, 34 + q * 17.2))).concat([...Array(11)].map((_, k) => ip(15, q => it(466 + q * 16.8, 34 + k * 19)))).map(d => `<path d="${d}"/>`).join('');
  const harf = [...'GOL'].map((c, k) => { const s = cik((t - .3 - k * .09) / .3); return s ? `<g transform="translate(${[98, 240, 366][k]} 120) scale(${s}) rotate(${(1 - s) * -14})"><text text-anchor="middle" y="62" font-size="176" font-weight="900" style="font-stretch:108%" fill="#f0d08e">${c}</text></g>` : ''; }).join('');
  const kon = t > .3 ? [...Array(34)].map((_, k) => { const q = (t - .3) / .7, v = 1.1 + (k * 37 % 10) / 14; return `<rect x="${(k * 211) % 720 + Math.sin(k + q * 5) * 14}" y="${-24 - (k * 53) % 60 + q * 340 * v}" width="9" height="16" rx="2" style="transform-box:fill-box;transform-origin:center;transform:rotate(${k * 47 + q * 500}deg)" fill="${['#f0d08e', '#f7f5ec', '#5fd39a'][k % 3]}"/>`; }).join('') : '';
  return `<style>@font-face{font-family:A;src:url(data:font/woff2;base64,${font}) format('woff2');font-weight:100 900;font-stretch:62% 125%}text{font-family:A}</style>` + S('0 0 720 240', [...Array(10)].map((_, k) => `<path d="M${k * 72} 240 ${180 + k * 36} 0h36L${k * 72 + 72} 240z" fill="${k % 2 ? '#17644b' : '#105040'}"/>`).join('') + `<path d="M0 0h720v240H0z" fill="#0b3426" opacity=".45"/><g fill="none" stroke="#f7f5ec" stroke-opacity=".42" stroke-width="1.7">${ag}</g><path d="M462 246V32H706V246" fill="none" stroke="#fff" stroke-width="7" stroke-linejoin="round"/>${top(bx, by, r, t * 900)}${harf}${kon}`);
}
const kucuk = i => { const t = i / (N - 1), u = Math.min(1, t / .4), b = t > .4 ? 1 + Math.sin(kis((t - .4) / .35) * Math.PI) * .18 : 1; return S('0 0 120 120', `<clipPath id="k"><rect width="120" height="120" rx="26"/></clipPath><g clip-path="url(#k)"><path d="M0 0h60v120H0z" fill="#17644b"/><path d="M60 0h60v120H60z" fill="#105040"/><g fill="none" stroke="#f7f5ec" stroke-opacity=".45" stroke-width="2"><path d="M33 26v94M51 26v94M69 26v94M87 26v94M14 46h92M14 64h92M14 82h92M14 100h92"/></g><path d="M14 124V26H106V124" fill="none" stroke="#fff" stroke-width="6" stroke-linejoin="round"/>${top(ara(8, 60, u), ara(150, 70, u), ara(46, 26, u) * b, t * 720)}</g>`); };
for (let i = 0; i < N; i++) { const n = String(i).padStart(2, '0'); await png(kare(i), 720, `drawable-nodpi/gol_${n}.webp`, 240, 'webp'); await png(kucuk(i), 132, `drawable-nodpi/top_${n}.webp`, 132, 'webp'); }
await br.close();
const NS = 'xmlns:android="http://schemas.android.com/apk/res/android"', T = (id, ek, px, renk, y = '') => `<TextView android:id="@+id/${id}" ${ek} android:textSize="${px}sp" android:textColor="${renk}" android:maxLines="1" android:ellipsize="end" ${y}/>`;
const flip = (ad, olcu) => `<ViewFlipper ${olcu} android:autoStart="true" android:flipInterval="65">${[...Array(N + TUT)].map((_, i) => `<ImageView android:layout_width="match_parent" android:layout_height="match_parent" android:scaleType="${ad === 'gol' ? 'centerCrop' : 'fitCenter'}" android:src="@drawable/${ad}_${String(Math.min(i, N - 1)).padStart(2, '0')}" android:contentDescription="@null"/>`).join('')}</ViewFlipper>`;
const tam = 'android:layout_width="match_parent" android:layout_height="wrap_content"', wr = 'android:layout_width="wrap_content" android:layout_height="wrap_content"', esit = 'android:layout_width="0dp" android:layout_height="wrap_content" android:layout_weight="1"';
const lg = id => `<ImageView android:id="@+id/${id}" android:layout_width="30dp" android:layout_height="30dp" android:contentDescription="@null"/>`;
const yazi = (id, stil, ek = '') => `<TextView android:id="@+id/${id}" style="@style/TextAppearance.Compat.Notification${stil}" ${tam} android:maxLines="1" android:ellipsize="end" ${ek}/>`;
w('layout/gol_kucuk.xml', `<LinearLayout ${NS} android:layout_width="match_parent" android:layout_height="match_parent" android:gravity="center_vertical" android:orientation="horizontal">${flip('top', 'android:layout_width="44dp" android:layout_height="44dp"')}<LinearLayout ${esit} android:layout_marginStart="12dp" android:orientation="vertical">${yazi('skor', '.Title', 'android:textStyle="bold"')}${yazi('alt', '')}</LinearLayout></LinearLayout>`);
w('layout/gol_buyuk.xml', `<LinearLayout ${NS} ${tam} android:background="@drawable/gol_zemin" android:clipToOutline="true" android:orientation="vertical">${flip('gol', 'android:layout_width="match_parent" android:layout_height="104dp"')}<LinearLayout ${tam} android:gravity="center_vertical" android:orientation="horizontal" android:paddingStart="12dp" android:paddingEnd="12dp" android:paddingTop="8dp">${lg('evLogo')}${T('evAd', esit, 14, '#F4F1E6', 'android:textStyle="bold" android:gravity="center"')}${T('skor', wr, 25, '#F0D08E', 'android:textStyle="bold" android:paddingStart="8dp" android:paddingEnd="8dp"')}${T('depAd', esit, 14, '#F4F1E6', 'android:textStyle="bold" android:gravity="center"')}${lg('depLogo')}</LinearLayout>${T('alt', tam, 14, '#F4F1E6', 'android:gravity="center"')}${T('lig', tam, 12, '#9DBAB0', 'android:gravity="center" android:paddingBottom="8dp"')}</LinearLayout>`);

// Gol sesi: kendi sentezimiz, tribün uğultusu ve korna
const hz = 22050, n = hz * 2.6 | 0, buf = Buffer.alloc(44 + n * 2); let s1 = 0, s2 = 0, r = 7;
buf.write('RIFF'); buf.writeUInt32LE(36 + n * 2, 4); buf.write('WAVEfmt ', 8); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22); buf.writeUInt32LE(hz, 24); buf.writeUInt32LE(hz * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34); buf.write('data', 36); buf.writeUInt32LE(n * 2, 40);
for (let i = 0; i < n; i++) {
  const t = i / hz; r = (r * 1103515245 + 12345) % 2147483648;
  const g = r / 1073741824 - 1; s1 += (g - s1) * .16; s2 += (s1 - s2) * .03;
  const kal = (s1 - s2) * 1.5 * Math.min(1, t / .3) * Math.exp(-Math.max(0, t - .9) * 1.6) * (1 + .25 * Math.sin(t * 31));
  const kor = [[.05, .2], [.3, .2], [.55, .75]].reduce((a, [b, u]) => { const z = t - b; return z < 0 || z > u ? a : a + Math.min(1, z / .015, (u - z) / .04) * [311, 392, 466].reduce((q, f) => q + Math.sin(2 * Math.PI * f * t) + .5 * Math.sin(4 * Math.PI * f * t) + .25 * Math.sin(6 * Math.PI * f * t), 0); }, 0);
  buf.writeInt16LE(Math.tanh(kal + kor * .13) * 29000 | 0, 44 + i * 2);
}
fs.mkdirSync(path.join(RES, 'raw'), { recursive: true }); fs.writeFileSync(path.join(RES, 'raw/gol.wav'), buf); console.log('✓ ikon, kareler ve ses');
