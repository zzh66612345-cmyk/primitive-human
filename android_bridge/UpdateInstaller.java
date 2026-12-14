package com.zzh66612345.primitivehuman;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.IntentFilter;
import android.content.pm.PackageInstaller;
import android.util.Log;
import android.widget.Toast;
import java.io.FileInputStream;
import java.io.OutputStream;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import java.io.File;
import java.security.MessageDigest;
import java.util.Arrays;

public final class UpdateInstaller {
    private static final String PACKAGE = "com.zzh66612345.primitivehuman";
    private static final String CERT_SHA256 =
        "90f33b2422246322aff9c00e444064b098d6065935690afec210ae65968e400e";

    private static volatile boolean installing = false;

    private UpdateInstaller() {}

    public static String verifyApk(Activity activity, String path, int expectedCode) {
        if (activity == null || !PACKAGE.equals(activity.getPackageName())) {
            return "安卓安装环境不可用。";
        }
        try {
            File apk = privateApk(activity, path);
            PackageManager pm = activity.getPackageManager();
            int flags = Build.VERSION.SDK_INT >= 28
                ? PackageManager.GET_SIGNING_CERTIFICATES : PackageManager.GET_SIGNATURES;
            PackageInfo archive = pm.getPackageArchiveInfo(apk.getPath(), flags);
            PackageInfo installed = pm.getPackageInfo(PACKAGE, flags);
            if (archive == null || !PACKAGE.equals(archive.packageName)
                    || code(archive) != expectedCode || code(archive) <= code(installed)) {
                return "APK 包名或版本号与当前安装不兼容。";
            }
            byte[] nextSigner = signer(archive);
            byte[] currentSigner = signer(installed);
            if (nextSigner == null || !Arrays.equals(currentSigner, nextSigner)
                    || !CERT_SHA256.equals(hex(MessageDigest.getInstance("SHA-256").digest(nextSigner)))) {
                return "APK 签名与当前发行证书不匹配。";
            }
            return "";
        } catch (Exception error) {
            return "安卓无法读取或验证此 APK。";
        }
    }

    public static String openInstaller(Activity activity, String path, int expectedCode) {
        String result = verifyApk(activity, path, expectedCode);
        if (!result.isEmpty()) {
            return result;
        }
        try {
            PackageManager pm = activity.getPackageManager();
            if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
                Intent permission = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:" + PACKAGE));
                activity.startActivity(permission);
                return "请允许此应用安装更新，返回后再次打开安装界面。";
            }
            if (Build.VERSION.SDK_INT >= 31) {
                return requestSession(activity, privateApk(activity, path));
            }
            Class<?> provider = Class.forName("androidx.core.content.FileProvider");
            Uri uri = (Uri) provider.getMethod("getUriForFile", Context.class, String.class, File.class)
                .invoke(null, activity, PACKAGE + ".fileprovider", privateApk(activity, path));
            Intent install = new Intent(Intent.ACTION_VIEW);
            install.setDataAndType(uri, "application/vnd.android.package-archive");
            install.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            activity.startActivity(install);
            return "请在安卓系统界面确认安装，完成后重新打开游戏。";
        } catch (Exception error) {
            return "未能打开安卓安装界面。请确认此设备允许安装应用更新。";
        }
    }

    // System decides whether a confirmation is required. Never bypass that decision.
    private static synchronized String requestSession(Activity activity, File apk) {
        if (installing) return "安装请求已提交，请勿重复操作。";
        installing = true;
        final Context context = activity.getApplicationContext();
        new Thread(() -> {
            PackageInstaller installer = context.getPackageManager().getPackageInstaller();
            int sessionId = -1;
            BroadcastReceiver receiver = null;
            try {
                PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                params.setAppPackageName(PACKAGE);
                params.setSize(apk.length());
                params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
                sessionId = installer.createSession(params);
                final String action = PACKAGE + ".INSTALL_RESULT." + java.util.UUID.randomUUID();
                receiver = new BroadcastReceiver() {
                    @Override public void onReceive(Context ctx, Intent intent) {
                        if (!action.equals(intent.getAction())) return;
                        int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
                        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                            Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
                            if (confirm != null) {
                                try {
                                    activity.startActivity(confirm);
                                    return;
                                } catch (Exception error) {
                                    Log.w("PrimitiveUpdate", "System confirmation unavailable");
                                }
                            }
                        }
                        installing = false;
                        try { ctx.unregisterReceiver(this); } catch (Exception ignored) {}
                        notifyResult(activity, status == PackageInstaller.STATUS_SUCCESS
                            ? "安装已完成，请重新打开游戏。"
                            : "系统安装未完成（状态 " + status + "），可返回重试。");
                    }
                };
                IntentFilter filter = new IntentFilter(action);
                if (Build.VERSION.SDK_INT >= 33) {
                    context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED);
                } else {
                    context.registerReceiver(receiver, filter);
                }
                Intent callback = new Intent(action).setPackage(PACKAGE);
                PendingIntent pending = PendingIntent.getBroadcast(context, sessionId, callback,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_MUTABLE);
                try (PackageInstaller.Session session = installer.openSession(sessionId);
                     FileInputStream input = new FileInputStream(apk)) {
                    try (OutputStream output = session.openWrite("base.apk", 0, apk.length())) {
                        byte[] buffer = new byte[128 * 1024];
                        int count;
                        while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
                        session.fsync(output);
                    }
                    session.commit(pending.getIntentSender());
                }
            } catch (Exception error) {
                installing = false;
                if (sessionId != -1) {
                    try { installer.abandonSession(sessionId); } catch (Exception ignored) {}
                }
                if (receiver != null) {
                    try { context.unregisterReceiver(receiver); } catch (Exception ignored) {}
                }
                Log.w("PrimitiveUpdate", "Install session failed: " + error.getClass().getSimpleName());
                notifyResult(activity, "无法提交安卓安装请求，请检查系统安装权限后重试。");
            }
        }, "PrimitivePackageInstaller").start();
        return "已请求系统安装。若设备需要确认，请按系统提示操作。";
    }

    private static void notifyResult(Activity activity, String message) {
        activity.runOnUiThread(() -> Toast.makeText(activity, message, Toast.LENGTH_LONG).show());
    }

    private static File privateApk(Activity activity, String path) throws Exception {
        File apk = new File(path).getCanonicalFile();
        File directory = activity.getFilesDir().getCanonicalFile();
        if (!apk.getPath().startsWith(directory.getPath() + File.separator)
                || !"updates".equals(apk.getParentFile().getName()) || !apk.isFile() || !apk.getName().endsWith(".apk")) {
            throw new IllegalArgumentException("APK must be in private update storage");
        }
        return apk;
    }

    private static long code(PackageInfo info) {
        return Build.VERSION.SDK_INT >= 28 ? info.getLongVersionCode() : info.versionCode;
    }

    private static byte[] signer(PackageInfo info) {
        Signature[] signatures = Build.VERSION.SDK_INT >= 28
            ? (info.signingInfo == null ? null : info.signingInfo.getApkContentsSigners())
            : info.signatures;
        return signatures != null && signatures.length == 1 ? signatures[0].toByteArray() : null;
    }

    private static String hex(byte[] bytes) {
        StringBuilder value = new StringBuilder(bytes.length * 2);
        for (byte part : bytes) {
            value.append(Character.forDigit((part & 0xff) >> 4, 16));
            value.append(Character.forDigit(part & 0x0f, 16));
        }
        return value.toString();
    }
}
