package com.tribuncep.app;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Maç saati alarmı, telefonun yeniden açılması ve uygulama güncellemesi sonrası takibi sürdürür. */
public class Alici extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) { Takip.kur(c.getApplicationContext()); }
}
