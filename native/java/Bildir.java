package com.tribuncep.app;

import android.annotation.SuppressLint;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.media.AudioAttributes;
import android.net.Uri;
import android.os.Build;
import android.view.View;
import android.widget.RemoteViews;

import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;

import java.util.List;

/** Bildirim kanalları ve görünümleri; gol bildirimi kare kare oynayan özel düzen kullanır. */
@SuppressLint("MissingPermission")
final class Bildir {
    private static final int PIRINC = 0xFFE6C27C;
    private static final long[] TITRESIM = {0, 120, 80, 120, 80, 420};

    private static Uri ses(Context c) { return Uri.parse(ContentResolver.SCHEME_ANDROID_RESOURCE + "://" + c.getPackageName() + "/raw/gol"); }
    static void kanallar(Context c) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager n = c.getSystemService(NotificationManager.class);
        NotificationChannel g = new NotificationChannel("gol", "Goller", NotificationManager.IMPORTANCE_HIGH);
        g.setDescription("Takip ettiğin maçlarda gol olunca");
        g.setSound(ses(c), new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build());
        g.enableVibration(true); g.setVibrationPattern(TITRESIM);
        g.enableLights(true); g.setLightColor(PIRINC);
        n.createNotificationChannel(g);
        n.createNotificationChannel(new NotificationChannel("mac", "Maç olayları", NotificationManager.IMPORTANCE_DEFAULT));
        NotificationChannel s = new NotificationChannel("canli", "Canlı skor", NotificationManager.IMPORTANCE_LOW);
        s.setDescription("Maç sürerken skoru bildirim panelinde gösterir"); s.setShowBadge(false);
        n.createNotificationChannel(s);
    }
    private static PendingIntent ac(Context c, String id) {
        Intent i = new Intent(c, MainActivity.class).setAction("mac." + id).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        if (!id.isEmpty() && !"dene".equals(id)) i.putExtra("mac", id);
        return PendingIntent.getActivity(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }
    private static NotificationCompat.Builder taban(Context c, String kanal, String id) {
        return new NotificationCompat.Builder(c, kanal).setSmallIcon(R.drawable.ic_bildirim).setColor(PIRINC).setContentIntent(ac(c, id)).setVisibility(NotificationCompat.VISIBILITY_PUBLIC);
    }
    static Notification surekli(Context c, List<String> l, String id) {
        NotificationCompat.Builder b = taban(c, "canli", id).setOngoing(true).setOnlyAlertOnce(true).setSilent(true).setShowWhen(false).setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE);
        if (l.isEmpty()) return b.setContentTitle("Canlı skor takibi").setContentText("Maçların izleniyor").build();
        b.setContentTitle(l.get(0));
        if (l.size() > 1) {
            NotificationCompat.InboxStyle s = new NotificationCompat.InboxStyle().setBigContentTitle("Canlı skor");
            for (String x : l.subList(0, Math.min(7, l.size()))) s.addLine(x);
            b.setContentText((l.size() - 1) + " maç daha izleniyor").setStyle(s);
        } else b.setContentText("Gol olunca haber veririz");
        return b.build();
    }
    static void yaz(Context c, String id, String baslik, String metin) {
        NotificationManagerCompat.from(c).notify("m" + id, baslik.hashCode(), taban(c, "mac", id).setContentTitle(baslik).setContentText(metin).setAutoCancel(true).build());
    }
    static void gol(Context c, String id, String H, String A, int h, int a, boolean ev, String kim, String dk, String lig, Bitmap lh, Bitmap la) {
        String alt = (kim == null || kim.isEmpty() ? (ev ? H : A) + " attı" : kim) + (dk == null || dk.isEmpty() ? "" : ", " + dk), skor = H + " " + h + "-" + a + " " + A;
        RemoteViews k = new RemoteViews(c.getPackageName(), R.layout.gol_kucuk), b = new RemoteViews(c.getPackageName(), R.layout.gol_buyuk);
        k.setTextViewText(R.id.skor, skor);
        k.setTextViewText(R.id.alt, "Gol! " + alt);
        b.setTextViewText(R.id.evAd, H);
        b.setTextViewText(R.id.depAd, A);
        b.setTextViewText(R.id.skor, h + " - " + a);
        b.setTextViewText(R.id.alt, alt);
        b.setTextViewText(R.id.lig, lig);
        if (lh != null && la != null) { b.setImageViewBitmap(R.id.evLogo, lh); b.setImageViewBitmap(R.id.depLogo, la); }
        else { b.setViewVisibility(R.id.evLogo, View.GONE); b.setViewVisibility(R.id.depLogo, View.GONE); }
        NotificationManagerCompat.from(c).notify("g" + id, 1, taban(c, "gol", id).setContentTitle("Gol! " + skor).setContentText(alt)
            .setStyle(new NotificationCompat.DecoratedCustomViewStyle()).setCustomContentView(k).setCustomHeadsUpContentView(k).setCustomBigContentView(b)
            .setCategory(NotificationCompat.CATEGORY_EVENT).setPriority(NotificationCompat.PRIORITY_MAX).setSound(ses(c)).setVibrate(TITRESIM).setAutoCancel(true).build());
    }
}
