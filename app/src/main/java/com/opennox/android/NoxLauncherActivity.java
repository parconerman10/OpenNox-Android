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
    private TextView mode1TouchBtn;
    private TextView mode2ControlsBtn;
    private TextView editHudBtn;
    private TextView keyboardBtn;
    private View hiddenKeyTarget;
    private boolean isControlsMode = false;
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
        watermarkText.setText("NOX REVIVE MOBILE");
        watermarkText.setTextColor(Color.argb(235, 255, 225, 130));
        watermarkText.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        watermarkText.setTypeface(Typeface.DEFAULT_BOLD);
        watermarkText.setShadowLayer(6f, 2f, 2f, Color.BLACK);
        FrameLayout.LayoutParams wmParams = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        wmParams.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        wmParams.bottomMargin = 14;
        root.addView(watermarkText, wmParams);

        LinearLayout topBar = new LinearLayout(this);
        topBar.setOrientation(LinearLayout.HORIZONTAL);
        FrameLayout.LayoutParams topBarParams = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        topBarParams.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        topBarParams.topMargin = 10;

        mode1TouchBtn = new TextView(this);
        mode1TouchBtn.setText(" 1 ");
        mode1TouchBtn.setTextColor(Color.BLACK);
        mode1TouchBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        mode1TouchBtn.setTypeface(Typeface.DEFAULT_BOLD);
        mode1TouchBtn.setBackgroundColor(Color.argb(220, 255, 215, 80));
        mode1TouchBtn.setPadding(24, 10, 24, 10);

        mode2ControlsBtn = new TextView(this);
        mode2ControlsBtn.setText(" 2 ");
        mode2ControlsBtn.setTextColor(Color.WHITE);
        mode2ControlsBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        mode2ControlsBtn.setTypeface(Typeface.DEFAULT_BOLD);
        mode2ControlsBtn.setBackgroundColor(Color.argb(170, 25, 25, 25));
        mode2ControlsBtn.setPadding(24, 10, 24, 10);

        editHudBtn = new TextView(this);
        editHudBtn.setText("EDIT");
        editHudBtn.setTextColor(Color.YELLOW);
        editHudBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        editHudBtn.setTypeface(Typeface.DEFAULT_BOLD);
        editHudBtn.setBackgroundColor(Color.argb(175, 45, 35, 10));
        editHudBtn.setPadding(22, 10, 22, 10);
        editHudBtn.setVisibility(View.GONE);

        keyboardBtn = new TextView(this);
        keyboardBtn.setText("ABC");
        keyboardBtn.setTextColor(Color.CYAN);
        keyboardBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        keyboardBtn.setTypeface(Typeface.DEFAULT_BOLD);
        keyboardBtn.setBackgroundColor(Color.argb(175, 15, 35, 45));
        keyboardBtn.setPadding(22, 10, 22, 10);

        LinearLayout.LayoutParams itemMargin = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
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
            if (isEditMode) {
                editHudBtn.setText("SAVE");
                Toast.makeText(this, "I-drag ang button o analog para ilipat", Toast.LENGTH_SHORT).show();
            } else {
                editHudBtn.setText("EDIT");
                Toast.makeText(this, "Naka-save na ang controls!", Toast.LENGTH_SHORT).show();
            }
        });
    }

    private void switchMode(boolean controlsMode) {
        isControlsMode = controlsMode;
        touchOverlay.setHudVisible(isControlsMode);
        if (isControlsMode) {
            mode1TouchBtn.setTextColor(Color.WHITE);
            mode1TouchBtn.setBackgroundColor(Color.argb(170, 25, 25, 25));
            mode2ControlsBtn.setTextColor(Color.BLACK);
            mode2ControlsBtn.setBackgroundColor(Color.argb(220, 255, 215, 80));
            editHudBtn.setVisibility(View.VISIBLE);
            watermarkText.setVisibility(View.GONE);
        } else {
            isEditMode = false;
            touchOverlay.setEditMode(false);
            editHudBtn.setText("EDIT");
            editHudBtn.setVisibility(View.GONE);
