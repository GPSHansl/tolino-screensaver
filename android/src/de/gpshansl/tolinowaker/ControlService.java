package de.gpshansl.tolinowaker;

import android.app.Service;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.IBinder;

/**
 * Steuerung von der Shell aus, z. B.:
 *   am startservice -n de.gpshansl.tolinowaker/.ControlService --ei interval 120
 *   am startservice -n de.gpshansl.tolinowaker/.ControlService --ez enabled false
 * Extras: interval (s), hold (s, Wakelock pro Weckruf), enabled (bool).
 * Ein Start ohne Extras plant den Alarm nur neu.
 */
public class ControlService extends Service {
    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null) {
            SharedPreferences.Editor e = Waker.prefs(this).edit();
            if (intent.hasExtra("interval")) e.putInt("interval", intent.getIntExtra("interval", Waker.DEFAULT_INTERVAL_S));
            if (intent.hasExtra("hold")) e.putInt("hold", intent.getIntExtra("hold", Waker.DEFAULT_HOLD_S));
            if (intent.hasExtra("enabled")) e.putBoolean("enabled", intent.getBooleanExtra("enabled", true));
            e.commit();
        }
        Waker.schedule(this);
        stopSelf(startId);
        return START_NOT_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
