package com.opennox.android;

import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.Settings;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.Toast;
import org.libsdl.app.SDLActivity;
import java.io.File;

public class NoxLauncherActivity extends SDLActivity {
    private static final String NOX_DIR = "/sdcard/Nox";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        if (!hasStoragePermission()) {
            requestStoragePermission();
        }
        File gameDir = new File(NOX_DIR);
        if (!gameDir.exists()) {
            Toast.makeText(this, "Ilagay ang Nox game files sa /sdcard/Nox/", Toast.LENGTH_LONG).show();
        }
        super.onCreate(savedInstanceState);

        TouchOverlayView overlay = new TouchOverlayView(this);
        addContentView(overlay, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
        ));
    }

    @Override
    protected String[] getLibraries() {
        return new String[]{
            "SDL2",
            "openal",
            "opennox"
        };
    }

    private boolean hasStoragePermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return Environment.isExternalStorageManager();
        }
        return true;
    }

    private void requestStoragePermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                Intent intent = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION);
                intent.setData(Uri.parse("package:" + getPackageName()));
                startActivity(intent);
            } catch (Exception e) {
                Intent intent = new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION);
                startActivity(intent);
            }
        }
    }
}

