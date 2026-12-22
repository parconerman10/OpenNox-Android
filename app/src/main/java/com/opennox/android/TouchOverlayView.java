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
            return (dx * dx + dy * dy) <= (radius * radius * 1.2f);
        }
    }

    private final List<HudButton> buttons = new ArrayList<>();
    private final Map<Integer, HudButton> activePointers = new HashMap<>();
    private final SharedPreferences prefs;

    private boolean editMode = false;
    private HudButton draggingButton = null;

    private int currentSkillSet = 1;
    private int currentClassTheme = 0; // 0 = Warrior (Red), 1 = Conjurer (Green), 2 = Wizard (Blue)
    private HudButton setCycleBtn;
    private HudButton classThemeBtn;

    private float stickBaseX, stickBaseY, stickBaseR;
    private float stickKnobX, stickKnobY;
    private int stickPointerId = -1;
    private boolean stickActive = false;
    private float cursorX, cursorY;

    private final Paint circlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    public TouchOverlayView(Context context) {
        super(context);
        prefs = context.getSharedPreferences("nox_hud_prefs_final", Context.MODE_PRIVATE);

        strokePaint.setStyle(Paint.Style.STROKE);
        strokePaint.setStrokeWidth(3f);

        textPaint.setColor(Color.WHITE);
        textPaint.setTextAlign(Paint.Align.CENTER);
        textPaint.setFakeBoldText(true);
    }

    public void setEditMode(boolean enabled) {
        this.editMode = enabled;
        draggingButton = null;
        if (!enabled) {
            savePositions();
        }
        invalidate();
    }

    private void savePositions() {
        SharedPreferences.Editor ed = prefs.edit();
        for (HudButton b : buttons) {
            ed.putFloat("btn_x_" + b.id, b.cx);
            ed.putFloat("btn_y_" + b.id, b.cy);
        }
        ed.apply();
    }

    private void loadSavedPositions() {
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

        stickBaseR = unit * 0.125f;
        stickBaseX = stickBaseR + unit * 0.14f;
        stickBaseY = h - stickBaseR - unit * 0.24f;
        stickKnobX = stickBaseX;
        stickKnobY = stickBaseY;

        // 1. SWAP at MAP sa ilalim mismo ng Buffs sa itaas-kaliwa
        float utilR = unit * 0.046f;
        float underBuffY = unit * 0.16f;
        buttons.add(new HudButton("swap", "SWAP", utilR + unit * 0.03f, underBuffY, utilR, Color.argb(145, 80, 120, 160), KeyEvent.KEYCODE_TAB, 0, false, false));
        buttons.add(new HudButton("map", "MAP", utilR * 3.3f + unit * 0.03f, underBuffY, utilR, Color.argb(145, 80, 140, 110), KeyEvent.KEYCODE_M, 0, false, false));

        // Class Theme Switcher (WAR / CON / WIZ) katabi ng MAP para mabago ang kulay ng controls
        classThemeBtn = new HudButton("classtheme", getClassLabel(), utilR * 5.6f + unit * 0.03f, underBuffY, utilR, getClassColor(), 0, 0, false, true);
        buttons.add(classThemeBtn);

        // 2. Itaas-Kanan: INV (kaliwa) at SET (kanan) sa kaliwa ng target cage
        float topY = utilR + unit * 0.035f;
        buttons.add(new HudButton("inv", "INV", w - utilR * 3.3f - unit * 0.22f, topY, utilR, Color.argb(140, 150, 120, 70), KeyEvent.KEYCODE_I, 0, false, false));
        buttons.add(new HudButton("set", "SET", w - utilR - unit * 0.22f, topY, utilR, Color.argb(140, 100, 100, 100), KeyEvent.KEYCODE_ESCAPE, 0, false, false));

        // 3. Inner Action Cluster (sa kaliwa ng HP/MP tubes)
        float atkR = unit * 0.105f;
        float atkX = w - atkR - unit * 0.18f;
        float atkY = h - atkR - unit * 0.09f;
        buttons.add(new HudButton("atk", "ATK", atkX, atkY, atkR, getClassColor(), 0, 1, false, true));

        float smallActionR = unit * 0.06f;
        float jumpX = atkX - atkR - smallActionR - unit * 0.025f;
        float jumpY = atkY + (atkR - smallActionR) * 0.45f;
        buttons.add(new HudButton("jump", "JUMP/ACT", jumpX, jumpY, smallActionR, Color.argb(155, 65, 155, 95), KeyEvent.KEYCODE_SPACE, 0, true, false));

        float moveX = atkX;
        float moveY = atkY - atkR - smallActionR - unit * 0.025f;
        buttons.add(new HudButton("move", "MOVE", moveX, moveY, smallActionR, Color.argb(155, 60, 130, 195), 0, 3, false, false));

        // 4. Outer Ring ng 5 Skills (1 - 5)
        float spR = unit * 0.048f;
        int[] spellKeys = {KeyEvent.KEYCODE_A, KeyEvent.KEYCODE_S, KeyEvent.KEYCODE_D, KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_G};
        String[] spellLabels = {"1", "2", "3", "4", "5"};
        float ringRadius = atkR + smallActionR * 1.95f + spR * 1.1f;
        for (int i = 0; i < 5; i++) {
            double angle = Math.toRadians(178 - (i * 21));
            float sx = atkX + (float) (Math.cos(angle) * ringRadius);
            float sy = atkY - (float) (Math.sin(angle) * ringRadius);
            buttons.add(new HudButton("sp" + (i + 1), spellLabels[i], sx, sy, spR, getClassColor(), spellKeys[i], 0, false, true));
        }

        // 5. Single Skill Set Cycle Button (SET: I -> II -> III)
        float setBtnR = unit * 0.048f;
        float setBtnX = atkX - ringRadius * 0.55f;
        float setBtnY = atkY - ringRadius - setBtnR * 0.8f;
        setCycleBtn = new HudButton("skillset", getSetLabel(), setBtnX, setBtnY, setBtnR, Color.argb(160, 170, 130, 50), 0, 0, false, false);
        buttons.add(setCycleBtn);

        // 6. Gitnang-Kanan (3 Potions): HP/FOOD, MP, ANTIDOTE
        float potR = unit * 0.048f;
        float potX = w - potR - unit * 0.035f;
        float hpY = h * 0.30f;
        float mpY = hpY + potR * 2.25f;
        float antiY = mpY + potR * 2.25f;
        buttons.add(new HudButton("hp", "HP/FOOD", potX, hpY, potR, Color.argb(165, 200, 45, 45), KeyEvent.KEYCODE_H, 0, false, false));
        buttons.add(new HudButton("mp", "MP", potX, mpY, potR, Color.argb(165, 45, 95, 210), KeyEvent.KEYCODE_Q, 0, false, false));
        buttons.add(new HudButton("anti", "ANTIDOTE", potX, antiY, potR, Color.argb(165, 45, 165, 75), KeyEvent.KEYCODE_C, 0, false, false));

        loadSavedPositions();
    }

    private int getClassColor() {
        if (currentClassTheme == 0) return Color.argb(165, 185, 55, 55);  // Warrior Crimson
        if (currentClassTheme == 1) return Color.argb(165, 45, 150, 85);  // Conjurer Emerald
        return Color.argb(165, 55, 105, 200);                              // Wizard Arcane Blue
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
        if (currentSkillSet == 1) return "SET: I";
        if (currentSkillSet == 2) return "SET: II";
        return "SET: III";
    }

    private void cycleSkillSet() {
        currentSkillSet = (currentSkillSet % 3) + 1;
        if (setCycleBtn != null) {
            setCycleBtn.label = getSetLabel();
        }
        int fKey = (currentSkillSet == 1) ? KeyEvent.KEYCODE_F1 :
                   (currentSkillSet == 2) ? KeyEvent.KEYCODE_F2 : KeyEvent.KEYCODE_F3;
        SDLActivity.onNativeKeyDown(fKey);
        SDLActivity.onNativeKeyUp(fKey);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);

        if (stickActive || editMode) {
            circlePaint.setColor(Color.argb(75, 255, 255, 255));
            strokePaint.setColor(editMode ? Color.YELLOW : Color.argb(170, 255, 255, 255));
            canvas.drawCircle(stickBaseX, stickBaseY, stickBaseR, circlePaint);
            canvas.drawCircle(stickBaseX, stickBaseY, stickBaseR, strokePaint);

            circlePaint.setColor(Color.argb(160, 220, 240, 255));
            canvas.drawCircle(stickKnobX, stickKnobY, stickBaseR * 0.42f, circlePaint);
            textPaint.setTextSize(stickBaseR * 0.24f);
            canvas.drawText("AIM", stickBaseX, stickBaseY + stickBaseR + 20f, textPaint);
        }

