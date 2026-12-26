#!/usr/bin/env bash
set -e

mkdir -p app/src/main/res/values
mkdir -p app/src/main/res/mipmap-mdpi app/src/main/res/mipmap-hdpi app/src/main/res/mipmap-xhdpi app/src/main/res/mipmap-xxhdpi app/src/main/res/mipmap-xxxhdpi
rm -rf app/src/main/res/mipmap-anydpi-v26

if [ -f "app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" ]; then
  for d in mipmap-mdpi mipmap-hdpi mipmap-xhdpi mipmap-xxhdpi; do
    cp -f app/src/main/res/mipmap-xxxhdpi/ic_launcher.png "app/src/main/res/${d}/ic_launcher.png"
    cp -f app/src/main/res/mipmap-xxxhdpi/ic_launcher.png "app/src/main/res/${d}/ic_launcher_round.png"
  done
  cp -f app/src/main/res/mipmap-xxxhdpi/ic_launcher.png app/src/main/res/mipmap-xxxhdpi/ic_launcher_round.png
fi

printf '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">NOX REVIVE MOBILE</string>\n</resources>\n' > app/src/main/res/values/strings.xml

python3 -c '
import re, os
p = "app/src/main/AndroidManifest.xml"
s = open(p).read()
s = re.sub(r"android:label=\"[^\"]*\"", "android:label=\"NOX REVIVE MOBILE\"", s)
if "android:icon=" not in s:
  s = s.replace("<application", "<application android:icon=\"@mipmap/ic_launcher\" android:roundIcon=\"@mipmap/ic_launcher_round\"", 1)
else:
  s = re.sub(r"android:icon=\"[^\"]*\"", "android:icon=\"@mipmap/ic_launcher\"", s)
  s = re.sub(r"android:roundIcon=\"[^\"]*\"", "android:roundIcon=\"@mipmap/ic_launcher_round\"", s)
open(p, "w").write(s)
os.makedirs("app/src/main/java/com/opennox/android", exist_ok=True)
'

cat << 'EOF' > app/src/main/java/com/opennox/android/NoxLauncherActivity.java
package com.opennox.android;

import android.Manifest;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.Settings;
import android.system.Os;
import android.text.InputType;
import android.util.TypedValue;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.widget.LinearLayout;
import android.widget.RelativeLayout;
import android.widget.TextView;
import org.libsdl.app.SDLActivity;
import java.io.File;

public class NoxLauncherActivity extends SDLActivity {
    private TouchOverlayView touchOverlay;
    private TextView watermarkText, modeToggleBtn, editBtn, keyBtn;
    private View hiddenKeyTarget;
    private boolean isControlsMode = false, isEditMode = false, isKeyboardOpen = false;
    private String gameDataPath;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        File dl = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        File nox = new File(dl, "noxrpg");
        if (!nox.exists()) nox.mkdirs();
        gameDataPath = nox.getAbsolutePath();
        try {
            Os.setenv("NOX_DATA_DIR", gameDataPath, true);
            Os.setenv("SDL_HINT_TOUCH_MOUSE_EVENTS", "1", true);
            Os.setenv("SDL_HINT_ANDROID_TRAP_BACK_BUTTON", "1", true);
        } catch (Exception e) {}

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            WindowManager.LayoutParams lp = getWindow().getAttributes();
            lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
            getWindow().setAttributes(lp);
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !Environment.isExternalStorageManager()) {
            try {
                startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:" + getPackageName())));
            } catch (Exception e) {
                startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String__ARR__{Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE}, 101);
        }

        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        hideSystemUI();

        ViewGroup root = (ViewGroup) mLayout;
        if (root != null) {
            hiddenKeyTarget = new View(this) {
                @Override public boolean onCheckIsTextEditor() { return true; }
                @Override public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
                    outAttrs.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD;
                    outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_ACTION_DONE;
                    return new BaseInputConnection(this, false) {
                        @Override public boolean commitText(CharSequence text, int newCursorPosition) { sendText(text); return true; }
                        @Override public boolean deleteSurroundingText(int b, int a) {
                            for (int i = 0; i < b; i++) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DEL); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DEL); }
                            return true;
                        }
                    };
                }
            };
            hiddenKeyTarget.setFocusable(true);
            hiddenKeyTarget.setFocusableInTouchMode(true);
            root.addView(hiddenKeyTarget, new RelativeLayout.LayoutParams(1, 1));

            touchOverlay = new TouchOverlayView(this);
            touchOverlay.setHudVisible(false);
            root.addView(touchOverlay, new RelativeLayout.LayoutParams(-1, -1));

            watermarkText = new TextView(this);
            watermarkText.setText("NOX REVIVE MOBILE BY: BRO_ERMAN101");
            watermarkText.setTextColor(Color.WHITE);
            watermarkText.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
            watermarkText.setTypeface(Typeface.DEFAULT_BOLD);
            watermarkText.setShadowLayer(4f, 1f, 1f, Color.BLACK);
            RelativeLayout.LayoutParams wm = new RelativeLayout.LayoutParams(-2, -2);
            wm.addRule(RelativeLayout.ALIGN_PARENT_BOTTOM);
            wm.addRule(RelativeLayout.CENTER_HORIZONTAL);
            wm.bottomMargin = 2;
            root.addView(watermarkText, wm);

            LinearLayout bar = new LinearLayout(this);
            RelativeLayout.LayoutParams bp = new RelativeLayout.LayoutParams(-2, -2);
            bp.addRule(RelativeLayout.ALIGN_PARENT_TOP);
            bp.addRule(RelativeLayout.CENTER_HORIZONTAL);
            bp.topMargin = 10;

            modeToggleBtn = makeBtn(" 1 ", Color.BLACK, Color.argb(225, 255, 215, 80));
            editBtn = makeBtn("EDIT", Color.YELLOW, Color.argb(180, 40, 30, 10));
            editBtn.setVisibility(View.GONE);
            keyBtn = makeBtn("ABC", Color.CYAN, Color.argb(180, 15, 35, 45));

            LinearLayout.LayoutParams lpBtn = new LinearLayout.LayoutParams(-2, -2);
            lpBtn.leftMargin = 10;
            bar.addView(modeToggleBtn);
            bar.addView(editBtn, lpBtn);
            bar.addView(keyBtn, lpBtn);
            root.addView(bar, bp);

            modeToggleBtn.setOnClickListener(v -> toggleMode());
            keyBtn.setOnClickListener(v -> toggleKeyboard());
            editBtn.setOnClickListener(v -> {
                isEditMode = !isEditMode;
                touchOverlay.setEditMode(isEditMode);
                editBtn.setText(isEditMode ? "SAVE" : "EDIT");
            });
        }
    }

    private TextView makeBtn(String t, int fg, int bg) {
        TextView tv = new TextView(this);
        tv.setText(t); tv.setTextColor(fg);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        tv.setTypeface(Typeface.DEFAULT_BOLD);
        tv.setBackgroundColor(bg);
        tv.setPadding(24, 10, 24, 10);
        return tv;
    }

    private void toggleMode() {
        isControlsMode = !isControlsMode;
        touchOverlay.setHudVisible(isControlsMode);
        if (isControlsMode) {
            modeToggleBtn.setText(" 2 ");
            modeToggleBtn.setTextColor(Color.WHITE);
            modeToggleBtn.setBackgroundColor(Color.argb(225, 200, 45, 45));
            editBtn.setVisibility(View.VISIBLE);
            watermarkText.setVisibility(View.GONE);
        } else {
            modeToggleBtn.setText(" 1 ");
            modeToggleBtn.setTextColor(Color.BLACK);
            modeToggleBtn.setBackgroundColor(Color.argb(225, 255, 215, 80));
            isEditMode = false;
            touchOverlay.setEditMode(false);
            editBtn.setText("EDIT");
            editBtn.setVisibility(View.GONE);
            watermarkText.setVisibility(View.VISIBLE);
        }
    }

    private void toggleKeyboard() {
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm == null) return;
        isKeyboardOpen = !isKeyboardOpen;
        if (isKeyboardOpen) {
            hiddenKeyTarget.requestFocus();
            imm.showSoftInput(hiddenKeyTarget, InputMethodManager.SHOW_FORCED);
            keyBtn.setBackgroundColor(Color.argb(230, 0, 180, 215));
            keyBtn.setTextColor(Color.BLACK);
        } else {
            imm.hideSoftInputFromWindow(hiddenKeyTarget.getWindowToken(), 0);
            keyBtn.setBackgroundColor(Color.argb(180, 15, 35, 45));
            keyBtn.setTextColor(Color.CYAN);
            hideSystemUI();
        }
    }

    private void sendText(CharSequence text) {
        if (text == null) return;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            int k = 0;
            if (c >= 'a' && c <= 'z') k = KeyEvent.KEYCODE_A + (c - 'a');
            else if (c >= 'A' && c <= 'Z') { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_SHIFT_LEFT); k = KeyEvent.KEYCODE_A + (c - 'A'); }
            else if (c >= '0' && c <= '9') k = KeyEvent.KEYCODE_0 + (c - '0');
            else if (c == ' ') k = KeyEvent.KEYCODE_SPACE;
            else if (c == '\n') k = KeyEvent.KEYCODE_ENTER;
            if (k != 0) { SDLActivity.onNativeKeyDown(k); SDLActivity.onNativeKeyUp(k); }
            if (c >= 'A' && c <= 'Z') SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_SHIFT_LEFT);
        }
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) { super.onWindowFocusChanged(hasFocus); if (hasFocus) hideSystemUI(); }
    private void hideSystemUI() {
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_FULLSCREEN);
    }
    @Override protected String getMainSharedObject() { return "libopennox.so"; }
    @Override protected String__ARR__ getLibraries() { return new String__ARR__{"SDL2", "openal", "opennox"}; }
    @Override protected String__ARR__ getArguments() { return new String__ARR__{"-data=" + gameDataPath, "-config=" + gameDataPath + "/opennox.yml", "-fullscreen"}; }
}
EOF

cat << 'EOF' > app/src/main/java/com/opennox/android/TouchOverlayView.java
package com.opennox.android;

import android.content.*;
import android.graphics.*;
import android.view.*;
import org.libsdl.app.SDLActivity;
import java.lang.reflect.Field;
import java.util.*;

public class TouchOverlayView extends View {
    private static class Btn {
        String id, lbl;
        float cx, cy, r;
        int col, key, mb;
        boolean lmb, cls, prs = false;
        Btn(String i, String l, float x, float y, float r, int c, int k, int m, boolean lm, boolean cl) {
            id = i; lbl = l; cx = x; cy = y; this.r = r; col = c; key = k; mb = m; lmb = lm; cls = cl;
        }
        boolean hit(float x, float y) { return (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r * 1.25f; }
    }

    private final List<Btn> btns = new ArrayList<>();
    private final Map<Integer, Btn> ptrs = new HashMap<>();
    private final SharedPreferences prefs;
    private boolean hudVis = false, edit = false, stkAct = false, scrHold = false;
    private Btn drag = null, setBtn = null, clsBtn = null;
    private int setIdx = 1, clsIdx = 0, stkId = -1, scrId = -1;
    private float sbX, sbY, sbR, skX, skY, cX, cY;
    private float stkNx = 0f, stkNy = 0f, stkPwr = 0f;
    private boolean uH, dH, lH, rH;
    private final Paint cp = new Paint(1), sp = new Paint(1), tp = new Paint(1);
    private View cachedSurface = null;

    private final Runnable runLoop = new Runnable() {
        @Override
        public void run() {
            if (hudVis && !edit) {
                if (stkAct && stkPwr > 0.10f) {
                    float ad = getHeight() * (0.20f + 0.25f * stkPwr);
                    cX = getWidth() * 0.5f + stkNx * ad;
                    cY = getHeight() * 0.48f + stkNy * ad;
                    sendSdlMouse(3, MotionEvent.ACTION_MOVE, cX, cY);
                } else if (scrHold) {
                    sendSdlMouse(3, MotionEvent.ACTION_MOVE, cX, cY);
                }
                if (stkAct || scrHold) {
                    postDelayed(this, 25);
                }
            }
        }
    };

    public TouchOverlayView(Context c) {
        super(c);
        prefs = c.getSharedPreferences("nox_hud_v19", 0);
        sp.setStyle(Paint.Style.STROKE);
        sp.setStrokeWidth(3.5f);
        tp.setColor(Color.WHITE);
        tp.setTextAlign(Paint.Align.CENTER);
        tp.setFakeBoldText(true);
    }

    private View getSdlSurface() {
        if (cachedSurface != null) return cachedSurface;
        try {
            Field f = SDLActivity.class.getDeclaredField("mSurface");
            f.setAccessible(true);
            cachedSurface = (View) f.get(null);
        } catch (Exception e) {}
        return cachedSurface;
    }

    private void sendSdlMouse(int btn, int act, float viewX, float viewY) {
        float vw = Math.max(1f, getWidth()), vh = Math.max(1f, getHeight());
        float sx = viewX, sy = viewY;
        View surf = getSdlSurface();
        if (surf != null && surf.getWidth() > 0 && surf.getHeight() > 0) {
            sx = viewX * ((float) surf.getWidth() / vw);
            sy = viewY * ((float) surf.getHeight() / vh);
        }
        SDLActivity.onNativeMouse(btn, act, sx, sy, false);
        float nx = Math.max(0f, Math.min(1f, viewX / vw));
        float ny = Math.max(0f, Math.min(1f, viewY / vh));
        if (btn == 1 || btn == 0) {
            SDLActivity.onNativeTouch(0, 0, act, nx, ny, 1.0f);
        }
    }

    public void setHudVisible(boolean v) {
        hudVis = v;
        if (!v) {
            removeCallbacks(runLoop);
            stkAct = false; stkId = -1; scrHold = false; scrId = -1; stkPwr = 0f;
            relKeys();
            sendSdlMouse(3, MotionEvent.ACTION_UP, cX, cY);
        }
        invalidate();
    }

    public void setEditMode(boolean e) {
        edit = e; drag = null;
        if (!e) {
            SharedPreferences.Editor ed = prefs.edit();
            for (Btn b : btns) { ed.putFloat("x_" + b.id, b.cx); ed.putFloat("y_" + b.id, b.cy); }
            ed.apply();
        }
        invalidate();
    }

    private void relKeys() {
        if (uH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_W); uH = false; }
        if (dH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_S); dH = false; }
        if (lH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_A); lH = false; }
        if (rH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_D); rH = false; }
    }

    private int cCol() {
        return clsIdx == 0 ? Color.argb(185, 210, 40, 40) : (clsIdx == 1 ? Color.argb(185, 35, 175, 65) : Color.argb(185, 40, 105, 225));
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        cX = w * 0.5f; cY = h * 0.5f;
        sbR = u * 0.165f; sbX = sbR + u * 0.07f; sbY = h - sbR - u * 0.12f; skX = sbX; skY = sbY;

        float uR = u * 0.055f, uY = u * 0.15f, sx = uR + u * 0.03f, step = uR * 2.25f;
        btns.add(new Btn("swap", "SWAP", sx, uY, uR, Color.argb(175, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        btns.add(new Btn("map", "MAP", sx + step, uY, uR, Color.argb(175, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));
        btns.add(new Btn("book", "BOOK", sx + step * 2f, uY, uR, cCol(), KeyEvent.KEYCODE_B, 0, false, true));
        clsBtn = new Btn("cls", "WAR", sx + step * 3f, uY, uR, cCol(), 0, 0, false, true);
        btns.add(clsBtn);

        float tY = uR + u * 0.04f;
        btns.add(new Btn("inv", "INV", w - uR * 3.6f - u * 0.18f, tY, uR, Color.argb(175, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false));
        btns.add(new Btn("set", "SET", w - uR - u * 0.18f, tY, uR, Color.argb(175, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false));

        float aR = u * 0.145f, aX = w - aR - u * 0.15f, aY = h - aR - u * 0.06f;
        btns.add(new Btn("atk", "ATK", aX, aY, aR, cCol(), 0, 1, false, true));

        float sR = u * 0.088f;
        btns.add(new Btn("jmp", "JUMP", aX - aR - sR - u * 0.03f, aY + (aR - sR) * 0.35f, sR, cCol(), KeyEvent.KEYCODE_SPACE, 0, true, true));
        btns.add(new Btn("mov", "MOVE", aX, aY - aR - sR - u * 0.03f, sR, cCol(), 0, 3, false, true));

        float spR = u * 0.056f, rR = aR + sR * 2.05f + spR * 1.15f;        if (d > 4f) {
            stkNx = dx / d; stkNy = dy / d;
            float ad = getHeight() * (0.20f + 0.25f * stkPwr);
            cX = getWidth() * 0.5f + stkNx * ad;
            cY = getHeight() * 0.48f + stkNy * ad;
            if (isDown) {
                sendSdlMouse(0, MotionEvent.ACTION_MOVE, cX, cY);
                sendSdlMouse(3, MotionEvent.ACTION_DOWN, cX, cY);
            } else {
                sendSdlMouse(3, MotionEvent.ACTION_MOVE, cX, cY);
            }
            boolean wu = stkNy < -0.35f, wd = stkNy > 0.35f, wl = stkNx < -0.35f, wr = stkNx > 0.35f;
            if (wu != uH) { if (wu) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_W); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_W); } uH = wu; }
            if (wd != dH) { if (wd) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_S); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_S); } dH = wd; }
            if (wl != lH) { if (wl) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_A); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_A); } lH = wl; }
            if (wr != rH) { if (wr) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_D); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_D); } rH = wr; }
        } else if (isDown) {
            sendSdlMouse(3, MotionEvent.ACTION_DOWN, cX, cY);
        }
    }
}
EOF

cat << 'EOF' > app/src/main/java/com/opennox/android/TouchOverlayView.java
package com.opennox.android;

import android.content.*;
import android.graphics.*;
import android.view.*;
import org.libsdl.app.SDLActivity;
import java.util.*;

public class TouchOverlayView extends View {
    private static class Btn {
        String id, lbl;
        float cx, cy, r;
        int col, key, mb;
        boolean lmb, cls, prs = false;
        Btn(String i, String l, float x, float y, float r, int c, int k, int m, boolean lm, boolean cl) {
            id = i; lbl = l; cx = x; cy = y; this.r = r; col = c; key = k; mb = m; lmb = lm; cls = cl;
        }
        boolean hit(float x, float y) { return (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r * 1.25f; }
    }

    private final List<Btn> btns = new ArrayList<>();
    private final Map<Integer, Btn> ptrs = new HashMap<>();
    private final SharedPreferences prefs;
    private boolean hudVis = false, edit = false, stkAct = false, scrHold = false;
    private Btn drag = null, setBtn = null, clsBtn = null;
    private int setIdx = 1, clsIdx = 0, stkId = -1, scrId = -1;
    private float sbX, sbY, sbR, skX, skY, cX, cY;
    private float stkNx = 0f, stkNy = 0f, stkPwr = 0f;
    private boolean uH, dH, lH, rH;
    private final Paint cp = new Paint(1), sp = new Paint(1), tp = new Paint(1);

    private final Runnable runLoop = new Runnable() {
        @Override
        public void run() {
            if (hudVis && !edit) {
                if (stkAct && stkPwr > 0.10f) {
                    SDLActivity.onNativeMouse(3, MotionEvent.ACTION_MOVE, stkNx * 16f * stkPwr, stkNy * 16f * stkPwr, true);
                } else if (scrHold) {
                    SDLActivity.onNativeMouse(3, MotionEvent.ACTION_MOVE, 0f, 0f, true);
                }
                if (stkAct || scrHold) {
                    postDelayed(this, 25);
                }
            }
        }
    };

    public TouchOverlayView(Context c) {
        super(c);
        prefs = c.getSharedPreferences("nox_hud_v20", 0);
        sp.setStyle(Paint.Style.STROKE);
        sp.setStrokeWidth(3.5f);
        tp.setColor(Color.WHITE);
        tp.setTextAlign(Paint.Align.CENTER);
        tp.setFakeBoldText(true);
    }

    public void setHudVisible(boolean v) {
        hudVis = v;
        if (!v) {
            removeCallbacks(runLoop);
            stkAct = false; stkId = -1; scrHold = false; scrId = -1; stkPwr = 0f;
            relKeys();
            SDLActivity.onNativeMouse(3, MotionEvent.ACTION_UP, 0f, 0f, true);
        }
        invalidate();
    }

    public void setEditMode(boolean e) {
        edit = e; drag = null;
        if (!e) {
            SharedPreferences.Editor ed = prefs.edit();
            for (Btn b : btns) { ed.putFloat("x_" + b.id, b.cx); ed.putFloat("y_" + b.id, b.cy); }
            ed.apply();
        }
        invalidate();
    }

    private void relKeys() {
        if (uH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_W); uH = false; }
        if (dH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_S); dH = false; }
        if (lH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_A); lH = false; }
        if (rH) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_D); rH = false; }
    }

    private int cCol() {
        return clsIdx == 0 ? Color.argb(185, 210, 40, 40) : (clsIdx == 1 ? Color.argb(185, 35, 175, 65) : Color.argb(185, 40, 105, 225));
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        cX = w * 0.5f; cY = h * 0.5f;
        sbR = u * 0.165f; sbX = sbR + u * 0.07f; sbY = h - sbR - u * 0.12f; skX = sbX; skY = sbY;

        float uR = u * 0.055f, uY = u * 0.15f, sx = uR + u * 0.03f, step = uR * 2.25f;
        btns.add(new Btn("swap", "SWAP", sx, uY, uR, Color.argb(175, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        btns.add(new Btn("map", "MAP", sx + step, uY, uR, Color.argb(175, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));
        btns.add(new Btn("book", "BOOK", sx + step * 2f, uY, uR, cCol(), KeyEvent.KEYCODE_B, 0, false, true));
        clsBtn = new Btn("cls", "WAR", sx + step * 3f, uY, uR, cCol(), 0, 0, false, true);
        btns.add(clsBtn);

        float tY = uR + u * 0.04f;
        btns.add(new Btn("inv", "INV", w - uR * 3.6f - u * 0.18f, tY, uR, Color.argb(175, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false));
        btns.add(new Btn("set", "SET", w - uR - u * 0.18f, tY, uR, Color.argb(175, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false));

        float aR = u * 0.145f, aX = w - aR - u * 0.15f, aY = h - aR - u * 0.06f;
        btns.add(new Btn("atk", "ATK", aX, aY, aR, cCol(), 0, 1, false, true));

        float sR = u * 0.088f;
        btns.add(new Btn("jmp", "JUMP", aX - aR - sR - u * 0.03f, aY + (aR - sR) * 0.35f, sR, cCol(), KeyEvent.KEYCODE_SPACE, 0, true, true));
        btns.add(new Btn("mov", "MOVE", aX, aY - aR - sR - u * 0.03f, sR, cCol(), 0, 3, false, true));

        float spR = u * 0.056f, rR = aR + sR * 2.05f + spR * 1.15f;
        int__ARR__ ks = new int__ARR__{KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        float s5X = aX, s5Y = aY - rR;
        for (int i = 0; i < 5; i++) {
            double a = Math.toRadians(180 - i * 22.5);
            float bx = aX + (float) (Math.cos(a) * rR);
            float by = aY - (float) (Math.sin(a) * rR);
            btns.add(new Btn("s" + i, String.valueOf(i + 1), bx, by, spR, cCol(), ks__IDX__, 0, false, true));
            if (i == 4) { s5X = bx; s5Y = by; }
        }
        setBtn = new Btn("ss", "SET: I", s5X, s5Y - spR * 2.25f, spR, cCol(), 0, 0, false, true);
        btns.add(setBtn);

        float pX = w - spR - u * 0.035f, hY = h * 0.27f;
        btns.add(new Btn("hp", "HP", pX, hY, spR, Color.argb(185, 200, 45, 45), KeyEvent.KEYCODE_H, 0, false, false));
        btns.add(new Btn("mp", "MP", pX, hY + spR * 2.35f, spR, Color.argb(185, 45, 95, 210), KeyEvent.KEYCODE_Q, 0, false, false));
        btns.add(new Btn("an", "ANTI", pX, hY + spR * 4.7f, spR, Color.argb(185, 45, 165, 75), KeyEvent.KEYCODE_C, 0, false, false));

        for (Btn b : btns) { b.cx = prefs.getFloat("x_" + b.id, b.cx); b.cy = prefs.getFloat("y_" + b.id, b.cy); }
    }
    @Override
    protected void onDraw(Canvas c) {
        super.onDraw(c);
        if (!hudVis) return;
        cp.setColor(Color.argb(80, 255, 255, 255)); c.drawCircle(sbX, sbY, sbR, cp);
        sp.setColor(edit ? Color.YELLOW : cCol()); c.drawCircle(sbX, sbY, sbR, sp);
        cp.setColor(cCol()); c.drawCircle(skX, skY, sbR * 0.44f, cp);
        sp.setColor(Color.WHITE); c.drawCircle(skX, skY, sbR * 0.44f, sp);
        for (Btn b : btns) {
            cp.setColor(b.prs ? Color.argb(235, 255, 215, 0) : b.col);
            sp.setColor(edit ? Color.YELLOW : Color.argb(200, 255, 255, 255));
            c.drawCircle(b.cx, b.cy, b.r, cp);
            c.drawCircle(b.cx, b.cy, b.r, sp);
            tp.setTextSize(b.lbl.length() > 5 ? b.r * 0.30f : b.r * 0.40f);
            c.drawText(b.lbl, b.cx, b.cy + tp.getTextSize() * 0.35f, tp);
        }
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int a = e.getActionMasked(), ix = e.getActionIndex(), id = e.getPointerId(ix);
        float x = e.getX(ix), y = e.getY(ix);

        if (!hudVis) {
            float nx = Math.max(0f, Math.min(1f, x / Math.max(1f, getWidth())));
            float ny = Math.max(0f, Math.min(1f, y / Math.max(1f, getHeight())));
            SDLActivity.onNativeTouch(1, id, a, nx, ny, 1.0f);
            return true;
        }

        if (edit) {
            if (a == MotionEvent.ACTION_DOWN) { for (Btn b : btns) if (b.hit(x, y)) drag = b; return true; }
            if (a == MotionEvent.ACTION_MOVE && drag != null) { drag.cx = x; drag.cy = y; invalidate(); return true; }
            if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) { drag = null; setEditMode(true); return true; }
            return true;
        }

        if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_POINTER_DOWN) {
            for (Btn b : btns) if (b.hit(x, y)) {
                b.prs = true; ptrs.put(id, b);
                if ("ss".equals(b.id)) {
                    setIdx = (setIdx % 3) + 1;
                    b.lbl = setIdx == 1 ? "SET: I" : (setIdx == 2 ? "SET: II" : "SET: III");
                    int fk = setIdx == 1 ? KeyEvent.KEYCODE_F1 : (setIdx == 2 ? KeyEvent.KEYCODE_F2 : KeyEvent.KEYCODE_F3);
                    SDLActivity.onNativeKeyDown(fk); SDLActivity.onNativeKeyUp(fk);
                } else if ("cls".equals(b.id)) {
                    clsIdx = (clsIdx + 1) % 3;
                    b.lbl = clsIdx == 0 ? "WAR" : (clsIdx == 1 ? "CON" : "WIZ");
                    int nc = cCol();
                    for (Btn hb : btns) if (hb.cls) hb.col = nc;
                } else {
                    if (b.key != 0) SDLActivity.onNativeKeyDown(b.key);
                    if (b.mb != 0) SDLActivity.onNativeMouse(b.mb, MotionEvent.ACTION_DOWN, 0f, 0f, true);
                    if (b.lmb) SDLActivity.onNativeMouse(1, MotionEvent.ACTION_DOWN, 0f, 0f, true);
                }
                invalidate();
                return true;
            }
            if (stkId == -1 && x < getWidth() * 0.42f) {
                stkId = id; stkAct = true;
                updateStick(x, y, true);
                removeCallbacks(runLoop);
                postDelayed(runLoop, 25);
                invalidate();
                return true;
            }
            scrId = id; scrHold = true; cX = x; cY = y;
            SDLActivity.onNativeMouse(3, MotionEvent.ACTION_DOWN, 0f, 0f, true);
            removeCallbacks(runLoop);
            postDelayed(runLoop, 25);
            return true;
        }

        if (a == MotionEvent.ACTION_MOVE) {
            for (int i = 0; i < e.getPointerCount(); i++) {
                int pid = e.getPointerId(i);
                float mx = e.getX(i), my = e.getY(i);
                if (pid == stkId) {
                    updateStick(mx, my, false);
                } else if (pid == scrId && scrHold) {
                    SDLActivity.onNativeMouse(3, MotionEvent.ACTION_MOVE, mx - cX, my - cY, true);
                    cX = mx; cY = my;
                }
            }
            invalidate();
            return true;
        }

        if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP || a == MotionEvent.ACTION_CANCEL) {
            Btn r = ptrs.remove(id);
            if (r != null) {
                r.prs = false;
                if (!"ss".equals(r.id) && !"cls".equals(r.id)) {
                    if (r.key != 0) SDLActivity.onNativeKeyUp(r.key);
                    if (r.mb != 0) SDLActivity.onNativeMouse(r.mb, MotionEvent.ACTION_UP, 0f, 0f, true);
                    if (r.lmb) SDLActivity.onNativeMouse(1, MotionEvent.ACTION_UP, 0f, 0f, true);
                }
            }
            if (id == stkId) {
                stkId = -1; stkAct = false; stkPwr = 0f; skX = sbX; skY = sbY;
                removeCallbacks(runLoop);
                relKeys();
                SDLActivity.onNativeMouse(3, MotionEvent.ACTION_UP, 0f, 0f, true);
            }
            if (id == scrId) {
                scrId = -1; scrHold = false;
                removeCallbacks(runLoop);
                SDLActivity.onNativeMouse(3, MotionEvent.ACTION_UP, 0f, 0f, true);
            }
            invalidate();
            return true;
        }
        return true;
    }

    private void updateStick(float mx, float my, boolean isDown) {
        float dx = mx - sbX, dy = my - sbY, d = (float) Math.hypot(dx, dy);
        if (d > sbR && d > 0f) {
            skX = sbX + (dx / d) * sbR;
            skY = sbY + (dy / d) * sbR;
            stkPwr = 1f;
        } else {
            skX = mx; skY = my;
            stkPwr = (sbR > 0f) ? (d / sbR) : 0f;
        }
        if (d > 4f) {
            stkNx = dx / d; stkNy = dy / d;
            if (isDown) SDLActivity.onNativeMouse(3, MotionEvent.ACTION_DOWN, stkNx * 22f, stkNy * 22f, true);
            else SDLActivity.onNativeMouse(3, MotionEvent.ACTION_MOVE, stkNx * 16f * stkPwr, stkNy * 16f * stkPwr, true);

            boolean wu = stkNy < -0.35f, wd = stkNy > 0.35f, wl = stkNx < -0.35f, wr = stkNx > 0.35f;
            if (wu != uH) { if (wu) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_W); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_W); } uH = wu; }
            if (wd != dH) { if (wd) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_S); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_S); } dH = wd; }
            if (wl != lH) { if (wl) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_A); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_A); } lH = wl; }
            if (wr != rH) { if (wr) { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_D); } else { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_D); } rH = wr; }
        } else if (isDown) {
            SDLActivity.onNativeMouse(3, MotionEvent.ACTION_DOWN, 0f, 0f, true);
        }
    }
}
EOF

python3 -c '
lb, rb = chr(91), chr(93)
tag_arr = "_" + "_ARR_" + "_"
tag_idx = "_" + "_IDX_" + "_"
for p in ("app/src/main/java/com/opennox/android/NoxLauncherActivity.java", "app/src/main/java/com/opennox/android/TouchOverlayView.java"):
    s = open(p).read().replace(tag_arr, lb + rb).replace(tag_idx, lb + "i" + rb)
    open(p, "w").write(s)
'
