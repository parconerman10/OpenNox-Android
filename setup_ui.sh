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

cat << 'EOF' > app/src/main/java/com/opennox/android/MainActivity.java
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
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import org.libsdl.app.SDLActivity;
import java.io.File;

public class MainActivity extends SDLActivity {
    private TouchOverlayView touchOverlay;
    private TextView watermarkText, mode1TouchBtn, mode2ControlsBtn, editHudBtn, keyboardBtn;
    private View hiddenKeyTarget;
    private boolean isControlsMode = false, isEditMode = false;
    private String gameDataPath;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        setupGameDirectory();
        requestStoragePermissions();
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        hideSystemUI();
        setupCustomOverlay();
    }

    private void setupGameDirectory() {
        File downloadDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
        File noxDir = new File(downloadDir, "noxrpg");
        if (!noxDir.exists()) noxDir.mkdirs();
        gameDataPath = noxDir.getAbsolutePath();
        try { Os.setenv("NOX_DATA_DIR", gameDataPath, true); } catch (Exception e) { e.printStackTrace(); }
    }

    private void requestStoragePermissions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (!Environment.isExternalStorageManager()) {
                Toast.makeText(this, "Allow file access for Download/noxrpg", Toast.LENGTH_LONG).show();
                try {
                    Intent i = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION);
                    i.setData(Uri.parse("package:" + getPackageName()));
                    startActivity(i);
                } catch (Exception e) {
                    startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(new String__ARR__{Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE}, 101);
            }
        }
    }
    private void setupCustomOverlay() {
        FrameLayout root = (FrameLayout) mLayout;
        hiddenKeyTarget = new View(this) {
            @Override public boolean onCheckIsTextEditor() { return true; }
            @Override public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
                outAttrs.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD;
                outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_ACTION_DONE;
                return new BaseInputConnection(this, false) {
                    @Override public boolean commitText(CharSequence text, int newCursorPosition) { sendTextToSDL(text); return true; }
                    @Override public boolean deleteSurroundingText(int beforeLength, int afterLength) {
                        for (int i = 0; i < beforeLength; i++) sendKeyToSDL(KeyEvent.KEYCODE_DEL);
                        return true;
                    }
                    @Override public boolean sendKeyEvent(KeyEvent event) {
                        if (event.getAction() == KeyEvent.ACTION_DOWN) sendKeyToSDL(event.getKeyCode());
                        return super.sendKeyEvent(event);
                    }
                };
            }
        };
        hiddenKeyTarget.setFocusable(true);
        hiddenKeyTarget.setFocusableInTouchMode(true);
        root.addView(hiddenKeyTarget, new FrameLayout.LayoutParams(1, 1));

        touchOverlay = new TouchOverlayView(this);
        touchOverlay.setHudVisible(false);
        root.addView(touchOverlay, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        watermarkText = new TextView(this);
        watermarkText.setText("NOX REVIVE MOBILE");
        watermarkText.setTextColor(Color.argb(235, 255, 225, 130));
        watermarkText.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        watermarkText.setTypeface(Typeface.DEFAULT_BOLD);
        watermarkText.setShadowLayer(6f, 2f, 2f, Color.BLACK);
        FrameLayout.LayoutParams wmParams = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        wmParams.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        wmParams.bottomMargin = 14;
        root.addView(watermarkText, wmParams);

        LinearLayout topBar = new LinearLayout(this);
        topBar.setOrientation(LinearLayout.HORIZONTAL);
        FrameLayout.LayoutParams topBarParams = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        topBarParams.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        topBarParams.topMargin = 10;

        mode1TouchBtn = makeTopBtn(" 1 ", Color.BLACK, Color.argb(220, 255, 215, 80));
        mode2ControlsBtn = makeTopBtn(" 2 ", Color.WHITE, Color.argb(170, 25, 25, 25));
        editHudBtn = makeTopBtn("EDIT", Color.YELLOW, Color.argb(175, 45, 35, 10));
        editHudBtn.setVisibility(View.GONE);
        keyboardBtn = makeTopBtn("ABC", Color.CYAN, Color.argb(175, 15, 35, 45));

        LinearLayout.LayoutParams itemMargin = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        itemMargin.leftMargin = 10;
        topBar.addView(mode1TouchBtn);
        topBar.addView(mode2ControlsBtn, itemMargin);
        topBar.addView(editHudBtn, itemMargin);
        topBar.addView(keyboardBtn, itemMargin);
        root.addView(topBar, topBarParams);

        mode1TouchBtn.setOnClickListener(v -> switchMode(false));
        mode2ControlsBtn.setOnClickListener(v -> switchMode(true));
        keyboardBtn.setOnClickListener(v -> openSoftKeyboard());
        editHudBtn.setOnClickListener(v -> {
            isEditMode = !isEditMode;
            touchOverlay.setEditMode(isEditMode);
            editHudBtn.setText(isEditMode ? "SAVE" : "EDIT");
            Toast.makeText(this, isEditMode ? "Drag buttons or analog" : "Saved!", Toast.LENGTH_SHORT).show();
        });
    }

    private TextView makeTopBtn(String txt, int fg, int bg) {
        TextView tv = new TextView(this);
        tv.setText(txt);
        tv.setTextColor(fg);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        tv.setTypeface(Typeface.DEFAULT_BOLD);
        tv.setBackgroundColor(bg);
        tv.setPadding(22, 10, 22, 10);
        return tv;
    }

    private void switchMode(boolean controlsMode) {
        isControlsMode = controlsMode;
        touchOverlay.setHudVisible(isControlsMode);
        int activeBg = Color.argb(220, 255, 215, 80);
        int idleBg = Color.argb(170, 25, 25, 25);
        mode1TouchBtn.setTextColor(isControlsMode ? Color.WHITE : Color.BLACK);
        mode1TouchBtn.setBackgroundColor(isControlsMode ? idleBg : activeBg);
        mode2ControlsBtn.setTextColor(isControlsMode ? Color.BLACK : Color.WHITE);
        mode2ControlsBtn.setBackgroundColor(isControlsMode ? activeBg : idleBg);
        if (isControlsMode) {
            editHudBtn.setVisibility(View.VISIBLE);
            watermarkText.setVisibility(View.GONE);
        } else {
            isEditMode = false;
            touchOverlay.setEditMode(false);
            editHudBtn.setText("EDIT");
            editHudBtn.setVisibility(View.GONE);
            watermarkText.setVisibility(View.VISIBLE);
        }
    }

    private void openSoftKeyboard() {
        hiddenKeyTarget.requestFocus();
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null) imm.showSoftInput(hiddenKeyTarget, InputMethodManager.SHOW_FORCED);
    }

    private void sendKeyToSDL(int keyCode) {
        SDLActivity.onNativeKeyDown(keyCode);
        SDLActivity.onNativeKeyUp(keyCode);
    }

    private void sendTextToSDL(CharSequence text) {
        if (text == null) return;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c == '\n') sendKeyToSDL(KeyEvent.KEYCODE_ENTER);
            else if (c == ' ') sendKeyToSDL(KeyEvent.KEYCODE_SPACE);
            else if (c >= 'a' && c <= 'z') sendKeyToSDL(KeyEvent.KEYCODE_A + (c - 'a'));
            else if (c >= 'A' && c <= 'Z') {
                SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_SHIFT_LEFT);
                sendKeyToSDL(KeyEvent.KEYCODE_A + (c - 'A'));
                SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_SHIFT_LEFT);
            } else if (c >= '0' && c <= '9') sendKeyToSDL(KeyEvent.KEYCODE_0 + (c - '0'));
        }
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        if (event.getKeyCode() == KeyEvent.KEYCODE_DEL) {
            if (event.getAction() == KeyEvent.ACTION_DOWN) SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DEL);
            else if (event.getAction() == KeyEvent.ACTION_UP) SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DEL);
            return true;
        }
        return super.dispatchKeyEvent(event);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemUI();
    }

    private void hideSystemUI() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_LAYOUT_STABLE

                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_FULLSCREEN);
    }

    @Override protected String__ARR__ getLibraries() { return new String__ARR__{"SDL2", "openal", "opennox"}; }
    @Override protected String__ARR__ getArguments() {
        if (gameDataPath == null) setupGameDirectory();
        return new String__ARR__{"--data=" + gameDataPath};
    }
}
EOF
cat << 'EOF' > app/src/main/java/com/opennox/android/TouchOverlayView.java
package com.opennox.android;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import org.libsdl.app.SDLActivity;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public class TouchOverlayView extends View {
    private static final int SDL_BTN_LEFT = 1;
    private static final int SDL_BTN_RIGHT = 3;

    private static class HudButton {
        String id, label;
        float cx, cy, radius;
        int color, keyCode, sdlMouseBtn;
        boolean alsoLeftClick, isClassThemed, pressed;

        HudButton(String id, String label, float cx, float cy, float radius, int color, int keyCode, int sdlMouseBtn, boolean alsoLeftClick, boolean isClassThemed) {
            this.id = id; this.label = label; this.cx = cx; this.cy = cy; this.radius = radius;
            this.color = color; this.keyCode = keyCode; this.sdlMouseBtn = sdlMouseBtn;
            this.alsoLeftClick = alsoLeftClick; this.isClassThemed = isClassThemed;
        }
        boolean contains(float x, float y) {
            float dx = x - cx, dy = y - cy;
            return (dx * dx + dy * dy) <= (radius * radius * 1.25f);
        }
    }

    private final List<HudButton> buttons = new ArrayList<>();
    private final Map<Integer, HudButton> activePointers = new HashMap<>();
    private final SharedPreferences prefs;
    private boolean hudVisible = false, editMode = false, draggingStick = false, stickActive = false;
    private HudButton draggingButton = null, setCycleBtn = null, classThemeBtn = null;
    private int currentSkillSet = 1, currentClassTheme = 0, stickPointerId = -1, aimPointerId = -1;
    private float stickBaseX, stickBaseY, stickBaseR, stickKnobX, stickKnobY, cursorX, cursorY;
    private float stickNormX = 0f, stickNormY = 0f, stickPower = 0f, lastAimX = 0f, lastAimY = 0f;
    private boolean upHeld, downHeld, leftHeld, rightHeld;

    private final Paint circlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    private final Runnable walkLoop = new Runnable() {
        @Override public void run() {
            if (stickActive && hudVisible && !editMode) {
                if (stickPower > 0.12f) {
                    SDLActivity.onNativeMouse(SDL_BTN_RIGHT, MotionEvent.ACTION_MOVE, stickNormX * 24f * stickPower, stickNormY * 24f * stickPower, true);
                }
                postDelayed(this, 25);
            }
        }
    };

    public TouchOverlayView(Context context) {
        super(context);
        prefs = context.getSharedPreferences("nox_hud_prefs_v10", Context.MODE_PRIVATE);
        strokePaint.setStyle(Paint.Style.STROKE);
        strokePaint.setStrokeWidth(3.5f);
        textPaint.setColor(Color.WHITE);
        textPaint.setTextAlign(Paint.Align.CENTER);
        textPaint.setFakeBoldText(true);
    }

    public void setHudVisible(boolean visible) {
        this.hudVisible = visible;
        if (!visible) releaseAllInputs();
        invalidate();
    }

    public void setEditMode(boolean enabled) {
        this.editMode = enabled;
        draggingButton = null;
        draggingStick = false;
        if (!enabled) savePositions();
        invalidate();
    }

    private void releaseDirKeys() {
        if (upHeld) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); upHeld = false; }
        if (downHeld) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); downHeld = false; }
        if (leftHeld) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); leftHeld = false; }
        if (rightHeld) { SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); rightHeld = false; }
    }

    private void releaseAllInputs() {
        removeCallbacks(walkLoop);
        releaseDirKeys();
        for (HudButton b : activePointers.values()) {
            b.pressed = false;
            if (b.keyCode != 0) SDLActivity.onNativeKeyUp(b.keyCode);
            if (b.sdlMouseBtn != 0) SDLActivity.onNativeMouse(b.sdlMouseBtn, MotionEvent.ACTION_UP, 0f, 0f, true);
            if (b.alsoLeftClick) SDLActivity.onNativeMouse(SDL_BTN_LEFT, MotionEvent.ACTION_UP, 0f, 0f, true);
        }
        activePointers.clear();
        if (stickActive) {
            stickActive = false; stickPointerId = -1; stickPower = 0f;
            stickKnobX = stickBaseX; stickKnobY = stickBaseY;
            SDLActivity.onNativeMouse(SDL_BTN_RIGHT, MotionEvent.ACTION_UP, 0f, 0f, true);
        }
        aimPointerId = -1;
    }

    private void savePositions() {
        SharedPreferences.Editor ed = prefs.edit();
        ed.putFloat("stick_x", stickBaseX);
        ed.putFloat("stick_y", stickBaseY);
        for (HudButton b : buttons) {
            ed.putFloat("btn_x_" + b.id, b.cx);
            ed.putFloat("btn_y_" + b.id, b.cy);
        }
        ed.apply();
    }

    private void loadSavedPositions() {
        stickBaseX = prefs.getFloat("stick_x", stickBaseX);
        stickBaseY = prefs.getFloat("stick_y", stickBaseY);
        stickKnobX = stickBaseX; stickKnobY = stickBaseY;
        for (HudButton b : buttons) {
            b.cx = prefs.getFloat("btn_x_" + b.id, b.cx);
            b.cy = prefs.getFloat("btn_y_" + b.id, b.cy);
        }
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldw, int oldh) {
        super.onSizeChanged(w, h, oldw, oldh);
        buttons.clear();
        float unit = Math.min(w, h);
        cursorX = w * 0.5f; cursorY = h * 0.5f;

        stickBaseR = unit * 0.145f;
        stickBaseX = stickBaseR + unit * 0.08f;
        stickBaseY = h - stickBaseR - unit * 0.16f;
        stickKnobX = stickBaseX; stickKnobY = stickBaseY;

        float utilR = unit * 0.048f;
        float underBuffY = unit * 0.16f;
        float startX = utilR + unit * 0.025f;
        float stepX = utilR * 2.25f;
        buttons.add(new HudButton("swap", "SWAP", startX, underBuffY, utilR, Color.argb(155, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        buttons.add(new HudButton("map", "MAP", startX + stepX, underBuffY, utilR, Color.argb(155, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));
        buttons.add(new HudButton("book", "BOOK", startX + stepX * 2f, underBuffY, utilR, getClassColor(), KeyEvent.KEYCODE_B, 0, false, true));
        classThemeBtn = new HudButton("classtheme", getClassLabel(), startX + stepX * 3f, underBuffY, utilR, getClassColor(), 0, 0, false, true);
        buttons.add(classThemeBtn);

        float topY = utilR + unit * 0.035f;
        buttons.add(new HudButton("inv", "INV", w - utilR * 3.3f - unit * 0.22f, topY, utilR, Color.argb(150, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false));
        buttons.add(new HudButton("set", "SET", w - utilR - unit * 0.22f, topY, utilR, Color.argb(150, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false));

        float atkR = unit * 0.132f;
        float atkX = w - atkR - unit * 0.17f;
        float atkY = h - atkR - unit * 0.07f;
        buttons.add(new HudButton("atk", "ATK", atkX, atkY, atkR, getClassColor(), 0, SDL_BTN_LEFT, false, true));

        float smallActionR = unit * 0.078f;
        buttons.add(new HudButton("jump", "JUMP/ACT", atkX - atkR - smallActionR - unit * 0.028f, atkY + (atkR - smallActionR) * 0.45f, smallActionR, getClassColor(), KeyEvent.KEYCODE_SPACE, 0, true, true));
        buttons.add(new HudButton("move", "MOVE", atkX, atkY - atkR - smallActionR - unit * 0.028f, smallActionR, getClassColor(), 0, SDL_BTN_RIGHT, false, true));

        float spR = unit * 0.065f;
        int__ARR__ spellKeys = new int__ARR__{KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        float ringRadius = atkR + smallActionR * 1.95f + spR * 1.15f;
        for (int i = 0; i < 5; i++) {
            double angle = Math.toRadians(180 - (i * 22));
            buttons.add(new HudButton("sp" + (i + 1), String.valueOf(i + 1), atkX + (float) (Math.cos(angle) * ringRadius), atkY - (float) (Math.sin(angle) * ringRadius), spR, getClassColor(), spellKeys__IDX__, 0, false, true));
        }

        float setBtnR = unit * 0.065f;
        setCycleBtn = new HudButton("skillset", getSetLabel(), atkX - ringRadius * 0.58f, atkY - ringRadius - setBtnR * 0.75f, setBtnR, getClassColor(), 0, 0, false, true);
        buttons.add(setCycleBtn);

        float potR = unit * 0.052f;
        float potX = w - potR - unit * 0.035f;
        float hpY = h * 0.28f;
        buttons.add(new HudButton("hp", "HP/FOOD", potX, hpY, potR, Color.argb(170, 200, 45, 45), KeyEvent.KEYCODE_H, 0, false, false));
        buttons.add(new HudButton("mp", "MP", potX, hpY + potR * 2.25f, potR, Color.argb(170, 45, 95, 210), KeyEvent.KEYCODE_Q, 0, false, false));
        buttons.add(new HudButton("anti", "ANTIDOTE", potX, hpY + potR * 4.5f, potR, Color.argb(170, 45, 165, 75), KeyEvent.KEYCODE_C, 0, false, false));

        loadSavedPositions();
    }

    private int getClassColor() {
        if (currentClassTheme == 0) return Color.argb(175, 200, 45, 45);
        if (currentClassTheme == 1) return Color.argb(175, 40, 165, 75);
        return Color.argb(175, 45, 110, 215);
    }

    private String getClassLabel() { return currentClassTheme == 0 ? "WAR" : (currentClassTheme == 1 ? "CON" : "WIZ"); }

    private void cycleClassTheme() {
        currentClassTheme = (currentClassTheme + 1) % 3;
        int newColor = getClassColor();
        if (classThemeBtn != null) classThemeBtn.label = getClassLabel();
        for (HudButton b : buttons) if (b.isClassThemed) b.color = newColor;
    }
    private String getSetLabel() { return currentSkillSet == 1 ? "SET: I" : (currentSkillSet == 2 ? "SET: II" : "SET: III"); }

    private void cycleSkillSet() {
        currentSkillSet = (currentSkillSet % 3) + 1;
        if (setCycleBtn != null) setCycleBtn.label = getSetLabel();
        int fKey = (currentSkillSet == 1) ? KeyEvent.KEYCODE_F1 : (currentSkillSet == 2) ? KeyEvent.KEYCODE_F2 : KeyEvent.KEYCODE_F3;
        SDLActivity.onNativeKeyDown(fKey);
        SDLActivity.onNativeKeyUp(fKey);
    }

    private void sendMenuMouse(int action, int sdlButton, float x, float y) {
        float w = Math.max(1f, getWidth()), h = Math.max(1f, getHeight());
        cursorX = Math.max(0f, Math.min(w, x));
        cursorY = Math.max(0f, Math.min(h, y));
        float surfW = (SDLActivity.mSurface != null && SDLActivity.mSurface.getWidth() > 0) ? SDLActivity.mSurface.getWidth() : w;
        float surfH = (SDLActivity.mSurface != null && SDLActivity.mSurface.getHeight() > 0) ? SDLActivity.mSurface.getHeight() : h;
        SDLActivity.onNativeMouse(sdlButton, action, cursorX * (surfW / w), cursorY * (surfH / h), false);
    }

    private void updateAnalogStick(float touchX, float touchY, boolean isDown) {
        float dx = touchX - stickBaseX, dy = touchY - stickBaseY;
        float dist = (float) Math.hypot(dx, dy);
        if (dist > stickBaseR && dist > 0f) {
            stickKnobX = stickBaseX + (dx / dist) * stickBaseR;
            stickKnobY = stickBaseY + (dy / dist) * stickBaseR;
            stickPower = 1f;
        } else {
            stickKnobX = touchX; stickKnobY = touchY;
            stickPower = (stickBaseR > 0f) ? (dist / stickBaseR) : 0f;
        }
        if (dist > 1f) { stickNormX = dx / dist; stickNormY = dy / dist; }

        if (isDown) SDLActivity.onNativeMouse(SDL_BTN_RIGHT, MotionEvent.ACTION_DOWN, stickNormX * 45f, stickNormY * 45f, true);
        else if (stickPower > 0.12f) SDLActivity.onNativeMouse(SDL_BTN_RIGHT, MotionEvent.ACTION_MOVE, stickNormX * 28f * stickPower, stickNormY * 28f * stickPower, true);

        boolean wantUp = (stickPower > 0.22f) && (stickNormY < -0.35f);
        boolean wantDown = (stickPower > 0.22f) && (stickNormY > 0.35f);
        boolean wantLeft = (stickPower > 0.22f) && (stickNormX < -0.35f);
        boolean wantRight = (stickPower > 0.22f) && (stickNormX > 0.35f);

        if (wantUp != upHeld) { if (wantUp) SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_UP); else SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_UP); upHeld = wantUp; }
        if (wantDown != downHeld) { if (wantDown) SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_DOWN); else SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_DOWN); downHeld = wantDown; }
        if (wantLeft != leftHeld) { if (wantLeft) SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_LEFT); else SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_LEFT); leftHeld = wantLeft; }
        if (wantRight != rightHeld) { if (wantRight) SDLActivity.onNativeKeyDown(KeyEvent.KEYCODE_DPAD_RIGHT); else SDLActivity.onNativeKeyUp(KeyEvent.KEYCODE_DPAD_RIGHT); rightHeld = wantRight; }
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        int action = event.getActionMasked();
        int idx = event.getActionIndex();
        int pid = event.getPointerId(idx);
        float x = event.getX(idx), y = event.getY(idx);

        if (!hudVisible) {
            if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE) sendMenuMouse(MotionEvent.ACTION_MOVE, 0, x, y);
            else if (action == MotionEvent.ACTION_UP) {
                sendMenuMouse(MotionEvent.ACTION_MOVE, 0, x, y);
                sendMenuMouse(MotionEvent.ACTION_DOWN, SDL_BTN_LEFT, x, y);
                sendMenuMouse(MotionEvent.ACTION_UP, SDL_BTN_LEFT, x, y);
            }
            return true;
        }

        if (editMode) {
            if (action == MotionEvent.ACTION_DOWN) {
                float sdx = x - stickBaseX, sdy = y - stickBaseY;
                if (sdx * sdx + sdy * sdy <= stickBaseR * stickBaseR * 1.2f) { draggingStick = true; return true; }
                for (int i = buttons.size() - 1; i >= 0; i--) {
                    if (buttons.get(i).contains(x, y)) { draggingButton = buttons.get(i); return true; }
                }
            } else if (action == MotionEvent.ACTION_MOVE) {
                if (draggingStick) { stickBaseX = stickKnobX = x; stickBaseY = stickKnobY = y; invalidate(); }
                else if (draggingButton != null) { draggingButton.cx = x; draggingButton.cy = y; invalidate(); }
            } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                draggingStick = false; draggingButton = null;
            }
            return true;
        }

        switch (action) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN: {
                for (int i = buttons.size() - 1; i >= 0; i--) {
                    HudButton b = buttons.get(i);
                    if (b.contains(x, y)) {
                        b.pressed = true;
                        activePointers.put(pid, b);
                        if (b == classThemeBtn) cycleClassTheme();
                        else if (b == setCycleBtn) cycleSkillSet();
                        else {
                            if (b.keyCode != 0) SDLActivity.onNativeKeyDown(b.keyCode);
                            if (b.sdlMouseBtn != 0) SDLActivity.onNativeMouse(b.sdlMouseBtn, MotionEvent.ACTION_DOWN, 0f, 0f, true);
                            if (b.alsoLeftClick) SDLActivity.onNativeMouse(SDL_BTN_LEFT, MotionEvent.ACTION_DOWN, 0f, 0f, true);
                        }
                        invalidate();
                        return true;
                    }
                }
                float sdx = x - stickBaseX, sdy = y - stickBaseY;
                if (stickPointerId == -1 && (sdx * sdx + sdy * sdy <= stickBaseR * stickBaseR * 1.8f)) {
                    stickPointerId = pid; stickActive = true;
                    updateAnalogStick(x, y, true);
                    removeCallbacks(walkLoop);
                    postDelayed(walkLoop, 25);
                    invalidate();
                    return true;
                }
                if (aimPointerId == -1) { aimPointerId = pid; lastAimX = x; lastAimY = y; }
                break;
            }
            case MotionEvent.ACTION_MOVE: {
                for (int i = 0; i < event.getPointerCount(); i++) {
                    int p = event.getPointerId(i);
                    if (p == stickPointerId) { updateAnalogStick(event.getX(i), event.getY(i), false); invalidate(); }
                    else if (p == aimPointerId) {
                        float nx = event.getX(i), ny = event.getY(i);
                        SDLActivity.onNativeMouse(0, MotionEvent.ACTION_MOVE, nx - lastAimX, ny - lastAimY, true);
                        lastAimX = nx; lastAimY = ny;
                    }
                }
                break;
            }
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP:
            case MotionEvent.ACTION_CANCEL: {
                HudButton b = activePointers.remove(pid);
                if (b != null) {
                    b.pressed = false;
                    if (b.keyCode != 0) SDLActivity.onNativeKeyUp(b.keyCode);
                    if (b.sdlMouseBtn != 0) SDLActivity.onNativeMouse(b.sdlMouseBtn, MotionEvent.ACTION_UP, 0f, 0f, true);
                    if (b.alsoLeftClick) SDLActivity.onNativeMouse(SDL_BTN_LEFT, MotionEvent.ACTION_UP, 0f, 0f, true);
                    invalidate();
                }
                if (pid == stickPointerId) {
                    stickPointerId = -1; stickActive = false; stickPower = 0f;
                    removeCallbacks(walkLoop); releaseDirKeys();
                    stickKnobX = stickBaseX; stickKnobY = stickBaseY;
                    SDLActivity.onNativeMouse(SDL_BTN_RIGHT, MotionEvent.ACTION_UP, 0f, 0f, true);
                    invalidate();
                }
                if (pid == aimPointerId) {
                    aimPointerId = -1;
                    if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_POINTER_UP) {
                        SDLActivity.onNativeMouse(SDL_BTN_LEFT, MotionEvent.ACTION_DOWN, 0f, 0f, true);
                        SDLActivity.onNativeMouse(SDL_BTN_LEFT, MotionEvent.ACTION_UP, 0f, 0f, true);
                    }
                }
                break;
            }
        }
        return true;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        if (!hudVisible) return;

        circlePaint.setColor(Color.argb(85, 255, 255, 255));
        strokePaint.setColor(editMode ? Color.YELLOW : getClassColor());
        canvas.drawCircle(stickBaseX, stickBaseY, stickBaseR, circlePaint);
        canvas.drawCircle(stickBaseX, stickBaseY, stickBaseR, strokePaint);

        circlePaint.setColor(getClassColor());
        canvas.drawCircle(stickKnobX, stickKnobY, stickBaseR * 0.45f, circlePaint);
        strokePaint.setColor(Color.WHITE);
        canvas.drawCircle(stickKnobX, stickKnobY, stickBaseR * 0.45f, strokePaint);

        textPaint.setTextSize(stickBaseR * 0.24f);
        canvas.drawText("MOVE / AIM", stickBaseX, stickBaseY + stickBaseR + 24f, textPaint);

        for (HudButton b : buttons) {
            circlePaint.setColor(b.pressed ? Color.argb(225, 255, 255, 255) : b.color);
            canvas.drawCircle(b.cx, b.cy, b.radius, circlePaint);
            strokePaint.setColor(editMode ? Color.YELLOW : Color.argb(200, 255, 255, 255));
            canvas.drawCircle(b.cx, b.cy, b.radius, strokePaint);
            textPaint.setColor(b.pressed ? Color.BLACK : Color.WHITE);
            float tSize = b.label.length() > 5 ? b.radius * 0.30f : (b.label.length() > 3 ? b.radius * 0.36f : b.radius * 0.46f);
            textPaint.setTextSize(tSize);
            canvas.drawText(b.label, b.cx, b.cy - ((textPaint.descent() + textPaint.ascent()) / 2f), textPaint);
        }
    }
}
EOF

python3 -c '
lb, rb = chr(91), chr(93)
tag_arr = "_" + "_ARR_" + "_"
tag_idx = "_" + "_IDX_" + "_"
for p in ("app/src/main/java/com/opennox/android/MainActivity.java", "app/src/main/java/com/opennox/android/TouchOverlayView.java"):
    s = open(p).read().replace(tag_arr, lb + rb).replace(tag_idx, lb + "i" + rb)
    s = s.replace("SDLActivity.mSurface != null && SDLActivity.mSurface.getWidth() > 0) ? SDLActivity.mSurface.getWidth() :", "true) ? w :")
    s = s.replace("SDLActivity.mSurface != null && SDLActivity.mSurface.getHeight() > 0) ? SDLActivity.mSurface.getHeight() :", "true) ? h :")
    open(p, "w").write(s)
'
