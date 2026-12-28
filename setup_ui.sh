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
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.RelativeLayout;
import android.widget.TextView;
import org.libsdl.app.SDLActivity;
import java.io.File;
import java.lang.reflect.Field;

public class NoxLauncherActivity extends SDLActivity {
    private TouchOverlayView touchOverlay;
    private TextView watermarkText, modeToggleBtn, editBtn;
    private EditText keyInputBox;
    private boolean isControlsMode = false, isEditMode = false;
    private String gameDataPath;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        File dl = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        File nox = new File(dl, "noxrpg");
        if (!nox.exists()) nox.mkdirs();
        gameDataPath = nox.getAbsolutePath();
        try {
            Os.setenv("NOX_DATA_DIR", gameDataPath, true);
            Os.setenv("SDL_HINT_TOUCH_MOUSE_EVENTS", "0", true);
            Os.setenv("SDL_HINT_MOUSE_TOUCH_EVENTS", "0", true);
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
            keyInputBox = new EditText(this) {
                @Override
                public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
                    super.onCreateInputConnection(outAttrs);
                    outAttrs.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS;
                    outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_ACTION_DONE;
                    return new BaseInputConnection(this, false) {
                        @Override public boolean commitText(CharSequence text, int pos) {
                            sendTextToGame(text);
                            return true;
                        }
                        @Override public boolean deleteSurroundingText(int before, int after) {
                            int count = Math.max(1, before);
                            for (int i = 0; i < count; i++) dispatchSdlKey(KeyEvent.KEYCODE_DEL);
                            return true;
                        }
                        @Override public boolean sendKeyEvent(KeyEvent event) {
                            if (event.getAction() == KeyEvent.ACTION_DOWN) {
                                dispatchSdlKey(event.getKeyCode());
                                if (event.getKeyCode() == KeyEvent.KEYCODE_ENTER) closeNameKeyboard();
                            }
                            return true;
                        }
                    };
                }
            };
            keyInputBox.setText("                    ");
            keyInputBox.setSelection(10);
            keyInputBox.setBackgroundColor(Color.TRANSPARENT);
            keyInputBox.setTextColor(Color.TRANSPARENT);
            keyInputBox.setCursorVisible(false);
            root.addView(keyInputBox, new RelativeLayout.LayoutParams(2, 2));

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

            LinearLayout.LayoutParams lpBtn = new LinearLayout.LayoutParams(-2, -2);
            lpBtn.leftMargin = 10;
            bar.addView(modeToggleBtn);
            bar.addView(editBtn, lpBtn);
            root.addView(bar, bp);

            modeToggleBtn.setOnClickListener(v -> toggleMode());
            editBtn.setOnClickListener(v -> {
                isEditMode = !isEditMode;
                touchOverlay.setEditMode(isEditMode);
                editBtn.setText(isEditMode ? "SAVE" : "EDIT");
            });
        }
    }

    public void openNameKeyboard() {
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm == null) return;
        keyInputBox.setText("                    ");
        keyInputBox.setSelection(10);
        keyInputBox.requestFocus();
        imm.showSoftInput(keyInputBox, InputMethodManager.SHOW_FORCED);
    }

    public void closeNameKeyboard() {
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null) imm.hideSoftInputFromWindow(keyInputBox.getWindowToken(), 0);
        hideSystemUI();
    }

    public static void dispatchSdlKey(int keyCode) {
        SDLActivity.onNativeKeyDown(keyCode);
        SDLActivity.onNativeKeyUp(keyCode);
        try {
            Field f = SDLActivity.class.getDeclaredField("mSurface");
            f.setAccessible(true);
            View surf = (View) f.get(null);
            if (surf != null) {
                surf.dispatchKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, keyCode));
                surf.dispatchKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, keyCode));
            }
        } catch (Exception e) {}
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

    private void sendTextToGame(CharSequence text) {
        if (text == null) return;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            int k = 0;
            if (c >= 'a' && c <= 'z') k = KeyEvent.KEYCODE_A + (c - 'a');
            else if (c >= 'A' && c <= 'Z') { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_SHIFT_LEFT); k = KeyEvent.KEYCODE_A + (c - 'A'); }
            else if (c >= '0' && c <= '9') k = KeyEvent.KEYCODE_0 + (c - '0');
            else if (c == ' ') k = KeyEvent.KEYCODE_SPACE;
            else if (c == '\n') { k = KeyEvent.KEYCODE_ENTER; closeNameKeyboard(); }
            else if (c == '_') { SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_SHIFT_LEFT); k = KeyEvent.KEYCODE_MINUS; }
            else if (c == '-') k = KeyEvent.KEYCODE_MINUS;
            if (k != 0) dispatchSdlKey(k);
            if ((c >= 'A' && c <= 'Z') || c == '_') SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_SHIFT_LEFT);
        }
    }

    @Override public boolean dispatchKeyEvent(KeyEvent event) {
        if (event.getKeyCode() == KeyEvent.KEYCODE_DEL) {
            if (event.getAction() == KeyEvent.ACTION_DOWN) dispatchSdlKey(KeyEvent.KEYCODE_DEL);
            return true;
        }
        return super.dispatchKeyEvent(event);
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
    private final NoxLauncherActivity host;
    private boolean hudVis = false, edit = false, stkAct = false;
    private Btn drag = null, setBtn = null, clsBtn = null;
    private int setIdx = 1, clsIdx = 0, stkId = -1;
    private float sbX, sbY, sbR, skX, skY, curX, curY;
    private float stkNx = 0f, stkNy = 0f, stkPwr = 0f;
    private boolean uH, dH, lH, rH;
    private final Paint cp = new Paint(1), sp = new Paint(1), tp = new Paint(1);
    private View cachedSurface = null;

    private final Runnable runLoop = new Runnable() {
        @Override
        public void run() {
            if (hudVis && !edit && stkAct && stkPwr > 0.10f) {
                float tx = getWidth() * 0.50f + stkNx * getHeight() * 0.30f * stkPwr;
                float ty = getHeight() * 0.48f + stkNy * getHeight() * 0.32f * stkPwr;
                sendAbsMouse(3, MotionEvent.ACTION_MOVE, tx, ty);
                postDelayed(this, 25);
            }
        }
    };

    public TouchOverlayView(NoxLauncherActivity c) {
        super(c);
        this.host = c;
        prefs = c.getSharedPreferences("nox_hud_v24", 0);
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

    private void sendAbsMouse(int btn, int act, float viewX, float viewY) {
        curX = viewX; curY = viewY;
        float vw = Math.max(1f, getWidth()), vh = Math.max(1f, getHeight());
        float sx = viewX, sy = viewY;
        View surf = getSdlSurface();
        if (surf != null && surf.getWidth() > 0 && surf.getHeight() > 0) {
            sx = viewX * ((float) surf.getWidth() / vw);
            sy = viewY * ((float) surf.getHeight() / vh);
        }
        SDLActivity.onNativeMouse(btn, act, sx, sy, false);
    }

    private void sendKey(int keyCode, boolean down) {
        if (down) SDLActivity.onNativeKeyDown(keyCode);
        else SDLActivity.onNativeKeyUp(keyCode);
        View surf = getSdlSurface();
        if (surf != null) {
            surf.dispatchKeyEvent(new KeyEvent(down ? KeyEvent.ACTION_DOWN : KeyEvent.ACTION_UP, keyCode));
        }
    }

    public void setHudVisible(boolean v) {
        hudVis = v;
        if (!v) {
            removeCallbacks(runLoop);
            stkAct = false; stkId = -1; stkPwr = 0f;
            relKeys();
            sendAbsMouse(3, MotionEvent.ACTION_UP, getWidth() * 0.50f, getHeight() * 0.48f);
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
        if (uH) { sendKey(KeyEvent.KEYCODE_DPAD_UP, false); uH = false; }
        if (dH) { sendKey(KeyEvent.KEYCODE_DPAD_DOWN, false); dH = false; }
        if (lH) { sendKey(KeyEvent.KEYCODE_DPAD_LEFT, false); lH = false; }
        if (rH) { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT, false); rH = false; }
    }

    private int cCol() {
        return clsIdx == 0 ? Color.argb(185, 210, 40, 40) : (clsIdx == 1 ? Color.argb(185, 35, 175, 65) : Color.argb(185, 40, 105, 225));
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        curX = w * 0.5f; curY = h * 0.5f;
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
        int__ARR__ ks = new int__ARR__{KeyEvent.KEYCODE_1, KeyEvent.KEYCODE_2, KeyEvent.KEYCODE_3, KeyEvent.KEYCODE_4, KeyEvent.KEYCODE_5};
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

        // MODE 1: Direct 1:1 Absolute Mouse Pointer + Tap-Name-to-Open-Keyboard!
        if (!hudVis) {
            if (a == MotionEvent.ACTION_DOWN) {
                sendAbsMouse(0, MotionEvent.ACTION_MOVE, x, y);
                sendAbsMouse(1, MotionEvent.ACTION_DOWN, x, y);
                // If user taps the "Jack" name field area (top-center box in Character Creation), auto-open keyboard!
                float rx = x / Math.max(1f, getWidth());
                float ry = y / Math.max(1f, getHeight());
                if (rx > 0.33f && rx < 0.67f && ry > 0.14f && ry < 0.27f) {
                    host.openNameKeyboard();
                }
            } else if (a == MotionEvent.ACTION_MOVE) {
                sendAbsMouse(1, MotionEvent.ACTION_MOVE, x, y);
            } else if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) {
                sendAbsMouse(1, MotionEvent.ACTION_UP, x, y);
            }
            return true;
        }

        if (edit) {
            if (a == MotionEvent.ACTION_DOWN) { for (Btn b : btns) if (b.hit(x, y)) drag = b; return true; }
            if (a == MotionEvent.ACTION_MOVE && drag != null) { drag.cx = x; drag.cy = y; invalidate(); return true; }
            if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) { drag = null; setEditMode(true); return true; }
            return true;
        }

        // MODE 2: Pure Buttons & Left Analog Stick ONLY
        if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_POINTER_DOWN) {
            for (Btn b : btns) if (b.hit(x, y)) {
                b.prs = true; ptrs.put(id, b);
                if ("ss".equals(b.id)) {
                    setIdx = (setIdx % 3) + 1;
                    b.lbl = setIdx == 1 ? "SET: I" : (setIdx == 2 ? "SET: II" : "SET: III");
                    int fk = setIdx == 1 ? KeyEvent.KEYCODE_F1 : (setIdx == 2 ? KeyEvent.KEYCODE_F2 : KeyEvent.KEYCODE_F3);
                    sendKey(fk, true); sendKey(fk, false);
                } else if ("cls".equals(b.id)) {
                    clsIdx = (clsIdx + 1) % 3;
                    b.lbl = clsIdx == 0 ? "WAR" : (clsIdx == 1 ? "CON" : "WIZ");
                    int nc = cCol();
                    for (Btn hb : btns) if (hb.cls) hb.col = nc;
                } else {
                    float tx = getWidth() * 0.50f + stkNx * getHeight() * 0.28f;
                    float ty = getHeight() * 0.48f + stkNy * getHeight() * 0.30f;
                    if (b.key != 0) sendKey(b.key, true);
                    if (b.mb != 0) {
                        sendAbsMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                        sendAbsMouse(b.mb, MotionEvent.ACTION_DOWN, tx, ty);
                    }
                    if (b.lmb) {
                        sendAbsMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                        sendAbsMouse(1, MotionEvent.ACTION_DOWN, tx, ty);
                    }
                }
                invalidate();
                return true;
            }
            float sdx = x - sbX, sdy = y - sbY;
            if (stkId == -1 && (sdx * sdx + sdy * sdy <= sbR * sbR * 2.2f)) {
                stkId = id; stkAct = true;
                updateStick(x, y, true);
                removeCallbacks(runLoop);
                postDelayed(runLoop, 25);
                invalidate();
                return true;
            }
            return true;
        }

        if (a == MotionEvent.ACTION_MOVE) {
            for (int i = 0; i < e.getPointerCount(); i++) {
                if (e.getPointerId(i) == stkId) {
                    updateStick(e.getX(i), e.getY(i), false);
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
                    if (r.key != 0) sendKey(r.key, false);
                    if (r.mb != 0) sendAbsMouse(r.mb, MotionEvent.ACTION_UP, curX, curY);
                    if (r.lmb) sendAbsMouse(1, MotionEvent.ACTION_UP, curX, curY);
                }
            }
            if (id == stkId) {
                stkId = -1; stkAct = false; stkPwr = 0f; skX = sbX; skY = sbY;
                removeCallbacks(runLoop);
                relKeys();
                sendAbsMouse(3, MotionEvent.ACTION_UP, getWidth() * 0.50f, getHeight() * 0.48f);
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
            float tx = getWidth() * 0.50f + stkNx * getHeight() * 0.30f * stkPwr;
            float ty = getHeight() * 0.48f + stkNy * getHeight() * 0.32f * stkPwr;
            if (isDown) {
                sendAbsMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                sendAbsMouse(3, MotionEvent.ACTION_DOWN, tx, ty);
            } else {
                sendAbsMouse(3, MotionEvent.ACTION_MOVE, tx, ty);
            }

            boolean wu = stkNy < -0.35f, wd = stkNy > 0.35f, wl = stkNx < -0.35f, wr = stkNx > 0.35f;
            if (wu != uH) { sendKey(KeyEvent.KEYCODE_DPAD_UP, wu); uH = wu; }
            if (wd != dH) { sendKey(KeyEvent.KEYCODE_DPAD_DOWN, wd); dH = wd; }
            if (wl != lH) { sendKey(KeyEvent.KEYCODE_DPAD_LEFT, wl); lH = wl; }
            if (wr != rH) { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT, wr); rH = wr; }
        } else if (isDown) {
            sendAbsMouse(3, MotionEvent.ACTION_DOWN, getWidth() * 0.50f, getHeight() * 0.48f);
        }
    }
}
EOF

python3 -c '
t = "app/src/main/java/com/opennox/android/TouchOverlayView.java"
ts = open(t).read()

# Replace TouchOverlayView with direct SDL surface coordinate mouse + HUD click fallback so movement & buttons work 100%!
new_touch = """package com.opennox.android;

import android.content.*;
import android.graphics.*;
import android.view.*;
import org.libsdl.app.SDLActivity;
import java.lang.reflect.Field;
import java.util.*;

public class TouchOverlayView extends View {
    private static class Btn {
        String id, lbl;
        float cx, cy, r, hudX, hudY;
        int col, key, mb;
        boolean lmb, cls, prs = false;
        Btn(String i, String l, float x, float y, float r, int c, int k, int m, boolean lm, boolean cl, float hx, float hy) {
            id = i; lbl = l; cx = x; cy = y; this.r = r; col = c; key = k; mb = m; lmb = lm; cls = cl; hudX = hx; hudY = hy;
        }
        boolean hit(float x, float y) { return (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r * 1.25f; }
    }

    private final List<Btn> btns = new ArrayList<>();
    private final Map<Integer, Btn> ptrs = new HashMap<>();
    private final SharedPreferences prefs;
    private boolean hudVis = false, edit = false, stkAct = false;
    private Btn drag = null, setBtn = null, clsBtn = null;
    private int setIdx = 1, clsIdx = 0, stkId = -1;
    private float sbX, sbY, sbR, skX, skY;
    private float stkNx = 0f, stkNy = 0f, stkPwr = 0f;
    private final Paint cp = new Paint(1), sp = new Paint(1), tp = new Paint(1);
    private View cachedSurface = null;

    private final Runnable runLoop = new Runnable() {
        @Override
        public void run() {
            if (hudVis && !edit && stkAct && stkPwr > 0.08f) {
                float tx = getWidth() * (0.50f + stkNx * 0.28f * stkPwr);
                float ty = getHeight() * (0.48f + stkNy * 0.32f * stkPwr);
                sendSurfaceMouse(3, MotionEvent.ACTION_MOVE, tx, ty);
                postDelayed(this, 20);
            }
        }
    };

    public TouchOverlayView(Context c) {
        super(c);
        prefs = c.getSharedPreferences("nox_hud_v25", 0);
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

    private void sendSurfaceMouse(int btn, int act, float viewX, float viewY) {
        float vw = Math.max(1f, getWidth()), vh = Math.max(1f, getHeight());
        float sx = viewX, sy = viewY;
        View surf = getSdlSurface();
        if (surf != null && surf.getWidth() > 0 && surf.getHeight() > 0) {
            sx = viewX * ((float) surf.getWidth() / vw);
            sy = viewY * ((float) surf.getHeight() / vh);
        }
        SDLActivity.onNativeMouse(btn, act, sx, sy, false);
        float nx = Math.max(0.01f, Math.min(0.99f, viewX / vw));
        float ny = Math.max(0.01f, Math.min(0.99f, viewY / vh));
        SDLActivity.onNativeTouch(0, 1, act, nx, ny, 1.0f);
    }

    private void sendKey(int keyCode, boolean down) {
        if (down) SDLActivity.onNativeKeyDown(keyCode);
        else SDLActivity.onNativeKeyUp(keyCode);
        View surf = getSdlSurface();
        if (surf != null) {
            surf.dispatchKeyEvent(new KeyEvent(down ? KeyEvent.ACTION_DOWN : KeyEvent.ACTION_UP, keyCode));
        }
    }

    public void setHudVisible(boolean v) {
        hudVis = v;
        if (!v) {
            removeCallbacks(runLoop);
            stkAct = false; stkId = -1; stkPwr = 0f;
            sendSurfaceMouse(3, MotionEvent.ACTION_UP, getWidth() * 0.50f, getHeight() * 0.48f);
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

    private int cCol() {
        return clsIdx == 0 ? Color.argb(185, 210, 40, 40) : (clsIdx == 1 ? Color.argb(185, 35, 175, 65) : Color.argb(185, 40, 105, 225));
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        sbR = u * 0.165f; sbX = sbR + u * 0.07f; sbY = h - sbR - u * 0.12f; skX = sbX; skY = sbY;

        float uR = u * 0.055f, uY = u * 0.15f, sx = uR + u * 0.03f, step = uR * 2.25f;
        btns.add(new Btn("swap", "SWAP", sx, uY, uR, Color.argb(175, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false, 0f, 0f));
        btns.add(new Btn("map", "MAP", sx + step, uY, uR, Color.argb(175, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false, 0f, 0f));
        btns.add(new Btn("book", "BOOK", sx + step * 2f, uY, uR, cCol(), KeyEvent.KEYCODE_B, 0, false, true, 0.275f, 0.955f));
        clsBtn = new Btn("cls", "WAR", sx + step * 3f, uY, uR, cCol(), 0, 0, false, true, 0f, 0f);
        btns.add(clsBtn);

        float tY = uR + u * 0.04f;
        btns.add(new Btn("inv", "INV", w - uR * 3.6f - u * 0.18f, tY, uR, Color.argb(175, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false, 0.725f, 0.955f));
        btns.add(new Btn("set", "SET", w - uR - u * 0.18f, tY, uR, Color.argb(175, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false, 0f, 0f));

        float aR = u * 0.145f, aX = w - aR - u * 0.15f, aY = h - aR - u * 0.06f;
        btns.add(new Btn("atk", "ATK", aX, aY, aR, cCol(), 0, 1, false, true, 0f, 0f));

        float sR = u * 0.088f;
        btns.add(new Btn("jmp", "JUMP", aX - aR - sR - u * 0.03f, aY + (aR - sR) * 0.35f, sR, cCol(), KeyEvent.KEYCODE_SPACE, 0, true, true, 0f, 0f));
        btns.add(new Btn("mov", "MOVE", aX, aY - aR - sR - u * 0.03f, sR, cCol(), 0, 3, false, true, 0f, 0f));

        float spR = u * 0.056f, rR = aR + sR * 2.05f + spR * 1.15f;
        int__ARR__ ks = new int__ARR__{KeyEvent.KEYCODE_1, KeyEvent.KEYCODE_2, KeyEvent.KEYCODE_3, KeyEvent.KEYCODE_4, KeyEvent.KEYCODE_5};
        float[] slotX = new float[]{0.34f, 0.40f, 0.46f, 0.52f, 0.58f};
        float s5X = aX, s5Y = aY - rR;
        for (int i = 0; i < 5; i++) {
            double a = Math.toRadians(180 - i * 22.5);
            float bx = aX + (float) (Math.cos(a) * rR);
            float by = aY - (float) (Math.sin(a) * rR);
            btns.add(new Btn("s" + i, String.valueOf(i + 1), bx, by, spR, cCol(), ks__IDX__, 0, false, true, slotX[i], 0.955f));
            if (i == 4) { s5X = bx; s5Y = by; }
        }
        setBtn = new Btn("ss", "SET: I", s5X, s5Y - spR * 2.25f, spR, cCol(), 0, 0, false, true, 0f, 0f);
        btns.add(setBtn);

        float pX = w - spR - u * 0.035f, hY = h * 0.27f;
        btns.add(new Btn("hp", "HP", pX, hY, spR, Color.argb(185, 200, 45, 45), KeyEvent.KEYCODE_H, 0, false, false, 0f, 0f));
        btns.add(new Btn("mp", "MP", pX, hY + spR * 2.35f, spR, Color.argb(185, 45, 95, 210), KeyEvent.KEYCODE_Q, 0, false, false, 0f, 0f));
        btns.add(new Btn("an", "ANTI", pX, hY + spR * 4.7f, spR, Color.argb(185, 45, 165, 75), KeyEvent.KEYCODE_C, 0, false, false, 0f, 0f));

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
        if (!hudVis) return false;

        int a = e.getActionMasked(), ix = e.getActionIndex(), id = e.getPointerId(ix);
        float x = e.getX(ix), y = e.getY(ix);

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
                    sendKey(fk, true); sendKey(fk, false);
                } else if ("cls".equals(b.id)) {
                    clsIdx = (clsIdx + 1) % 3;
                    b.lbl = clsIdx == 0 ? "WAR" : (clsIdx == 1 ? "CON" : "WIZ");
                    int nc = cCol();
                     for (Btn hb : btns) if (hb.cls) hb.col = nc;
                } else if (b.hudX > 0f && b.hudY > 0f) {
                    float hx = getWidth() * b.hudX, hy = getHeight() * b.hudY;
                    sendSurfaceMouse(0, MotionEvent.ACTION_MOVE, hx, hy);
                    sendSurfaceMouse(1, MotionEvent.ACTION_DOWN, hx, hy);
                    sendSurfaceMouse(1, MotionEvent.ACTION_UP, hx, hy);
                    if (b.key != 0) sendKey(b.key, true);
                } else {
                    float tx = getWidth() * (0.50f + stkNx * 0.25f);
                    float ty = getHeight() * (0.48f + stkNy * 0.28f);
                    if (b.key != 0) sendKey(b.key, true);
                    if (b.mb != 0) {
                        sendSurfaceMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                        sendSurfaceMouse(b.mb, MotionEvent.ACTION_DOWN, tx, ty);
                    }
                    if (b.lmb) {
                        sendSurfaceMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                        sendSurfaceMouse(1, MotionEvent.ACTION_DOWN, tx, ty);
                    }
                }
                invalidate();
                return true;
            }
            float sdx = x - sbX, sdy = y - sbY;
            if (stkId == -1 && (sdx * sdx + sdy * sdy <= sbR * sbR * 2.2f)) {
                stkId = id; stkAct = true;
                updateStick(x, y, true);
                removeCallbacks(runLoop);
                postDelayed(runLoop, 20);
                invalidate();
                return true;
            }
            return true;
        }

        if (a == MotionEvent.ACTION_MOVE) {
            for (int i = 0; i < e.getPointerCount(); i++) {
                if (e.getPointerId(i) == stkId) updateStick(e.getX(i), e.getY(i), false);
            }
            invalidate();
            return true;
        }

        if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP || a == MotionEvent.ACTION_CANCEL) {
            Btn r = ptrs.remove(id);
            if (r != null) {
                r.prs = false;
                if (!"ss".equals(r.id) && !"cls".equals(r.id)) {
                    float tx = getWidth() * (0.50f + stkNx * 0.25f);
                    float ty = getHeight() * (0.48f + stkNy * 0.28f);
                    if (r.key != 0) sendKey(r.key, false);
                    if (r.mb != 0) sendSurfaceMouse(r.mb, MotionEvent.ACTION_UP, tx, ty);
                    if (r.lmb) sendSurfaceMouse(1, MotionEvent.ACTION_UP, tx, ty);
                }
            }
            if (id == stkId) {
                stkId = -1; stkAct = false; stkPwr = 0f; skX = sbX; skY = sbY;
                removeCallbacks(runLoop);
                sendSurfaceMouse(3, MotionEvent.ACTION_UP, getWidth() * 0.50f, getHeight() * 0.48f);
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
            float tx = getWidth() * (0.50f + stkNx * 0.28f * stkPwr);
            float ty = getHeight() * (0.48f + stkNy * 0.32f * stkPwr);
            if (isDown) {
                sendSurfaceMouse(0, MotionEvent.ACTION_MOVE, tx, ty);
                sendSurfaceMouse(3, MotionEvent.ACTION_DOWN, tx, ty);
            } else {
                sendSurfaceMouse(3, MotionEvent.ACTION_MOVE, tx, ty);
            }
        } else if (isDown) {
            sendSurfaceMouse(3, MotionEvent.ACTION_DOWN, getWidth() * 0.50f, getHeight() * 0.48f);
        }
    }
}
"""
lb, rb = chr(91), chr(93)
new_touch = new_touch.replace("_" + "_ARR_" + "_", lb + rb).replace("_" + "_IDX_" + "_", lb + "i" + rb)
open(t, "w").write(new_touch)

j = "app/src/main/java/com/opennox/android/NoxLauncherActivity.java"
js = open(j).read().replace("_" + "_ARR_" + "_", lb + rb).replace("_" + "_IDX_" + "_", lb + "i" + rb)
open(j, "w").write(js)
'

python3 -c '
t = "app/src/main/java/com/opennox/android/TouchOverlayView.java"
ts = open(t).read()

old_fn = """    private void sendSurfaceMouse(int btn, int act, float viewX, float viewY) {
        float vw = Math.max(1f, getWidth()), vh = Math.max(1f, getHeight());
        float sx = viewX, sy = viewY;
        View surf = getSdlSurface();
        if (surf != null && surf.getWidth() > 0 && surf.getHeight() > 0) {
            sx = viewX * ((float) surf.getWidth() / vw);
            sy = viewY * ((float) surf.getHeight() / vh);
        }
        SDLActivity.onNativeMouse(btn, act, sx, sy, false);
        float nx = Math.max(0.01f, Math.min(0.99f, viewX / vw));
        float ny = Math.max(0.01f, Math.min(0.99f, viewY / vh));
        SDLActivity.onNativeTouch(0, 1, act, nx, ny, 1.0f);
    }"""

new_fn = """    private void sendSurfaceMouse(int btn, int act, float viewX, float viewY) {
        View surf = getSdlSurface();
        float vw = Math.max(1f, getWidth()), vh = Math.max(1f, getHeight());
        float sx = (surf != null && surf.getWidth() > 0) ? viewX * ((float) surf.getWidth() / vw) : viewX;
        float sy = (surf != null && surf.getHeight() > 0) ? viewY * ((float) surf.getHeight() / vh) : viewY;
        if (surf != null) {
            long now = android.os.SystemClock.uptimeMillis();
            android.view.MotionEvent me = android.view.MotionEvent.obtain(now, now, act, sx, sy, 0);
            me.setSource(android.view.InputDevice.SOURCE_MOUSE);
            try {
                java.lang.reflect.Method m = android.view.MotionEvent.class.getMethod("setButtonState", int.class);
                m.invoke(me, btn == 3 ? android.view.MotionEvent.BUTTON_SECONDARY : (btn == 1 ? android.view.MotionEvent.BUTTON_PRIMARY : 0));
            } catch (Exception e) {}
            surf.dispatchTouchEvent(me);
            me.recycle();
        }
        SDLActivity.onNativeMouse(btn, act, sx, sy, false);
    }"""

assert old_fn in ts, "old_fn not found"
open(t, "w").write(ts.replace(old_fn, new_fn, 1))
'

python3 -c '
t = "app/src/main/java/com/opennox/android/TouchOverlayView.java"
ts = open(t).read()
ts = ts.replace("sendSurfaceMouse(3,", "sendSurfaceMouse(2,")
ts = ts.replace("btn == 3", "btn == 2")
ts = ts.replace(", 3, false, true", ", 2, false, true")
open(t, "w").write(ts)
'
python3 - << 'EOF'
t = "app/src/main/java/com/opennox/android/TouchOverlayView.java"
new_touch = """package com.opennox.android;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.libsdl.app.SDLActivity;

public class TouchOverlayView extends View {
    public static native void nativeAnalog(float nx, float ny, int moveHold);
    public static native void nativeMouseBtn(int btn, int down, float nx, float ny);
    public static native void nativeKey(int scancode, int keycode, int down);

    private static class Btn {
        String id, lbl;
        float cx, cy, r;
        int col, scan, sym, androidKey, mb;
        boolean cls, prs = false;
        Btn(String i, String l, float x, float y, float r, int c, int sc, int sy, int ak, int m, boolean cl) {
            id = i; lbl = l; cx = x; cy = y; this.r = r; col = c; scan = sc; sym = sy; androidKey = ak; mb = m; cls = cl;
        }
        boolean hit(float x, float y) { return (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r * 1.25f; }
    }

    private final List<Btn> btns = new ArrayList<>();
    private final Map<Integer, Btn> ptrs = new HashMap<>();
    private final SharedPreferences prefs;
    private boolean hudVis = false, edit = false, stkAct = false, rmbDown = false;
    private Btn drag = null, setBtn = null, clsBtn = null;
    private int setIdx = 1, clsIdx = 0, stkId = -1;
    private float sbX, sbY, sbR, skX, skY;
    private float stkNx = 0f, stkNy = 0f, stkPwr = 0f;
    private final Paint cp = new Paint(1), sp = new Paint(1), tp = new Paint(1);
    private View cachedSurface = null;
    private Method mOnNativeMouse5 = null;
    private Method mOnNativeMouse4 = null;

    private int cCol() {
        if (clsIdx == 1) return Color.argb(185, 45, 165, 75);
        if (clsIdx == 2) return Color.argb(185, 55, 115, 220);
        return Color.argb(185, 200, 50, 50);
    }

    private View getSdlSurface() {
        if (cachedSurface != null) return cachedSurface;
        try {
            Field f = SDLActivity.class.getDeclaredField("mSurface");
            f.setAccessible(true);
            cachedSurface = (View) f.get(null);
        } catch (Exception ignored) {}
        return cachedSurface;
    }

    private void sdlMouseJava(int androidBtn, int action, float nx, float ny) {
        try {
            if (mOnNativeMouse5 == null && mOnNativeMouse4 == null) {
                for (Method m : SDLActivity.class.getDeclaredMethods()) {
                    if ("onNativeMouse".equals(m.getName())) {
                        m.setAccessible(true);
                        if (m.getParameterTypes().length == 5) mOnNativeMouse5 = m;
                        else if (m.getParameterTypes().length == 4) mOnNativeMouse4 = m;
                    }
                }
            }
            View surf = getSdlSurface();
            float gw = (surf != null && surf.getWidth() > 0) ? surf.getWidth() : Math.max(1f, getWidth());
            float gh = (surf != null && surf.getHeight() > 0) ? surf.getHeight() : Math.max(1f, getHeight());
            float px = Math.max(2f, Math.min(gw - 2f, gw * 0.50f + nx * (gw * 0.32f)));
            float py = Math.max(2f, Math.min(gh - 2f, gh * 0.48f + ny * (gh * 0.36f)));
            if (mOnNativeMouse5 != null) mOnNativeMouse5.invoke(null, androidBtn, action, px, py, false);
            else if (mOnNativeMouse4 != null) mOnNativeMouse4.invoke(null, androidBtn, action, px, py);
        } catch (Exception ignored) {}
    }

    private void pushAnalog(float nx, float ny, boolean hold) {
        nativeAnalog(nx, ny, hold ? 1 : 0);
        sdlMouseJava(0, MotionEvent.ACTION_MOVE, nx, ny);
        if (hold && !rmbDown) {
            sdlMouseJava(2, MotionEvent.ACTION_DOWN, nx, ny);
            rmbDown = true;
        } else if (!hold && rmbDown) {
            sdlMouseJava(2, MotionEvent.ACTION_UP, nx, ny);
            rmbDown = false;
        }
    }

    private void fireKey(int scan, int sym, int androidKey, boolean down) {
        View surf = getSdlSurface();
        if (surf != null && !surf.hasFocus()) surf.requestFocus();
        if (scan != 0) nativeKey(scan, sym, down ? 1 : 0);
        if (androidKey != 0) {
            if (down) SDLActivity.onNativeKeyDown(androidKey);
            else SDLActivity.onNativeKeyUp(androidKey);
        }
    }

    private final Runnable runLoop = new Runnable() {
        @Override
        public void run() {
            if (hudVis && !edit && stkAct && stkPwr > 0.08f) {
                pushAnalog(stkNx * stkPwr, stkNy * stkPwr, stkPwr > 0.16f);
                postDelayed(this, 25);
            }
        }
    };

    public TouchOverlayView(Context c) {
        super(c);
        prefs = c.getSharedPreferences("nox_hud_v26", 0);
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
            stkAct = false; stkId = -1; stkPwr = 0f;
            pushAnalog(0f, 0f, false);
        } else {
            View surf = getSdlSurface();
            if (surf != null) surf.requestFocus();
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
    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        btns.clear();
        float u = Math.min(w, h);
        sbR = u * 0.165f; sbX = sbR + u * 0.07f; sbY = h - sbR - u * 0.12f; skX = sbX; skY = sbY;

        float uR = u * 0.055f, uY = u * 0.15f, sx = uR + u * 0.03f, step = uR * 2.25f;
        btns.add(new Btn("swap", "SWAP", sx, uY, uR, Color.argb(175, 80, 120, 160), 25, 118, KeyEvent.KEYCODE_V, 0, false));
        btns.add(new Btn("map", "MAP", sx + step, uY, uR, Color.argb(175, 80, 140, 110), 43, 9, KeyEvent.KEYCODE_TAB, 0, false));
        btns.add(new Btn("book", "BOOK", sx + step * 2f, uY, uR, cCol(), 5, 98, KeyEvent.KEYCODE_B, 0, true));
        clsBtn = new Btn("cls", "WAR", sx + step * 3f, uY, uR, cCol(), 0, 0, 0, 0, true);
        btns.add(clsBtn);

        float tY = uR + u * 0.04f;
        btns.add(new Btn("inv", "INV", w - uR * 3.6f - u * 0.18f, tY, uR, Color.argb(175, 150, 120, 70), 12, 105, KeyEvent.KEYCODE_I, 0, false));
        btns.add(new Btn("set", "SET", w - uR - u * 0.18f, tY, uR, Color.argb(175, 100, 100, 100), 41, 27, KeyEvent.KEYCODE_ESCAPE, 0, false));

        float aR = u * 0.145f, aX = w - aR - u * 0.15f, aY = h - aR - u * 0.06f;
        btns.add(new Btn("atk", "ATK", aX, aY, aR, cCol(), 0, 0, 0, 1, true));

        float sR = u * 0.088f;
        btns.add(new Btn("jmp", "JUMP", aX - aR - sR - u * 0.03f, aY + (aR - sR) * 0.35f, sR, cCol(), 44, 32, KeyEvent.KEYCODE_SPACE, 0, true));
        btns.add(new Btn("mov", "MOVE", aX, aY - aR - sR - u * 0.03f, sR, cCol(), 225, 1073742049, KeyEvent.KEYCODE_SHIFT_LEFT, 0, true));

        int[] skillScans = {4, 22, 7, 9, 10};
        int[] skillSyms  = {97, 115, 100, 102, 103};
        int[] skillAKeys = {KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        float spR = u * 0.056f, rR = aR + sR * 2.05f + spR * 1.15f;
        float s5X = aX, s5Y = aY - rR;
        for (int i = 0; i < 5; i++) {
            double a = Math.toRadians(180 - i * 22.5);
            float bx = aX + (float) (Math.cos(a) * rR);
            float by = aY - (float) (Math.sin(a) * rR);
            btns.add(new Btn("s" + i, String.valueOf(i + 1), bx, by, spR, cCol(), skillScans[i], skillSyms[i], skillAKeys[i], 0, true));
            if (i == 4) { s5X = bx; s5Y = by; }
        }
        setBtn = new Btn("ss", "SET: I", s5X, s5Y - spR * 2.25f, spR, cCol(), 0, 0, 0, 0, true);
        btns.add(setBtn);

        float pX = w - spR - u * 0.035f, hY = h * 0.27f;
        btns.add(new Btn("hp", "HP", pX, hY, spR, Color.argb(185, 200, 45, 45), 27, 120, KeyEvent.KEYCODE_X, 0, false));
        btns.add(new Btn("mp", "MP", pX, hY + spR * 2.35f, spR, Color.argb(185, 45, 95, 210), 6, 99, KeyEvent.KEYCODE_C, 0, false));
        btns.add(new Btn("an", "ANTI", pX, hY + spR * 4.7f, spR, Color.argb(185, 45, 165, 75), 29, 122, KeyEvent.KEYCODE_Z, 0, false));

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

        if (!hudVis) return false;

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
                    if (setIdx == 1) {
                        fireKey(21, 114, KeyEvent.KEYCODE_R, true);
                        fireKey(21, 114, KeyEvent.KEYCODE_R, false);
                    } else {
                        fireKey(26, 119, KeyEvent.KEYCODE_W, true);
                        fireKey(26, 119, KeyEvent.KEYCODE_W, false);
                    }
                } else if ("cls".equals(b.id)) {
                    clsIdx = (clsIdx + 1) % 3;
                    b.lbl = clsIdx == 0 ? "WAR" : (clsIdx == 1 ? "CON" : "WIZ");
                    int nc = cCol();
                    for (Btn hb : btns) if (hb.cls) hb.col = nc;
                } else {
                    if (b.scan != 0 || b.androidKey != 0) fireKey(b.scan, b.sym, b.androidKey, true);
                    if (b.mb != 0) {
                        nativeMouseBtn(b.mb, 1, stkNx, stkNy);
                        sdlMouseJava(b.mb, MotionEvent.ACTION_DOWN, stkNx, stkNy);
                    }
                }
                invalidate();
                return true;
            }

            if (!stkAct && x < getWidth() * 0.45f) {
                stkAct = true;
                stkId = id;
                updateStick(x, y);
                removeCallbacks(runLoop);
                post(runLoop);
                invalidate();
                return true;
            }
        }

        if (a == MotionEvent.ACTION_MOVE) {
            boolean handled = false;
            for (int i = 0; i < e.getPointerCount(); i++) {
                int pid = e.getPointerId(i);
                float px = e.getX(i), py = e.getY(i);
                if (stkAct && pid == stkId) {
                    updateStick(px, py);
                    handled = true;
                } else {
                    Btn b = ptrs.get(pid);
                    if (b != null && b.mb != 0) {
                        nativeMouseBtn(b.mb, 1, stkNx, stkNy);
                        sdlMouseJava(0, MotionEvent.ACTION_MOVE, stkNx, stkNy);
                        handled = true;
                    }
                }
            }
            if (handled) {
                invalidate();
                return true;
            }
        }

        if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP || a == MotionEvent.ACTION_CANCEL) {
            if (stkAct && id == stkId) {
                stkAct = false;
                stkId = -1;
                skX = sbX; skY = sbY;
                stkPwr = 0f;
                removeCallbacks(runLoop);
                pushAnalog(0f, 0f, false);
                invalidate();
                return true;
            }
            Btn b = ptrs.remove(id);
            if (b != null) {
                b.prs = false;
                if (b.scan != 0 || b.androidKey != 0) fireKey(b.scan, b.sym, b.androidKey, false);
                if (b.mb != 0) {
                    nativeMouseBtn(b.mb, 0, stkNx, stkNy);
                    sdlMouseJava(b.mb, MotionEvent.ACTION_UP, stkNx, stkNy);
                }
                invalidate();
                return true;
            }
        }

        return false;
    }

    private void updateStick(float x, float y) {
        float dx = x - sbX, dy = y - sbY;
        float dist = (float) Math.hypot(dx, dy);
        float maxR = sbR > 0 ? sbR : 100f;
        if (dist > maxR) {
            skX = sbX + (dx / dist) * maxR;
            skY = sbY + (dy / dist) * maxR;
        } else {
            skX = x;
            skY = y;
        }
        stkPwr = Math.min(1f, dist / maxR);
        if (dist > 1f) {
            stkNx = dx / dist;
            stkNy = dy / dist;
        }
        pushAnalog(stkNx * stkPwr, stkNy * stkPwr, stkPwr > 0.16f);
    }
}
"""
open(t, "w").write(new_touch)
EOF


