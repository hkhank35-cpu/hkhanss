package com.tribuncep.app;

import android.app.Notification;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.Normalizer;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;
import java.util.concurrent.ConcurrentHashMap;

/** Takip edilen maçlar sürerken skorları izler; gol, devre, kart ve sonuç bildirimi gönderir. */
public class TakipServis extends Service {
    private static final int NO = 35;
    private Thread is;
    private final Map<String, Bitmap> logolar = new ConcurrentHashMap<>();

    /** Bir maçın kaynaktan okunan hali */
    static final class Hal { int h, a, kh, ka; String st = "pre", y = "", kim = "", dk = "", lh = "", la = ""; boolean devre; }

    @Override public IBinder onBind(Intent i) { return null; }

    @Override public int onStartCommand(Intent i, int f, int id) {
        Bildir.kanallar(this);
        synchronized (this) {
            if (is != null) { is.interrupt(); return START_STICKY; } // plan değişti, hemen bak
            Notification n = Bildir.surekli(this, new ArrayList<>(), "");
            try {
                if (Build.VERSION.SDK_INT >= 29) startForeground(NO, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC); else startForeground(NO, n);
            } catch (Exception e) { Log.w("Tribuncep", "ön plan reddedildi", e); stopSelf(); return START_NOT_STICKY; }
            is = new Thread(this::dongu, "takip");
            is.start();
        }
        return START_STICKY;
    }
    @Override public void onDestroy() { synchronized (this) { Thread t = is; is = null; if (t != null) t.interrupt(); } super.onDestroy(); }
    private synchronized boolean benim() { return is == Thread.currentThread(); }

    private void dongu() {
        PowerManager.WakeLock k = ((PowerManager) getSystemService(Context.POWER_SERVICE)).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tribuncep:takip");
        k.setReferenceCounted(false);
        while (benim()) {
            k.acquire(120_000L);
            List<JSONObject> l = Takip.simdi(this);
            synchronized (this) {
                if (l.isEmpty()) { // karar ile durma arasında yeni plan gelirse onStartCommand yeni iş açar
                    is = null;
                    stopForeground(true);
                    stopSelf();
                    break;
                }
            }
            boolean canli = false;
            Thread.interrupted();
            try { canli = tur(l); } catch (Exception e) { Log.w("Tribuncep", "tur", e); }
            try { Thread.sleep(canli ? 20_000L : 45_000L); } catch (InterruptedException e) { /* plan değişti */ }
        }
        if (k.isHeld()) k.release();
    }

    private boolean tur(List<JSONObject> l) throws Exception {
        JSONObject b = Takip.plan(this).optJSONObject("b"), durum = Takip.durum(this);
        if (b == null) b = new JSONObject();
        Map<String, JSONObject> kaynak = new HashMap<>();
        List<String> satir = new ArrayList<>();
        String ilk = "";
        boolean canli = false;
        for (JSONObject m : l) {
            String id = m.getString("id");
            boolean idd = "iddaa".equals(m.optString("s"));
            JSONObject o = durum.optJSONObject(id);
            Hal y;
            try { y = idd ? iddaa(m, kaynak) : espn(m, kaynak); }
            catch (Exception e) { Log.w("Tribuncep", "kaynak " + id + " " + e); if (o != null && "in".equals(o.optString("st"))) canli = true; continue; }
            if (y == null) { // canlı bültenden düştüyse ve süre dolduysa maç bitmiştir
                if (!idd || o == null || !"in".equals(o.optString("st")) || o.optInt("sn") < 88) continue;
                canli = true;
                if (o.optInt("yok") < 4) { o.put("yok", o.optInt("yok") + 1); continue; }
                y = new Hal(); y.st = "post"; y.h = o.optInt("h"); y.a = o.optInt("a"); y.kh = o.optInt("kh"); y.ka = o.optInt("ka");
            }
            if ("in".equals(y.st)) canli = true;
            String H = m.optString("h"), A = m.optString("a"), lig = m.optString("l"), sk = H + " " + y.h + "-" + y.a + " " + A;
            if (o != null && System.currentTimeMillis() - o.optLong("z") < 1800_000L) {
                int oh = o.optInt("h"), oa = o.optInt("a");
                if (y.h > oh || y.a > oa) {
                    if (b.optBoolean("gol", true)) {
                        final Hal z = y;
                        final Bitmap lh = logo(y.lh), la = logo(y.la);
                        Runnable bildir = () -> Bildir.gol(getApplicationContext(), id, H, A, z.h, z.a, z.h > oh, z.kim, z.dk, lig, lh, la);
                        if (MainActivity.onde) web(id, H, A, y, oh, oa, bildir); else bildir.run();
                    }
                } else if ((y.h < oh || y.a < oa) && b.optBoolean("gol", true)) Bildir.yaz(this, id, "Gol iptal edildi", sk);
                if ("pre".equals(o.optString("st")) && "in".equals(y.st) && b.optBoolean("bas", true)) Bildir.yaz(this, id, "Maç başladı", H + " - " + A + ", " + lig);
                if (y.devre && !o.optBoolean("dv") && b.optBoolean("dev")) Bildir.yaz(this, id, "Devre", sk);
                if ((y.kh > o.optInt("kh") || y.ka > o.optInt("ka")) && b.optBoolean("kir")) Bildir.yaz(this, id, "Kırmızı kart: " + (y.kh > o.optInt("kh") ? H : A), sk);
                if ("post".equals(y.st) && !"post".equals(o.optString("st")) && b.optBoolean("bit", true)) Bildir.yaz(this, id, "Maç bitti", sk);
            }
            int sn = o == null ? 0 : o.optInt("sn");
            try { sn = Integer.parseInt(y.y.replaceAll("\\D.*", "")); } catch (Exception e) { /* devre arası */ }
            durum.put(id, new JSONObject().put("h", y.h).put("a", y.a).put("kh", y.kh).put("ka", y.ka).put("st", y.st).put("dv", y.devre || (o != null && o.optBoolean("dv"))).put("sn", sn).put("z", System.currentTimeMillis()));
            if (!"post".equals(y.st)) {
                satir.add("pre".equals(y.st) ? "Başlıyor  " + H + " - " + A : y.y + "  " + sk);
                if (ilk.isEmpty()) ilk = id;
            }
        }
        for (Iterator<String> it = durum.keys(); it.hasNext(); ) if (System.currentTimeMillis() - durum.getJSONObject(it.next()).optLong("z") > 864_00_000L) it.remove();
        Takip.depo(this).edit().putString("durum", durum.toString()).commit();
        if (benim()) ((NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE)).notify(NO, Bildir.surekli(this, satir, ilk));
        return canli;
    }
    private static void web(String id, String H, String A, Hal y, int oh, int oa, Runnable yedek) throws Exception {
        JSONObject j = new JSONObject().put("id", id).put("h", new JSONObject().put("n", H).put("s", y.h).put("logo", y.lh)).put("a", new JSONObject().put("n", A).put("s", y.a).put("logo", y.la)).put("o", new JSONArray().put(oh).put(oa)).put("kim", y.kim).put("dk", y.dk);
        MainActivity.js("(window.__gol && window.__gol(" + j + ")) ? 1 : 0", yedek);
    }

    private Hal espn(JSONObject m, Map<String, JSONObject> kaynak) throws Exception {
        SimpleDateFormat f = new SimpleDateFormat("yyyyMMdd", Locale.US);
        f.setTimeZone(TimeZone.getTimeZone("America/New_York"));
        String u = "https://site.api.espn.com/apis/site/v2/sports/soccer/" + m.getString("s") + "/scoreboard?dates=" + f.format(new Date(m.getLong("t")));
        JSONObject j = kaynak.get(u);
        if (j == null) kaynak.put(u, j = al(u));
        JSONArray ev = j.optJSONArray("events");
        for (int i = 0; ev != null && i < ev.length(); i++) {
            JSONObject e = ev.getJSONObject(i);
            if (!m.getString("id").equals(e.optString("id"))) continue;
            JSONObject c = e.getJSONArray("competitions").getJSONObject(0), s = e.getJSONObject("status"), t = s.getJSONObject("type");
            Hal y = new Hal();
            y.st = t.optString("state", "pre");
            y.devre = "STATUS_HALFTIME".equals(t.optString("name"));
            y.y = y.devre ? "Devre" : s.optString("displayClock", "").replace("'+", "+");
            String evId = "";
            JSONArray q = c.getJSONArray("competitors");
            for (int k = 0; k < q.length(); k++) {
                JSONObject x = q.getJSONObject(k), tk = x.getJSONObject("team");
                int sk = 0;
                try { sk = Integer.parseInt(x.optString("score", "0")); } catch (Exception z) { /* boş skor */ }
                if ("home".equals(x.optString("homeAway"))) { y.h = sk; y.lh = tk.optString("logo"); evId = tk.optString("id"); }
                else { y.a = sk; y.la = tk.optString("logo"); }
            }
            JSONArray d = c.optJSONArray("details");
            for (int k = 0; d != null && k < d.length(); k++) {
                JSONObject x = d.getJSONObject(k), xt = x.optJSONObject("team"), ck = x.optJSONObject("clock");
                if (x.optBoolean("redCard")) { if (xt != null && evId.equals(xt.optString("id"))) y.kh++; else y.ka++; }
                if (!x.optBoolean("scoringPlay") || x.optBoolean("shootout")) continue;
                JSONArray oy = x.optJSONArray("athletesInvolved");
                y.kim = oy != null && oy.length() > 0 ? oy.getJSONObject(0).optString("displayName") + (x.optBoolean("ownGoal") ? " (k.k.)" : x.optBoolean("penaltyKick") ? " (pen.)" : "") : "";
                y.dk = ck == null ? "" : ck.optString("displayValue").replace("'+", "+");
            }
            return y;
        }
        return null;
    }

    private static String sade(String s) { return Normalizer.normalize(s.toLowerCase(new Locale("tr")).replace('ı', 'i'), Normalizer.Form.NFD).replaceAll("[^a-z0-9 ]", ""); }
    private static boolean benzer(String a, String b) {
        for (String x : sade(a).split(" ")) if (x.length() > 4) for (String y : sade(b).split(" ")) if (y.length() > 4 && x.startsWith(y.substring(0, 5))) return true;
        return false;
    }
    private Hal iddaa(JSONObject m, Map<String, JSONObject> kaynak) throws Exception {
        String u = "https://sportsbookv2.iddaa.com/sportsbook/events?st=1&type=1&version=0";
        JSONObject j = kaynak.get(u);
        if (j == null) kaynak.put(u, j = al(u));
        JSONObject v = j.getJSONObject("data"), sc = v.optJSONObject("sc");
        long id = m.optLong("i");
        JSONArray ev = v.optJSONArray("events");
        // TFF fikstüründen izlenen maçın bülten numarası saat ve takım adından bulunur
        for (int i = 0; id == 0 && ev != null && i < ev.length(); i++) {
            JSONObject e = ev.getJSONObject(i);
            if (Math.abs(e.optLong("d") * 1000 - m.optLong("t")) < 1200_000L && benzer(m.optString("h"), e.optString("hn")) && benzer(m.optString("a"), e.optString("an"))) id = e.optLong("i");
        }
        JSONObject s = sc == null ? null : sc.optJSONObject(String.valueOf(id));
        if (s == null) return null;
        Hal y = new Hal();
        JSONObject h = s.getJSONObject("ht"), a = s.getJSONObject("at");
        int dv = s.optInt("s"), dk = s.optInt("min");
        y.h = h.optInt("r"); y.a = a.optInt("r"); y.kh = h.optInt("rc"); y.ka = a.optInt("rc");
        y.st = "in"; y.devre = dv == 4;
        y.y = y.devre ? "Devre" : dv == 2 && dk > 45 ? "45+" + (dk - 45) + "'" : dv == 3 && dk > 90 ? "90+" + (dk - 90) + "'" : dk + "'";
        y.dk = y.devre ? "" : y.y;
        return y;
    }

    private static byte[] bayt(String u) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(u).openConnection();
        try {
            c.setConnectTimeout(10_000); c.setReadTimeout(15_000);
            c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android " + Build.VERSION.RELEASE + ") Tribuncep/1.0");
            if (c.getResponseCode() != 200) throw new Exception("HTTP " + c.getResponseCode());
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            try (InputStream i = c.getInputStream()) { byte[] b = new byte[16384]; int n; while ((n = i.read(b)) > 0) o.write(b, 0, n); }
            return o.toByteArray();
        } finally { c.disconnect(); }
    }
    private static JSONObject al(String u) throws Exception { return new JSONObject(new String(bayt(u), "UTF-8")); }
    private Bitmap logo(String u) {
        if (u == null || !u.startsWith("https://")) return null;
        Bitmap b = logolar.get(u);
        if (b == null) try {
            byte[] d = bayt(u.contains("a.espncdn.com/i/") ? "https://a.espncdn.com/combiner/i?img=" + u.substring(u.indexOf("/i/")) + "&w=128&h=128" : u);
            b = BitmapFactory.decodeByteArray(d, 0, d.length);
            if (b != null) { if (b.getWidth() > 160) b = Bitmap.createScaledBitmap(b, 128, 128, true); logolar.put(u, b); }
        } catch (Exception e) { return null; }
        return b;
    }
}
