package de.gpshansl.tolinowaker;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.PowerManager;
import android.os.SystemClock;
import android.util.Log;

/** Einstellungen, Alarm-Planung und Wakelock. */
final class Waker {
    static final String TAG = "TolinoWaker";
    static final String ACTION_WAKE = "de.gpshansl.tolinowaker.WAKE";

    static final int DEFAULT_INTERVAL_S = 120;
    static final int DEFAULT_HOLD_S = 20;

    private static PowerManager.WakeLock wakeLock;

    private Waker() {}

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("waker", Context.MODE_PRIVATE);
    }

    static boolean enabled(Context c) {
        return prefs(c).getBoolean("enabled", true);
    }

    static int intervalS(Context c) {
        return Math.max(30, prefs(c).getInt("interval", DEFAULT_INTERVAL_S));
    }

    static int holdS(Context c) {
        return Math.max(5, prefs(c).getInt("hold", DEFAULT_HOLD_S));
    }

    private static PendingIntent wakeIntent(Context c) {
        Intent i = new Intent(c, WakeReceiver.class).setAction(ACTION_WAKE);
        return PendingIntent.getBroadcast(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT);
    }

    /**
     * Naechsten Weckalarm setzen. setExact + ELAPSED_REALTIME_WAKEUP: Der
     * AlarmManager reiht ihn mit allen anderen Alarmen ein und programmiert
     * die RTC beim Einschlafen auf den fruehesten - unser Termin geht also
     * nicht mehr verloren. ELAPSED_REALTIME laeuft im Tiefschlaf weiter und
     * ist unabhaengig von Uhrzeit-Aenderungen.
     */
    static void schedule(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        PendingIntent pi = wakeIntent(c);
        if (!enabled(c)) {
            am.cancel(pi);
            Log.i(TAG, "deaktiviert, Alarm geloescht");
            return;
        }
        long at = SystemClock.elapsedRealtime() + intervalS(c) * 1000L;
        am.setExact(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi);
        Log.i(TAG, "naechster Weckruf in " + intervalS(c) + "s");
    }

    /** CPU fuer ein paar Sekunden wach halten, bis service.sh uebernimmt. */
    static synchronized void holdAwake(Context c) {
        if (wakeLock == null) {
            PowerManager pm = (PowerManager) c.getSystemService(Context.POWER_SERVICE);
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tolino_waker");
            wakeLock.setReferenceCounted(false);
        }
        wakeLock.acquire(holdS(c) * 1000L);
    }
}
