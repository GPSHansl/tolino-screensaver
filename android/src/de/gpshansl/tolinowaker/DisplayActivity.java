package de.gpshansl.tolinowaker;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.FileObserver;
import android.os.Handler;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.CompoundButton;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.FileReader;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Vollbild-Anzeige des Dashboard-Bildes. Tippen blendet das Bedienfeld ein
 * (Intervall, Jetzt aktualisieren, Thalia oeffnen). update.sh holt diese
 * Activity vor dem Neuzeichnen nach vorne, damit beim kurzen Aufwachen das
 * Dashboard statt der Thalia-Oberflaeche erscheint.
 */
public class DisplayActivity extends Activity
        implements View.OnClickListener, CompoundButton.OnCheckedChangeListener, Runnable {
    // Keine anonymen Klassen: javac >= 21 schreibt dafuer MethodParameters ohne
    // Namen, an denen d8 aus build-tools 33 abstuerzt
    private static final int ID_UPDATE = 1, ID_THALIA = 2, ID_CLOSE = 3;

    static final String TOLINO_DIR = "/data/local/tmp/tolino-screensaver";
    static final String IMAGE = TOLINO_DIR + "/current.jpg";
    static final String LOG = TOLINO_DIR + "/update.log";
    static final String THALIA_PKG = "de.telekom.epub";
    static final int[] INTERVALS_MIN = {1, 2, 5, 15, 30, 60};
    static final long PANEL_TIMEOUT_MS = 60000;

    private final Handler handler = new Handler();
    private ImageView image;
    private TextView placeholder;
    private LinearLayout panel;
    private TextView status;
    private LinearLayout intervalRow;
    private FileObserver observer;
    private long shownMtime = -1;


    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.WHITE);

        image = new ImageView(this);
        image.setScaleType(ImageView.ScaleType.FIT_CENTER);
        root.addView(image, new FrameLayout.LayoutParams(-1, -1));

        placeholder = text("Noch kein Bild vorhanden.\nTippen fuer Einstellungen.", 26, false);
        placeholder.setGravity(Gravity.CENTER);
        root.addView(placeholder, new FrameLayout.LayoutParams(-1, -1));

        panel = buildPanel();
        panel.setVisibility(View.GONE);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        lp.setMargins(24, 24, 24, 24);
        root.addView(panel, lp);

        root.setOnClickListener(this);
        setContentView(root);

        // Neues Bild (z. B. nach "Jetzt aktualisieren") sofort anzeigen
        observer = new ImageObserver(this);
    }

    @Override
    protected void onResume() {
        super.onResume();
        observer.startWatching();
        loadImage();
        updateStatus();
    }

    @Override
    protected void onPause() {
        observer.stopWatching();
        panel.setVisibility(View.GONE);
        handler.removeCallbacks(this);
        super.onPause();
    }

    private void loadImage() {
        File f = new File(IMAGE);
        if (!f.canRead()) {
            placeholder.setVisibility(View.VISIBLE);
            return;
        }
        if (f.lastModified() == shownMtime) return;
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inPreferredConfig = Bitmap.Config.RGB_565;
        Bitmap b = BitmapFactory.decodeFile(IMAGE, o);
        if (b == null) return; // gerade im Schreiben - FileObserver meldet sich wieder
        image.setImageBitmap(b);
        shownMtime = f.lastModified();
        placeholder.setVisibility(View.GONE);
    }

    // --- Bedienfeld ---

    private LinearLayout buildPanel() {
        LinearLayout p = new LinearLayout(this);
        p.setOrientation(LinearLayout.VERTICAL);
        p.setPadding(28, 20, 28, 20);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(Color.WHITE);
        bg.setStroke(4, Color.BLACK);
        bg.setCornerRadius(12);
        p.setBackgroundDrawable(bg);
        p.setClickable(true); // Tippen ins Feld schliesst es nicht

        p.addView(text("Tolino Dashboard", 30, true));
        status = text("", 22, false);
        status.setPadding(0, 8, 0, 16);
        p.addView(status);

        p.addView(text("Aktualisierung alle:", 24, true));
        intervalRow = new LinearLayout(this);
        for (int min : INTERVALS_MIN) {
            Button b = button(min + " min", 0);
            b.setTag(min * 60);
            intervalRow.addView(b, new LinearLayout.LayoutParams(0, -2, 1));
        }
        p.addView(intervalRow);

        CheckBox front = new CheckBox(this);
        front.setText("Beim Einschlafen Dashboard statt Thalia zeigen");
        front.setTextSize(22);
        front.setTextColor(Color.BLACK);
        front.setChecked(Waker.prefs(this).getBoolean("front", true));
        front.setOnCheckedChangeListener(this);
        front.setPadding(front.getPaddingLeft(), 16, 0, 16);
        p.addView(front);

        LinearLayout actions = new LinearLayout(this);
        actions.addView(button("Jetzt aktualisieren", ID_UPDATE), new LinearLayout.LayoutParams(0, -2, 1));
        actions.addView(button("Thalia oeffnen", ID_THALIA), new LinearLayout.LayoutParams(0, -2, 1));
        actions.addView(button("Schliessen", ID_CLOSE), new LinearLayout.LayoutParams(0, -2, 1));
        p.addView(actions);
        return p;
    }

    // --- Ereignisse ---

    @Override
    public void onClick(View v) {
        if (v.getTag() instanceof Integer) { setInterval((Integer) v.getTag()); return; }
        switch (v.getId()) {
            case ID_UPDATE: requestUpdate(); break;
            case ID_THALIA: openThalia(); break;
            case ID_CLOSE: panel.setVisibility(View.GONE); break;
            default: togglePanel(); // Tippen aufs Bild
        }
    }

    @Override
    public void onCheckedChanged(CompoundButton b, boolean on) {
        Waker.prefs(this).edit().putBoolean("front", on).commit();
        touchPanel();
    }

    /** Bedienfeld nach PANEL_TIMEOUT_MS ausblenden. */
    @Override
    public void run() {
        panel.setVisibility(View.GONE);
    }

    void imageChanged() {
        loadImage();
        updateStatus();
    }

    /** Meldet ein neues current.jpg (kommt im Hintergrund-Thread). */
    private static final class ImageObserver extends FileObserver {
        private final DisplayActivity activity;
        ImageObserver(DisplayActivity a) {
            super(TOLINO_DIR, FileObserver.MOVED_TO | FileObserver.CLOSE_WRITE);
            activity = a;
        }
        @Override public void onEvent(int event, String path) {
            if ("current.jpg".equals(path)) activity.handler.post(new Reload(activity));
        }
    }

    private static final class Reload implements Runnable {
        private final DisplayActivity activity;
        Reload(DisplayActivity a) { activity = a; }
        @Override public void run() { activity.imageChanged(); }
    }

    private void togglePanel() {
        if (panel.getVisibility() == View.VISIBLE) {
            panel.setVisibility(View.GONE);
        } else {
            updateStatus();
            panel.setVisibility(View.VISIBLE);
            touchPanel();
        }
    }

    private void touchPanel() {
        handler.removeCallbacks(this);
        handler.postDelayed(this, PANEL_TIMEOUT_MS);
    }

    private void setInterval(int seconds) {
        Waker.prefs(this).edit().putInt("interval", seconds).commit();
        Waker.schedule(this);
        updateStatus();
        touchPanel();
    }

    private void requestUpdate() {
        // service.sh prueft diese Datei alle paar Sekunden
        try {
            new FileOutputStream(new File(getFilesDir(), "update_now")).close();
            Waker.holdAwake(this);
            status.setText("Update angefordert - dauert ca. 20 Sekunden ...");
        } catch (Exception e) {
            status.setText("Fehler: " + e.getMessage());
        }
        touchPanel();
    }

    private void openThalia() {
        Intent i = getPackageManager().getLaunchIntentForPackage(THALIA_PKG);
        if (i == null) {
            status.setText("Thalia-App (" + THALIA_PKG + ") nicht gefunden");
            return;
        }
        startActivity(i);
    }

    private void updateStatus() {
        if (status == null) return;
        SimpleDateFormat hm = new SimpleDateFormat("HH:mm", Locale.GERMANY);
        int interval = Waker.intervalS(this);
        StringBuilder s = new StringBuilder();
        File f = new File(IMAGE);
        s.append(f.exists() ? "Bild vom " + hm.format(new Date(f.lastModified())) : "Noch kein Bild");
        s.append("  ·  Intervall ").append(interval / 60).append(" min");
        if (!Waker.enabled(this)) s.append(" (Wecken aus)");
        String last = lastLogLine();
        if (last != null) s.append("\nLetzter Eintrag: ").append(last);
        status.setText(s);

        for (int i = 0; i < intervalRow.getChildCount(); i++) {
            Button b = (Button) intervalRow.getChildAt(i);
            boolean sel = ((Integer) b.getTag()) == interval;
            b.setTypeface(null, sel ? Typeface.BOLD : Typeface.NORMAL);
            b.setText((sel ? "▶ " : "") + ((Integer) b.getTag()) / 60 + " min");
        }
    }

    private static String lastLogLine() {
        String last = null;
        try {
            BufferedReader r = new BufferedReader(new FileReader(LOG));
            try {
                String l;
                while ((l = r.readLine()) != null) {
                    if (!l.contains("---")) last = l;
                }
            } finally {
                r.close();
            }
        } catch (Exception ignored) {
        }
        return last;
    }

    // --- Hilfen fuer gut lesbare E-Ink-Bedienung ---

    private TextView text(String s, int sp, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(sp);
        t.setTextColor(Color.BLACK);
        if (bold) t.setTypeface(null, Typeface.BOLD);
        return t;
    }

    private Button button(String label, int id) {
        Button b = new Button(this);
        b.setText(label);
        b.setTextSize(20);
        if (id != 0) b.setId(id);
        b.setOnClickListener(this);
        b.setLayoutParams(new ViewGroup.LayoutParams(-2, -2));
        return b;
    }
}
