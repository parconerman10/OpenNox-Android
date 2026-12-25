package com.parconerman10.opennox;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.os.SystemClock;
import android.view.InputDevice;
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
            this.id = id;
            this.label = label;
            this.cx = cx;
            this.cy = cy;
            this.radius = radius;
            this.color = color;
            this.keyCode = keyCode;
            this.sdlMouseBtn = sdlMouseBtn;
            this.alsoLeftClick = alsoLeftClick;
            this.isClassThemed = isClassThemed;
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
    private int currentSkillSet = 1, currentClassTheme = 0;
    private int stickPointerId = -1, aimPointerId = -1;
    private float stickBaseX, stickBaseY, stickBaseR, stickKnobX, stickKnobY, cursorX, cursorY;
    private float walkTargetX, walkTargetY;

    private final Paint circlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    private final Runnable walkLoop = new Runnable() {
        @Override
        public void run() {
            if (stickActive && hudVisible && !editMode) {
                dispatchDirectMouse(MotionEvent.ACTION_MOVE, SDL_BTN_RIGHT, walkTargetX, walkTargetY);
                postDelayed(this, 33);
            }
        }
    };

    public TouchOverlayView(Context context) {
        super(context);
        prefs = context.getSharedPreferences("nox_hud_prefs_v7", Context.MODE_PRIVATE);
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

    private void releaseAllInputs() {
        removeCallbacks(walkLoop);
        for (HudButton b : activePointers.values()) {
            b.pressed = false;
            if (b.keyCode != 0) SDLActivity.onNativeKeyUp(b.keyCode);
            if (b.sdlMouseBtn != 0) dispatchDirectMouse(MotionEvent.ACTION_UP, b.sdlMouseBtn, cursorX, cursorY);
            if (b.alsoLeftClick) dispatchDirectMouse(MotionEvent.ACTION_UP, SDL_BTN_LEFT, cursorX, cursorY);
        }
        activePointers.clear();
        if (stickActive) {
            stickActive = false;
            stickPointerId = -1;
            stickKnobX = stickBaseX;
            stickKnobY = stickBaseY;
            dispatchDirectMouse(MotionEvent.ACTION_UP, SDL_BTN_RIGHT, walkTargetX, walkTargetY);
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
        stickKnobX = stickBaseX;
        stickKnobY = stickBaseY;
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
        cursorX = walkTargetX = w * 0.5f;
        cursorY = walkTargetY = h * 0.5f;

        stickBaseR = unit * 0.145f;
        stickBaseX = stickBaseR + unit * 0.08f;
        stickBaseY = h - stickBaseR - unit * 0.16f;
        stickKnobX = stickBaseX;
        stickKnobY = stickBaseY;

        float utilR = unit * 0.050f;
        float underBuffY = unit * 0.16f;
        buttons.add(new HudButton("swap", "SWAP", utilR + unit * 0.03f, underBuffY, utilR, Color.argb(155, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        buttons.add(new HudButton("map", "MAP", utilR * 3.3f + unit * 0.03f, underBuffY, utilR, Color.argb(155, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));
        classThemeBtn = new HudButton("classtheme", getClassLabel(), utilR * 5.6f + unit * 0.03f, underBuffY, utilR, getClassColor(), 0, 0, false, true);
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
        int spellKeys = {KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        float ringRadius = atkR + smallActionR * 1.95f + spR * 1.15f;
        for (int i = 0; i < 5; i++) {
            double angle = Math.toRadians(180 - (i * 22));
            buttons.add(new HudButton("sp" + (i + 1), String.valueOf(i + 1), atkX + (float) (Math.cos(angle) * ringRadius), atkY - (float) (Math.sin(angle) * ringRadius), spR, getClassColor(), spellKeys[i], 0, false, true));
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

    private String getClassLabel() {
        return currentClassTheme == 0 ? "WAR" : (currentClassTheme == 1 ? "CON" : "WIZ");
    }

    private void cycleClassTheme() {
        currentClassTheme = (currentClassTheme + 1) % 3;
        int newColor = getClassColor();
        if (classThemeBtn != null) classThemeBtn.label = getClassLabel();
        for (HudButton b : buttons) {
            if (b.isClassThemed) b.color = newColor;
        }
    }

    private String getSetLabel() {
        return currentSkillSet == 1 ? "SET: I" : (currentSkillSet == 2 ? "SET: II" : "SET: III");
    }

    private void cycleSkillSet() {
        currentSkillSet = (currentSkillSet % 3) + 1;
        if (setCycleBtn != null) setCycleBtn.label = getSetLabel();
        int fKey = (currentSkillSet == 1) ? KeyEvent.KEYCODE_F1 : (currentSkillSet == 2) ? KeyEvent.KEYCODE_F2 : KeyEvent.KEYCODE_F3;
        SDLActivity.onNativeKeyDown(fKey);
        SDLActivity.onNativeKeyUp(fKey);
    }

    private void dispatchDirectMouse(int action, int sdlButton, float x, float y) {
        float w = Math.max(1f, getWidth());
        float h = Math.max(1f, getHeight());
        cursorX = Math.max(0f, Math.min(w, x));
        cursorY = Math.max(0f, Math.min(h, y));

