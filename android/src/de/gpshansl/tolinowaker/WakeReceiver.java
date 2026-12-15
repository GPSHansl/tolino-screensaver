package de.gpshansl.tolinowaker;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Weckalarm und Neustart: Wakelock nehmen und naechsten Alarm planen. */
public class WakeReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent intent) {
        if (Waker.ACTION_WAKE.equals(intent.getAction())) {
            // Der AlarmManager haelt die CPU nur waehrend onReceive wach
            Waker.holdAwake(c);
        }
        Waker.schedule(c);
    }
}
