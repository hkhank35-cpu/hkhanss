package com.tribuncep.app;

import android.Manifest;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.PowerManager;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.Settings;
import android.speech.tts.TextToSpeech;
import android.webkit.JavascriptInterface;

import androidx.activity.OnBackPressedCallback;
import androidx.core.app.NotificationManagerCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsControllerCompat;

import com.getcapacitor.BridgeActivity;

import java.lang.ref.WeakReference;
import java.util.Locale;

/** Tribüncep: Capacitor arayüzü + bildirim izni, arka plan takibi, sesli anons, titreşim ve geri tuşu. */
public class MainActivity extends BridgeActivity {
    private static WeakReference<MainActivity> acik = new WeakReference<>(null);
    static volatile boolean onde = false;
    private TextToSpeech tts;
    private boolean ttsHazir = false;
    private volatile String bekleyenMac = "";

    @Override
    public void onCreate(Bundle b) {
        super.onCreate(b);
        acik = new WeakReference<>(this);
        renk(true);
        if (b == null) bekleyenMac = macOku(getIntent());
        Bildir.kanallar(this);
        getBridge().getWebView().getSettings().setTextZoom(100);
        getBridge().getWebView().getSettings().setMediaPlaybackRequiresUserGesture(false);
        getBridge().getWebView().addJavascriptInterface(new Api(), "TCNative");
        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override public void handleOnBackPressed() {
                getBridge().getWebView().evaluateJavascript("(window.__geri && window.__geri()) ? 1 : 0", v -> { if (!"1".equals(v)) moveTaskToBack(true); });
            }
        });
    }
    @Override public void onRequestPermissionsResult(int k, String[] i, int[] r) { super.onRequestPermissionsResult(k, i, r); if (k == 35) Takip.kur(getApplicationContext()); }
    @Override public void onResume() { super.onResume(); onde = true; }
    @Override public void onPause() { onde = false; super.onPause(); }
    @Override public void onDestroy() { if (tts != null) tts.shutdown(); super.onDestroy(); }
    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        String m = macOku(i);
        if (!m.isEmpty()) js("window.__macAc && window.__macAc('" + m + "')");
    }
    private static String macOku(Intent i) {
        String m = i == null ? null : i.getStringExtra("mac");
        return m != null && m.matches("[a-z0-9]{1,24}") ? m : "";
    }
    static void js(String s) { js(s, null); }
    /** Arayüz 1 döndürmezse (henüz yüklenmemiş ya da kapanmış) yedek iş çalışır */
    static void js(String s, Runnable yedek) {
        MainActivity a = acik.get();
        if (a == null || a.isDestroyed()) { if (yedek != null) yedek.run(); return; }
        a.runOnUiThread(() -> {
            if (a.isDestroyed() || a.getBridge() == null) { if (yedek != null) yedek.run(); return; }
            a.getBridge().getWebView().evaluateJavascript(s, v -> { if (yedek != null && !"1".equals(v)) yedek.run(); });
        });
    }
    private void renk(boolean koyu) {
        int c = Color.parseColor(koyu ? "#07211b" : "#eaf0ec");
        getWindow().setStatusBarColor(c);
        getWindow().setNavigationBarColor(c);
        WindowInsetsControllerCompat ic = WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
        ic.setAppearanceLightStatusBars(!koyu);
        ic.setAppearanceLightNavigationBars(!koyu);
    }

    class Api {
        @JavascriptInterface public boolean izinVar() { return NotificationManagerCompat.from(MainActivity.this).areNotificationsEnabled(); }
        @JavascriptInterface public void izin() {
            runOnUiThread(() -> {
                if (izinVar()) return;
                boolean soruldu = getPreferences(0).getBoolean("soruldu", false);
                if (Build.VERSION.SDK_INT >= 33 && (!soruldu || shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))) {
                    getPreferences(0).edit().putBoolean("soruldu", true).apply();
                    requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 35);
                }
            });
        }
        /** İzin daha önce reddedildiyse sistem ayarını açar */
        @JavascriptInterface public void izinAyar() {
            if (Build.VERSION.SDK_INT >= 26) startActivity(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
        }
        @JavascriptInterface public void takip(String json) { Takip.kaydet(getApplicationContext(), json); }
        @JavascriptInterface public String acilis() { String m = bekleyenMac; bekleyenMac = ""; return m; }
        @JavascriptInterface public void tema(String t) { runOnUiThread(() -> renk(!"acik".equals(t))); }
        @JavascriptInterface public void pil() {
            PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
            try {
                if (pm.isIgnoringBatteryOptimizations(getPackageName())) startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS));
                else startActivity(new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName())));
            } catch (Exception e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); }
        }
        @JavascriptInterface public void golDene(String h, String a) { Bildir.gol(getApplicationContext(), "dene", h, a, 2, 1, true, "Deneme", "67'", "Deneme bildirimi", null, null); }
        @JavascriptInterface public void titre(int ms) {
            Vibrator v = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
            if (v == null) return;
            int d = Math.max(10, Math.min(ms, 500));
            if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createOneShot(d, VibrationEffect.DEFAULT_AMPLITUDE)); else v.vibrate(d);
        }
        @JavascriptInterface public void konus(String s) {
            runOnUiThread(() -> {
                if (tts != null) { if (ttsHazir) tts.speak(s, TextToSpeech.QUEUE_ADD, null, "tc"); return; }
                tts = new TextToSpeech(MainActivity.this, d -> {
                    if (d != TextToSpeech.SUCCESS) return;
                    tts.setLanguage(new Locale("tr", "TR"));
                    ttsHazir = true;
                    tts.speak(s, TextToSpeech.QUEUE_ADD, null, "tc");
                });
            });
        }
    }
}
