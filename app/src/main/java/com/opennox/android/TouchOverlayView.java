package com.parconerman10.opennox;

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

    private static class HudButton {
        String id;
        String label;
        float cx, cy, radius;
        int color;
        int keyCode;
        int mouseButton;
        boolean alsoLeftClick;
        boolean isClassThemed;
        boolean pressed = false;

        HudButton(String id, String label, float cx, float cy, float radius, int color, int keyCode, int mouseButton, boolean alsoLeftClick, boolean isClassThemed) {
            this.id = id;
            this.label = label;
            this.cx = cx;
            this.cy = cy;
            this.radius = radius;
            this.color = color;
            this.keyCode = keyCode;
            this.mouseButton = mouseButton;
            this.alsoLeftClick = alsoLeftClick;
            this.isClassThemed = isClassThemed;
        }

        boolean contains(float x, float y) {
            float dx = x - cx;
            float dy = y - cy;
            return (dx * dx + dy * dy) <= (radius * radius * 1.25f);
        }
    }

    private final List<HudButton> buttons = new ArrayList<>();
    private final Map<Integer, HudButton> activePointers = new HashMap<>();
    private final SharedPreferences prefs;

    private boolean hudVisible = false;
    private boolean editMode = false;
    private HudButton draggingButton = null;
    private boolean draggingStick = false;

    private int currentSkillSet = 1;
    private int currentClassTheme = 0; // 0 = Warrior (Red), 1 = Conjurer (Green), 2 = Wizard (Blue)
    private HudButton setCycleBtn;
    private HudButton classThemeBtn;

    private float stickBaseX, stickBaseY, stickBaseR;
    private float stickKnobX, stickKnobY;
    private int stickPointerId = -1;
    private boolean stickActive = false;
    private float cursorX, cursorY;
    private int aimPointerId = -1;

    private final Paint circlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    public TouchOverlayView(Context context) {
        super(context);
        prefs = context.getSharedPreferences("nox_hud_prefs_v2", Context.MODE_PRIVATE);

        strokePaint.setStyle(Paint.Style.STROKE);
        strokePaint.setStrokeWidth(3.5f);

        textPaint.setColor(Color.WHITE);
        textPaint.setTextAlign(Paint.Align.CENTER);
        textPaint.setFakeBoldText(true);
    }

    public void setHudVisible(boolean visible) {
        this.hudVisible = visible;
        if (!visible) {
            releaseAllInputs();
        }
        invalidate();
    }

    public void setEditMode(boolean enabled) {
        this.editMode = enabled;
        draggingButton = null;
        draggingStick = false;
        if (!enabled) {
            savePositions();
        }
        invalidate();
    }

    private void releaseAllInputs() {
        for (HudButton b : activePointers.values()) {
            b.pressed = false;
            if (b.keyCode != 0) SDLActivity.onNativeKeyUp(b.keyCode);
            if (b.mouseButton != 0) sendMouse(MotionEvent.ACTION_UP, b.mouseButton, cursorX, cursorY);
            if (b.alsoLeftClick) sendMouse(MotionEvent.ACTION_UP, 1, cursorX, cursorY);
        }
        activePointers.clear();
        if (stickActive) {
            stickActive = false;
            stickPointerId = -1;
            stickKnobX = stickBaseX;
            stickKnobY = stickBaseY;
            sendMouse(MotionEvent.ACTION_UP, 3, cursorX, cursorY);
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
        cursorX = w * 0.5f;
        cursorY = h * 0.5f;

        // Left Analog Stick (Movement + Aim) sa kaliwang ibaba
        stickBaseR = unit * 0.145f;
        stickBaseX = stickBaseR + unit * 0.08f;
        stickBaseY = h - stickBaseR - unit * 0.16f;
        stickKnobX = stickBaseX;
        stickKnobY = stickBaseY;

        // 1. Itaas-Kaliwa: SWAP, MAP, at Class Theme Switcher (WAR / CON / WIZ)
        float utilR = unit * 0.050f;
        float underBuffY = unit * 0.16f;
        buttons.add(new HudButton("swap", "SWAP", utilR + unit * 0.03f, underBuffY, utilR, Color.argb(155, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        buttons.add(new HudButton("map", "MAP", utilR * 3.3f + unit * 0.03f, underBuffY, utilR, Color.argb(155, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));

        classThemeBtn = new HudButton("classtheme", getClassLabel(), utilR * 5.6f + unit * 0.03f, underBuffY, utilR, getClassColor(), 0, 0, false, true);
        buttons.add(classThemeBtn);

        // 2. Itaas-Kanan: INV at SET
        float topY = utilR + unit * 0.035f;
        buttons.add(new HudButton("inv", "INV", w - utilR * 3.3f - unit * 0.22f, topY, utilR, Color.argb(150, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false));
        buttons.add(new HudButton("set", "SET", w - utilR - unit * 0.22f, topY, utilR, Color.argb(150, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false));

        // 3. Mas Malaking Action Cluster: ATK, JUMP/ACT, at MOVE (lahat sumusunod sa Class Color!)
        float atkR = unit * 0.128f;
        float atkX = w - atkR - unit * 0.17f;
        float atkY = h - atkR - unit * 0.07f;
        buttons.add(new HudButton("atk", "ATK", atkX, atkY, atkR, getClassColor(), 0, 1, false, true));

        float smallActionR = unit * 0.075f;
        float jumpX = atkX - atkR - smallActionR - unit * 0.028f;
        float jumpY = atkY + (atkR - smallActionR) * 0.45f;
        buttons.add(new HudButton("jump", "JUMP/ACT", jumpX, jumpY, smallActionR, getClassColor(), KeyEvent.KEYCODE_SPACE, 0, true, true));

        float moveX = atkX;
        float moveY = atkY - atkR - smallActionR - unit * 0.028f;
        buttons.add(new HudButton("move", "MOVE", moveX, moveY, smallActionR, getClassColor(), 0, 3, false, true));

        // 4. Mas Malalaking 5 Skill Slots (1 - 5) na naka-sync sa Class Color!
        float spR = unit * 0.062f;
        int[] spellKeys = {KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        String[] spellLabels = {"1", "2", "3", "4", "5"};
        float ringRadius = atkR + smallActionR * 1.95f + spR * 1.15f;
        for (int i = 0; i < 5; i++) {
            double angle = Math.toRadians(180 - (i * 22));
            float sx = atkX + (float) (Math.cos(angle) * ringRadius);
            float sy = atkY - (float) (Math.sin(angle) * ringRadius);
            buttons.add(new HudButton("sp" + (i + 1), spellLabels[i], sx, sy, spR, getClassColor(), spellKeys[i], 0, false, true));
        }

        // 5. Mas Malaking Set Skill Button (SET: I -> II -> III) na naka-sync din sa Class Color!
        float setBtnR = unit * 0.062f;
        float setBtnX = atkX - ringRadius * 0.58f;
        float setBtnY = atkY - ringRadius - setBtnR * 0.75f;
        setCycleBtn = new HudButton("skillset", getSetLabel(), setBtnX, setBtnY, setBtnR, getClassColor(), 0, 0, false, true);
        buttons.add(setCycleBtn);

        // 6. Gitnang-Kanan (3 Potions): HP/FOOD, MP, ANTIDOTE
        float potR = unit * 0.052f;
        float potX = w - potR - unit * 0.035f;
        float hpY = h * 0.28f;
        float mpY = hpY + potR * 2.25f;
        float antiY = mpY + potR * 2.25f;
        buttons.add(new HudButton("hp", "HP/FOOD", potX, hpY, potR, Color.argb(170, 200, 45, 45), KeyEvent.KEYCODE_H, 0, false, false));
        buttons.add(new HudButton("mp", "MP", potX, mpY, potR, Color.argb(170, 45, 95, 210), KeyEvent.KEYCODE_Q, 0, false, false));
        buttons.add(new HudButton("anti", "ANTIDOTE", potX, antiY, potR, Color.argb(170, 45, 165, 75), KeyEvent.KEYCODE_C, 0, false, false));

        loadSavedPositions();
    }

    private int getClassColor() {
        if (currentClassTheme == 0) return Color.argb(175, 200, 45, 45);   // Warrior Red
        if (currentClassTheme == 1) return Color.argb(175, 40, 165, 75);   // Conjurer Green
        return Color.argb(175, 45, 110, 215);                              // Wizard Blue
    }

    private String getClassLabel() {
        if (currentClassTheme == 0) return "WAR";
        if (currentClassTheme == 1) return "CON";
        return "WIZ";
    }

    private void cycleClassTheme() {
        currentClassTheme = (currentClassTheme + 1) % 3;
        int newColor = getClassColor();
        if (classThemeBtn != null) {
            classThemeBtn.label = getClassLabel();
        }
        for (HudButton b : buttons) {
            if (b.isClassThemed) {
                b.color = newColor;
            }
        }
    }

    private String getSetLabel() {
