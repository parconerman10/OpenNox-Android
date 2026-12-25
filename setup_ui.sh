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

cat << 'EOF' > app/src/main/res/values/strings.xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">NOX REVIVE MOBILE</string>
</resources>
EOF

python3 - << 'PY'
import re
p = "app/src/main/AndroidManifest.xml"
s = open(p).read()
s = re.sub(r'android:label="[^"]*"', 'android:label="NOX REVIVE MOBILE"', s)
if "android:icon=" not in s:
  s = s.replace("<application", '<application android:icon="@mipmap/ic_launcher" android:roundIcon="@mipmap/ic_launcher_round"', 1)
else:
  s = re.sub(r'android:icon="[^"]*"', 'android:icon="@mipmap/ic_launcher"', s)
  s = re.sub(r'android:roundIcon="[^"]*"', 'android:roundIcon="@mipmap/ic_launcher_round"', s)
open(p, "w").write(s)
PY

mkdir -p app/src/main/java/com/opennox/android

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
                Toast.makeText(this, "I-allow ang file access para mabasa ang Download/noxrpg", Toast.LENGTH_LONG).show();
                try {
                    Intent intent = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION);
                    intent.setData(Uri.parse("package:" + getPackageName()));
                    startActivity(intent);
                } catch (Exception e) {
                    startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(new String[]{Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE}, 101);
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
            Toast.makeText(this, isEditMode ? "I-drag ang button o analog" : "Naka-save na!", Toast.LENGTH_SHORT).show();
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
            mode1TouchBtn.setTextColor(Color.BLACK);
            mode1TouchBtn.setBackgroundColor(Color.argb(220, 255, 215, 80));
            mode2ControlsBtn.setTextColor(Color.WHITE);
