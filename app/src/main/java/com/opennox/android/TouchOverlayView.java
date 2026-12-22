package com.opennox.android;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import org.libsdl.app.SDLActivity;

public class TouchOverlayView extends View {
    private Paint stickOuterPaint, stickCyanRim, stickInnerRim, stickKnobPaint;
    private Paint atkFill, atkOuterRim, atkInnerRim;
    private Paint jmpFill, jmpRim, skillFill, skillRim, hpFill, invFill, textPaint, subTextPaint;

    private float stickCenterX, stickCenterY, stickRadius = 140;
    private float knobX, knobY;
    private int stickPointerId = -1;

    private float atkX, atkY, atkRadius = 92;
    private float skillRadius = 56, utilRadius = 46;
    private float jmpX, jmpY, s1x, s1y, s2x, s2y, s3x, s3y;
    private float hpX, hpY, invX, invY;

    private float screenW = 1280, screenH = 720;

    public TouchOverlayView(Context context) {
        super(context);

        // Original Nox Arcane Cyan Analog Stick
        stickOuterPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        stickOuterPaint.setColor(Color.argb(55, 12, 24, 36));

        stickCyanRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        stickCyanRim.setStyle(Paint.Style.STROKE);
        stickCyanRim.setStrokeWidth(3.5f);
        stickCyanRim.setColor(Color.argb(175, 65, 215, 235)); // Arcane Cyan

        stickInnerRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        stickInnerRim.setStyle(Paint.Style.STROKE);
        stickInnerRim.setStrokeWidth(1.8f);
        stickInnerRim.setColor(Color.argb(110, 180, 240, 255));

        stickKnobPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        stickKnobPaint.setColor(Color.argb(130, 45, 165, 195));

        // Main Attack: Hecubah Royal Violet + Silver-Cyan Double Ring
        atkFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        atkFill.setColor(Color.argb(165, 48, 22, 72));

        atkOuterRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        atkOuterRim.setStyle(Paint.Style.STROKE);
        atkOuterRim.setStrokeWidth(4.5f);
        atkOuterRim.setColor(Color.argb(200, 175, 130, 235));

        atkInnerRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        atkInnerRim.setStyle(Paint.Style.STROKE);
        atkInnerRim.setStrokeWidth(2f);
        atkInnerRim.setColor(Color.argb(150, 95, 225, 240));

        // Jump: Electric Teal
        jmpFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        jmpFill.setColor(Color.argb(160, 18, 95, 110));

        jmpRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        jmpRim.setStyle(Paint.Style.STROKE);
        jmpRim.setStrokeWidth(3.5f);
        jmpRim.setColor(Color.argb(200, 80, 235, 225));

        // Skills: Deep Sapphire + Warm Amber Trim
        skillFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        skillFill.setColor(Color.argb(155, 24, 38, 78));

        skillRim = new Paint(Paint.ANTI_ALIAS_FLAG);
        skillRim.setStyle(Paint.Style.STROKE);
        skillRim.setStrokeWidth(3.5f);
        skillRim.setColor(Color.argb(190, 235, 175, 75));

        // Heal (Ruby) & Inventory (Brass)
        hpFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        hpFill.setColor(Color.argb(155, 145, 28, 58));

        invFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        invFill.setColor(Color.argb(155, 95, 72, 32));

        textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        textPaint.setColor(Color.rgb(242, 248, 255));
        textPaint.setTextSize(27);
        textPaint.setFakeBoldText(true);
        textPaint.setTextAlign(Paint.Align.CENTER);
        textPaint.setShadowLayer(4f, 1f, 2f, Color.BLACK);

        subTextPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        subTextPaint.setColor(Color.rgb(130, 235, 245));
        subTextPaint.setTextSize(19);
        subTextPaint.setTextAlign(Paint.Align.CENTER);
        subTextPaint.setShadowLayer(3f, 1f, 1f, Color.BLACK);
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldw, int oldh) {
        super.onSizeChanged(w, h, oldw, oldh);
        screenW = w;
        screenH = h;

        stickCenterX = w * 0.14f;
        stickCenterY = h * 0.72f;
        knobX = stickCenterX;
        knobY = stickCenterY;

        atkX = w * 0.88f;
        atkY = h * 0.76f;

        jmpX = atkX - 185; jmpY = atkY + 15;   // JUMP (Space)
        s1x  = atkX - 155; s1y  = atkY - 125;  // Skill 1 (A)
        s2x  = atkX - 45;  s2y  = atkY - 195;  // Skill 2 (S)
        s3x  = atkX + 85;  s3y  = atkY - 185;  // Skill 3 (D)

        hpX  = atkX - 305; hpY  = atkY - 5;    // Heal Potion (H)
        invX = w * 0.92f;  invY = h * 0.14f; // Inventory (I)
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        // 1. Runic Double-Ring Analog Stick
        canvas.drawCircle(stickCenterX, stickCenterY, stickRadius, stickOuterPaint);
        canvas.drawCircle(stickCenterX, stickCenterY, stickRadius, stickCyanRim);
        canvas.drawCircle(stickCenterX, stickCenterY, stickRadius * 0.86f, stickInnerRim);
        canvas.drawCircle(knobX, knobY, stickRadius * 0.44f, stickKnobPaint);
        canvas.drawCircle(knobX, knobY, stickRadius * 0.44f, stickCyanRim);

        // 2. Royal Violet Main Attack Button (Double Ring)
        canvas.drawCircle(atkX, atkY, atkRadius, atkFill);
        canvas.drawCircle(atkX, atkY, atkRadius, atkOuterRim);
        canvas.drawCircle(atkX, atkY, atkRadius * 0.86f, atkInnerRim);
        canvas.drawText("ATTACK", atkX, atkY + 10, textPaint);

        // 3. Jump + 3 Arcane Skills Arc
        drawRunicButton(canvas, jmpX, jmpY, skillRadius, jmpFill, jmpRim, "JMP", "SPC");
        drawRunicButton(canvas, s1x, s1y, skillRadius, skillFill, skillRim, "SK1", "A");
        drawRunicButton(canvas, s2x, s2y, skillRadius, skillFill, skillRim, "SK2", "S");
        drawRunicButton(canvas, s3x, s3y, skillRadius, skillFill, skillRim, "SK3", "D");

        // 4. Heal & Inventory
        drawRunicButton(canvas, hpX, hpY, utilRadius, hpFill, skillRim, "HP", "H");
        drawRunicButton(canvas, invX, invY, utilRadius, invFill, skillRim, "INV", "I");
    }

    private void drawRunicButton(Canvas canvas, float cx, float cy, float r, Paint fill, Paint rim, String label, String keyHint) {
        canvas.drawCircle(cx, cy, r, fill);
        canvas.drawCircle(cx, cy, r, rim);
        canvas.drawCircle(cx, cy, r * 0.84f, stickInnerRim);
        canvas.drawText(label, cx, cy + 5, textPaint);
        canvas.drawText(keyHint, cx, cy + 26, subTextPaint);
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        int action = event.getActionMasked();
        int index = event.getActionIndex();
        int pointerId = event.getPointerId(index);
        float x = event.getX(index);
        float y = event.getY(index);

        switch (action) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN:
                if (dist(x, y, stickCenterX, stickCenterY) <= stickRadius * 1.5f && stickPointerId == -1) {
                    stickPointerId = pointerId;
                    updateStick(x, y, true);
                    return true;
                }
                if (handleButton(x, y, true)) return true;
                break;

            case MotionEvent.ACTION_MOVE:
                for (int i = 0; i < event.getPointerCount(); i++) {
                    if (event.getPointerId(i) == stickPointerId) {
                        updateStick(event.getX(i), event.getY(i), true);
                        return true;
                    }
                }
                break;

            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP:
                if (pointerId == stickPointerId) {
                    stickPointerId = -1;
                    knobX = stickCenterX;
                    knobY = stickCenterY;
                    SDLActivity.onNativeMouse(2, MotionEvent.ACTION_UP, screenW / 2f, screenH / 2f, false);
                    invalidate();
                    return true;
                }
                if (handleButton(x, y, false)) return true;
                break;
        }
        return super.onTouchEvent(event);
    }

    private void updateStick(float x, float y, boolean walking) {
        float dx = x - stickCenterX;
        float dy = y - stickCenterY;
        float distance = (float) Math.hypot(dx, dy);
        if (distance > stickRadius) {
            dx = (dx / distance) * stickRadius;
            dy = (dy / distance) * stickRadius;
        }
        knobX = stickCenterX + dx;
        knobY = stickCenterY + dy;

        float aimX = (screenW / 2f) + (dx / stickRadius) * (screenW * 0.25f);
        float aimY = (screenH / 2f) + (dy / stickRadius) * (screenH * 0.25f);
        SDLActivity.onNativeMouse(0, MotionEvent.ACTION_MOVE, aimX, aimY, false);
        if (walking && distance > 20) {
            SDLActivity.onNativeMouse(2, MotionEvent.ACTION_DOWN, aimX, aimY, false);
        }
        invalidate();
    }

    private boolean handleButton(float x, float y, boolean pressed) {
        if (dist(x, y, atkX, atkY) <= atkRadius * 1.15f) {
            int act = pressed ? MotionEvent.ACTION_DOWN : MotionEvent.ACTION_UP;
            SDLActivity.onNativeMouse(1, act, screenW / 2f, screenH / 2f, false);
            return true;
        }
        if (dist(x, y, jmpX, jmpY) <= skillRadius * 1.2f) { sendKey(KeyEvent.KEYCODE_SPACE, pressed); return true; }
        if (dist(x, y, s1x, s1y)   <= skillRadius * 1.2f) { sendKey(KeyEvent.KEYCODE_A, pressed); return true; }
        if (dist(x, y, s2x, s2y)   <= skillRadius * 1.2f) { sendKey(KeyEvent.KEYCODE_S, pressed); return true; }
        if (dist(x, y, s3x, s3y)   <= skillRadius * 1.2f) { sendKey(KeyEvent.KEYCODE_D, pressed); return true; }
        if (dist(x, y, hpX, hpY)   <= utilRadius * 1.25f) { sendKey(KeyEvent.KEYCODE_H, pressed); return true; }

