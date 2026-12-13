// Türkçeleştirme: takım ve ülke adları, olay metinleri, tarih
const T = {
  Goztepe: 'Göztepe', Besiktas: 'Beşiktaş', Fenerbahce: 'Fenerbahçe', 'Istanbul Basaksehir': 'Başakşehir', 'Istanbul BB': 'Başakşehir', Genclerbirli: 'Gençlerbirliği', Kasimpasa: 'Kasımpaşa', Genclerbirligi: 'Gençlerbirliği', Eyupspor: 'Eyüpspor', 'Caykur Rizespor': 'Rizespor', 'Erzurum BB': 'Erzurumspor', 'Fatih Karagumruk': 'Karagümrük', Umraniyespor: 'Ümraniyespor', Istanbulspor: 'İstanbulspor',
  Turkey: 'Türkiye', Germany: 'Almanya', France: 'Fransa', Spain: 'İspanya', Italy: 'İtalya', England: 'İngiltere', Netherlands: 'Hollanda', Portugal: 'Portekiz', Belgium: 'Belçika', Croatia: 'Hırvatistan', Switzerland: 'İsviçre', Austria: 'Avusturya', Denmark: 'Danimarka', Sweden: 'İsveç', Norway: 'Norveç', Finland: 'Finlandiya', Iceland: 'İzlanda', Poland: 'Polonya', Czechia: 'Çekya', 'Czech Republic': 'Çekya', Slovakia: 'Slovakya', Slovenia: 'Slovenya', Hungary: 'Macaristan', Romania: 'Romanya', Bulgaria: 'Bulgaristan', Greece: 'Yunanistan', Serbia: 'Sırbistan', 'Bosnia-Herzegovina': 'Bosna Hersek', Montenegro: 'Karadağ', Albania: 'Arnavutluk', 'North Macedonia': 'Kuzey Makedonya', Kosovo: 'Kosova', Ukraine: 'Ukrayna', Russia: 'Rusya', Georgia: 'Gürcistan', Armenia: 'Ermenistan', Azerbaijan: 'Azerbaycan', Kazakhstan: 'Kazakistan', Wales: 'Galler', Scotland: 'İskoçya', 'Northern Ireland': 'Kuzey İrlanda', 'Republic of Ireland': 'İrlanda', Ireland: 'İrlanda', Israel: 'İsrail', Luxembourg: 'Lüksemburg', Estonia: 'Estonya', Latvia: 'Letonya', Lithuania: 'Litvanya',
  'United States': 'ABD', USA: 'ABD', Canada: 'Kanada', Mexico: 'Meksika', Brazil: 'Brezilya', Argentina: 'Arjantin', Colombia: 'Kolombiya', Chile: 'Şili', Ecuador: 'Ekvador', Bolivia: 'Bolivya', Japan: 'Japonya', 'South Korea': 'Güney Kore', 'North Korea': 'Kuzey Kore', China: 'Çin', Australia: 'Avustralya', 'New Zealand': 'Yeni Zelanda', Iran: 'İran', Iraq: 'Irak', 'Saudi Arabia': 'Suudi Arabistan', Qatar: 'Katar', 'United Arab Emirates': 'BAE', Jordan: 'Ürdün', Lebanon: 'Lübnan', Syria: 'Suriye', Uzbekistan: 'Özbekistan', India: 'Hindistan', Egypt: 'Mısır', Morocco: 'Fas', Algeria: 'Cezayir', Tunisia: 'Tunus', Nigeria: 'Nijerya', Ghana: 'Gana', Cameroon: 'Kamerun', 'Ivory Coast': 'Fildişi Sahili', "Côte d'Ivoire": 'Fildişi Sahili', 'South Africa': 'Güney Afrika', 'Congo DR': 'Kongo DC', 'Cape Verde': 'Yeşil Burun', Jamaica: 'Jamaika', 'Costa Rica': 'Kosta Rika', Gambia: 'Gambiya', Guinea: 'Gine', Mozambique: 'Mozambik', Zambia: 'Zambiya', Suriname: 'Surinam',
  'Bayern Munich': 'Bayern Münih', 'Red Star Belgrade': 'Kızılyıldız', Olympiacos: 'Olympiakos', 'Dynamo Kyiv': 'Dinamo Kiev', 'Shakhtar Donetsk': 'Şahtar Donetsk', Internazionale: 'Inter', 'Sporting CP': 'Sporting Lizbon', Efes: 'Anadolu Efes', 'Anadolu Efes Istanbul': 'Anadolu Efes', 'Fenerbahce Beko Istanbul': 'Fenerbahçe Beko', 'Besiktas Istanbul': 'Beşiktaş',
};
/** Kısa adı, tam adın Türkçesi biliniyorsa onunla değiştirir */
export const kisaAd = (k, u) => (T[(u || '').trim()] || ad((k || u || '').trim())).trim();
export const ad = n => {
  if (!n) return '';
  if (T[n]) return T[n];
  const m = n.match(/^(.*?) (Women|U\d\d)$/);
  return m && T[m[1]] ? `${T[m[1]]} ${m[2] === 'Women' ? '(K)' : m[2]}` : n;
};

export const olayTur = (t = '') => /own/.test(t) ? 'kk' : /penalty---(missed|saved)/.test(t) ? 'penk' : /goal|penalty---scored/.test(t) ? 'gol' : /red|second-yellow/.test(t) ? 'kirmizi' : /yellow/.test(t) ? 'sari' : /substitution/.test(t) ? 'degis' : /var/.test(t) ? 'var' : /shot/.test(t) ? 'sut' : /corner/.test(t) ? 'korner' : /offside/.test(t) ? 'ofsayt' : /foul/.test(t) ? 'faul' : /kickoff|start|end|half/.test(t) ? 'duduk' : 'diger';
const OLAY = { 'goal---header': 'Kafa golü', 'goal---free-kick': 'Frikik golü', 'goal---volley': 'Vole golü', 'penalty---scored': 'Penaltı golü', 'penalty---missed': 'Penaltı kaçtı', 'penalty---saved': 'Penaltı kurtarıldı', 'second-yellow-card': 'İkinci sarıdan kırmızı' };
export const olayAd = t => OLAY[t] || { gol: 'Gol', kk: 'Kendi kalesine', kirmizi: 'Kırmızı kart', sari: 'Sarı kart', var: 'VAR incelemesi' }[olayTur(t)] || '';

// Anlatım cümlesini olayın türünden kurar; kaynak metin İngilizce olduğu için çevrilmez, yeniden yazılır
export function anlat(x, H, A) {
  const p = x.play, t = p?.type?.type || '', o = (p?.participants || []).map(a => a.athlete?.displayName), s = x.text || '';
  const k = ad(p?.team?.displayName), kim = o[0] ? (k ? `${o[0]} (${k})` : o[0]) : k, as = o[1] ? ` Asist: ${o[1]}.` : '';
  if (!p) {
    let m;
    if ((m = s.match(/(\d+) minutes? of added/))) return `Dördüncü hakem ${m[1]} dakika uzatma gösterdi.`;
    if (/Lineups/.test(s)) return 'Kadrolar açıklandı, oyuncular ısınıyor.';
    if ((m = s.match(/First Half ends, .*? (\d+), .*? (\d+)\./))) return `İlk yarı bitti: ${H} ${m[1]}-${m[2]} ${A}.`;
    if ((m = s.match(/(?:Match ends|Second Half ends), .*? (\d+)(?:\(\d+\))?, .*? (\d+)/))) return `Maç bitti: ${H} ${m[1]}-${m[2]} ${A}.`;
    return null;
  }
  if (/own/.test(t)) return `${kim} topu kendi ağlarına gönderdi.`;
  if (t === 'penalty---scored') return `Gol! ${kim} penaltıyı gole çevirdi.`;
  if (t === 'penalty---saved') return `${kim} penaltıda kaleciyi geçemedi.`;
  if (t === 'penalty---missed') return `${kim} penaltıyı kaçırdı.`;
  if (/goal/.test(t)) return `Gol! ${kim} ${/header/.test(t) ? 'kafayla ' : /free/.test(t) ? 'frikikten ' : /volley/.test(t) ? 'voleyle ' : ''}ağları buldu.${as}`;
  if (/second-yellow|red-card/.test(t)) return `${kim} kırmızı kart gördü.`;
  if (/yellow/.test(t)) return `${kim} sarı kart gördü.`;
  if (/substitution/.test(t)) return o[1] ? `${k}: ${o[0]} girdi, ${o[1]} çıktı.` : `${k}: ${o[0]} oyuna girdi.`;
  if (/blocked/.test(t)) return `${kim} şutunu çekti, savunma engelledi.`;
  if (/on-target|saved/.test(t)) return `${kim} kaleyi buldu, kaleci izin vermedi.${as}`;
  if (/woodwork/.test(t)) return `${kim} direğe takıldı!${as}`;
  if (/off-target|miss/.test(t)) return `${kim} şutunu dışarı attı.${as}`;
  if (/corner/.test(t)) return `${k} korner kullanacak.`;
  if (/offside/.test(t)) return `${kim} ofsayta yakalandı.`;
  if (/handball/.test(t)) return `${kim} elle oynadı.`;
  if (/foul/.test(t)) return o[1] ? `${o[0]}, ${o[1]} üzerinde faul yaptı.` : `${kim} faul yaptı.`;
  if (/var/.test(t)) return /cancel/.test(t) ? 'VAR incelemesinden sonra hakem kararı değişti.' : 'VAR incelemesi yapılıyor.';
  if (/kickoff/.test(t)) return 'Maç başladı.';
  if (/halftime/.test(t)) return 'Devre arası.';
  if (/start-2nd/.test(t)) return 'İkinci yarı başladı.';
  if (/end-regular/.test(t)) return 'Normal süre sona erdi.';
  if (/start-extra/.test(t)) return 'Uzatmalar başladı.';
  if (/start-shootout/.test(t)) return 'Penaltı atışlarına geçildi.';
  if (/start-delay/.test(t)) return 'Oyun durdu.';
  if (/end-delay/.test(t)) return 'Oyun yeniden başladı.';
  return null;
}

export const BOLGE = (n = '') => /^Champions League$|^League stage/.test(n) ? 'Şampiyonlar Ligi' : /Champions League/i.test(n) ? 'Şampiyonlar Ligi elemesi' : /^Europa League$/.test(n) ? 'Avrupa Ligi' : /Europa League/i.test(n) ? 'Avrupa Ligi elemesi' : /Conference League/.test(n) ? 'Konferans Ligi elemesi' : /Relegation play/i.test(n) ? 'Düşme play-off' : /Relegat/i.test(n) ? 'Küme düşme' : /Promotion play/i.test(n) ? 'Yükselme play-off' : /Promot/i.test(n) ? 'Yükselme' : /Round of 16/i.test(n) ? 'Son 16' : /playoff|play-off|knockout/i.test(n) ? 'Play-off' : /Eliminat/i.test(n) ? 'Elenme' : n;
export const MEVKI = { G: 'Kaleci', D: 'Defans', M: 'Orta saha', F: 'Forvet', Goalkeeper: 'Kaleci', Defender: 'Defans', Midfielder: 'Orta saha', Forward: 'Forvet' };
export const ASAMA = s => (s || '').replace(/Final Stage|Final Series/i, 'Final grubu').replace(/Regular Season|^Season$/i, '').replace(/Relegation (Group|Round|Stage)/i, 'Düşme grubu').replace(/Championship (Group|Round|Stage)/i, 'Şampiyonluk grubu').replace(/Play-?offs?( Round)?/i, 'Play-off').replace(/Group Stage/i, 'Grup aşaması').replace(/Semifinals?/i, 'Yarı final').replace(/Quarterfinals?/i, 'Çeyrek final').replace(/Round of 16/i, 'Son 16').replace(/Round of 32/i, 'Son 32').replace(/Third Round/i, '3. tur').replace(/Second Round/i, '2. tur').replace(/First Round/i, '1. tur').replace(/Finals?$/i, 'Final').replace(/2'inci Leg|2nd Leg/i, 'rövanş').replace(/1'inci Leg|1st Leg/i, 'ilk maç').replace(/Group ([A-Z])$/i, '$1 Grubu').replace(/League Phase/i, 'Lig aşaması');

const bicim = o => { const f = new Intl.DateTimeFormat('tr-TR', o); return d => f.format(new Date(d)); };
export const saat = bicim({ hour: '2-digit', minute: '2-digit' }), gunAy = bicim({ day: 'numeric', month: 'short' }), gunKisa = bicim({ weekday: 'short' }), uzunGun = bicim({ weekday: 'long', day: 'numeric', month: 'long' }), ayYil = bicim({ month: 'long', year: 'numeric' }), tamTarih = bicim({ day: 'numeric', month: 'long', year: 'numeric' });
export const gunKey = d => { d = new Date(d); return `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}${String(d.getDate()).padStart(2, '0')}`; };
export const gunFark = d => Math.round((new Date(d).setHours(0, 0, 0, 0) - new Date().setHours(0, 0, 0, 0)) / 864e5);
export const gunAd = d => ({ 0: 'Bugün', 1: 'Yarın', '-1': 'Dün' })[gunFark(d)] || `${gunAy(d)} ${gunKisa(d)}`;
export const once = d => { const m = (Date.now() - new Date(d)) / 6e4; return m < 1 ? 'şimdi' : m < 60 ? `${m | 0} dk önce` : m < 1440 ? `${(m / 60) | 0} saat önce` : `${(m / 1440) | 0} gün önce`; };
export const norm = s => (s || '').toLocaleLowerCase('tr').replace(/ı/g, 'i').normalize('NFD').replace(/[̀-ͯ]/g, '');
