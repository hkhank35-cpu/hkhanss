package com.tribuncep.app;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.util.Log;

import androidx.core.app.NotificationManagerCompat;
import androidx.core.content.ContextCompat;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/** Takip edilen maçların planı. Oynanan maç varsa servisi başlatır, yoksa sıradaki maça alarm kurar. */
final class Takip {
    static final long ONCE = 60_000L, SURE = 3 * 3600_000L + 1800_000L;

    static SharedPreferences depo(Context c) { return c.getSharedPreferences("takip", Context.MODE_PRIVATE); }
    private static JSONObject oku(Context c, String k) { try { return new JSONObject(depo(c).getString(k, "{}")); } catch (Exception e) { return new JSONObject(); } }
    static JSONObject plan(Context c) { return oku(c, "plan"); }
    static JSONObject durum(Context c) { return oku(c, "durum"); }

    static void kaydet(Context c, String json) {
        try { new JSONObject(json); } catch (Exception e) { return; }
        depo(c).edit().putString("plan", json).apply();
        kur(c);
    }
    /** Şu an oynanan ve bittiği bilinmeyen maçlar */
    static List<JSONObject> simdi(Context c) {
        List<JSONObject> r = new ArrayList<>();
        JSONArray l = plan(c).optJSONArray("l");
        JSONObject d = durum(c);
        long n = System.currentTimeMillis();
        for (int i = 0; l != null && i < l.length(); i++) {
            JSONObject m = l.optJSONObject(i);
            if (m == null) continue;
            long t = m.optLong("t");
            JSONObject o = d.optJSONObject(m.optString("id"));
            if (n >= t - ONCE - 5000 && n < t + SURE && (o == null || !"post".equals(o.optString("st")))) r.add(m);
        }
        return r;
    }
    static void kur(Context c) {
        if (NotificationManagerCompat.from(c).areNotificationsEnabled() && !simdi(c).isEmpty()) {
            try { ContextCompat.startForegroundService(c, new Intent(c, TakipServis.class)); }
            catch (Exception e) { Log.w("Tribuncep", "servis başlatılamadı", e); }
        }
        long n = System.currentTimeMillis(), s = Long.MAX_VALUE;
        JSONArray l = plan(c).optJSONArray("l");
        for (int i = 0; l != null && i < l.length(); i++) {
            JSONObject m = l.optJSONObject(i);
            long t = m == null ? 0 : m.optLong("t") - ONCE;
            if (t > n) s = Math.min(s, t);
        }
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        PendingIntent p = PendingIntent.getBroadcast(c, 1, new Intent(c, Alici.class).setAction("com.tribuncep.app.MAC"), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        am.cancel(p);
        if (s == Long.MAX_VALUE) return;
        if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, s, p);
        else am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, s, p);
    }
}
