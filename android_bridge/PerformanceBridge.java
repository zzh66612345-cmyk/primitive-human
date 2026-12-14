package com.zzh66612345.primitivehuman;

import android.app.Activity;
import android.content.Context;
import android.os.Build;
import android.os.Debug;
import android.os.PowerManager;
import android.view.Window;
import android.view.WindowManager;

public final class PerformanceBridge {
    private PerformanceBridge() {}

    public static int thermalStatus(Activity activity) {
        if (activity == null || Build.VERSION.SDK_INT < 29) return -1;
        try {
            PowerManager manager = (PowerManager) activity.getSystemService(Context.POWER_SERVICE);
            return manager == null ? -1 : manager.getCurrentThermalStatus();
        } catch (RuntimeException unavailable) {
            return -1;
        }
    }

    public static int processPssKiB() {
        long size = Debug.getPss();
        return size > 0 && size <= Integer.MAX_VALUE ? (int) size : -1;
    }

    public static void requestRefreshRate(Activity activity, int cap) {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            Window window = activity.getWindow();
            if (window == null || activity.isFinishing()) return;
            WindowManager.LayoutParams params = window.getAttributes();
            float closest = 0;
            android.view.Display display = window.getDecorView().getDisplay();
            if (display == null) return;
            for (android.view.Display.Mode mode : display.getSupportedModes()) {
                float rate = mode.getRefreshRate();
                if (rate > closest && rate <= cap + 1.0f) closest = rate;
            }
            if (Math.abs(params.preferredRefreshRate - closest) >= 0.1f) {
                params.preferredRefreshRate = closest;
                window.setAttributes(params);
            }
        });
    }
}
