package com.parconerman10.opennox;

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
    private TextView watermarkText;
    private TextView hudToggleBtn;
    private TextView editHudBtn;
    private TextView keyboardBtn;
    private View hiddenKeyTarget;
    private boolean isHudVisible = false;
    private boolean isEditMode = false;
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
        if (!noxDir.exists()) {
            noxDir.mkdirs();
        }
        gameDataPath = noxDir.getAbsolutePath();

        try {
            Os.setenv("NOX_DATA_DIR", gameDataPath, true);
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    private void requestStoragePermissions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (!Environment.isExternalStorageManager()) {
                Toast.makeText(this, "I-allow ang file access para mabasa ang Download/noxrpg", Toast.LENGTH_LONG).show();
                try {
                    Intent intent = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION);
                    intent.setData(Uri.parse("package:" + getPackageName()));
                    startActivity(intent);
                } catch (Exception e) {
                    Intent intent = new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION);
                    startActivity(intent);
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(new String[]{
                        Manifest.permission.READ_EXTERNAL_STORAGE,
                        Manifest.permission.WRITE_EXTERNAL_STORAGE
                }, 101);
            }
        }
    }

    private void setupCustomOverlay() {
        FrameLayout root = (FrameLayout) mLayout;

        hiddenKeyTarget = new View(this) {
            @Override
            public boolean onCheckIsTextEditor() {
                return true;
            }

            @Override
            public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
                outAttrs.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD;
                outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_ACTION_DONE;
                return new BaseInputConnection(this, false) {
                    @Override
                    public boolean commitText(CharSequence text, int newCursorPosition) {
                        sendTextToSDL(text);
                        return true;
                    }

                    @Override
                    public boolean deleteSurroundingText(int beforeLength, int afterLength) {
                        for (int i = 0; i < beforeLength; i++) {
                            sendKeyToSDL(KeyEvent.KEYCODE_DEL);
                        }
                        return true;
                    }

                    @Override
                    public boolean sendKeyEvent(KeyEvent event) {
                        if (event.getAction() == KeyEvent.ACTION_DOWN) {
                            sendKeyToSDL(event.getKeyCode());
                        }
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
        root.addView(touchOverlay, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT));

        watermarkText = new TextView(this);
        watermarkText.setText("Nox Revive Mobile • parconerman10");
        watermarkText.setTextColor(Color.argb(190, 220, 220, 220));
        watermarkText.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        watermarkText.setTypeface(Typeface.DEFAULT_BOLD);
        watermarkText.setShadowLayer(4f, 1f, 1f, Color.BLACK);
        FrameLayout.LayoutParams wmParams = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        wmParams.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        wmParams.bottomMargin = 16;
        root.addView(watermarkText, wmParams);

        LinearLayout topBar = new LinearLayout(this);
        topBar.setOrientation(LinearLayout.HORIZONTAL);
        FrameLayout.LayoutParams topBarParams = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        topBarParams.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        topBarParams.topMargin = 10;

        hudToggleBtn = new TextView(this);
        hudToggleBtn.setText("SHOW CONTROLS");
        hudToggleBtn.setTextColor(Color.WHITE);
        hudToggleBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
        hudToggleBtn.setTypeface(Typeface.DEFAULT_BOLD);
        hudToggleBtn.setBackgroundColor(Color.argb(165, 20, 20, 20));
        hudToggleBtn.setPadding(22, 10, 22, 10);

        keyboardBtn = new TextView(this);
        keyboardBtn.setText("KEYBOARD");
        keyboardBtn.setTextColor(Color.CYAN);
        keyboardBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
        keyboardBtn.setTypeface(Typeface.DEFAULT_BOLD);
        keyboardBtn.setBackgroundColor(Color.argb(165, 15, 35, 45));
        keyboardBtn.setPadding(22, 10, 22, 10);

        editHudBtn = new TextView(this);
        editHudBtn.setText("EDIT POS");
        editHudBtn.setTextColor(Color.YELLOW);
        editHudBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
        editHudBtn.setTypeface(Typeface.DEFAULT_BOLD);
        editHudBtn.setBackgroundColor(Color.argb(165, 40, 30, 10));
        editHudBtn.setPadding(22, 10, 22, 10);
        editHudBtn.setVisibility(View.GONE);

        LinearLayout.LayoutParams itemMargin = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        itemMargin.leftMargin = 12;

        topBar.addView(hudToggleBtn);
        topBar.addView(keyboardBtn, itemMargin);
        topBar.addView(editHudBtn, itemMargin);
        root.addView(topBar, topBarParams);

        keyboardBtn.setOnClickListener(v -> openSoftKeyboard());

        hudToggleBtn.setOnClickListener(v -> {
            isHudVisible = !isHudVisible;
            touchOverlay.setHudVisible(isHudVisible);
            if (isHudVisible) {
                watermarkText.setVisibility(View.GONE);
                editHudBtn.setVisibility(View.VISIBLE);
                hudToggleBtn.setText("HIDE HUD");
            } else {
                isEditMode = false;
                touchOverlay.setEditMode(false);
                editHudBtn.setText("EDIT POS");
                editHudBtn.setVisibility(View.GONE);
                watermarkText.setVisibility(View.VISIBLE);
                hudToggleBtn.setText("SHOW CONTROLS");
            }
        });

        editHudBtn.setOnClickListener(v -> {
            isEditMode = !isEditMode;
            touchOverlay.setEditMode(isEditMode);
            if (isEditMode) {
                editHudBtn.setText("SAVE POS");
                Toast.makeText(this, "I-drag ang kahit anong button o analog para ilipat", Toast.LENGTH_SHORT).show();
            } else {
                editHudBtn.setText("EDIT POS");
                Toast.makeText(this, "Naka-save na ang pwesto ng controls!", Toast.LENGTH_SHORT).show();
            }
        });
    }

    private void openSoftKeyboard() {
        hiddenKeyTarget.requestFocus();
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null) {
            imm.showSoftInput(hiddenKeyTarget, InputMethodManager.SHOW_FORCED);
        }
    }

    private void sendKeyToSDL(int keyCode) {
        SDLActivity.onNativeKeyDown(keyCode);
        SDLActivity.onNativeKeyUp(keyCode);
    }

    private void sendTextToSDL(CharSequence text) {
        if (text == null) return;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c == '\n') {
