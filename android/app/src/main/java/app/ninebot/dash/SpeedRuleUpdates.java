package app.ninebot.dash;

import android.content.SharedPreferences;
import android.widget.Button;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;

final class SpeedRuleUpdates {
    private static final String KEY = "dashboard.speedRules.v1";
    private static final String ENDPOINT =
            "https://raw.githubusercontent.com/huajiaoshu520/NinebotDashX/main/speed-rules/v1/index.json";

    private final int revision;
    private final long wheelMillis;
    private final double zeroThreshold;

    private SpeedRuleUpdates(String value) throws Exception {
        if (value.length() > 4096) throw new IllegalArgumentException("测速规则过大");
        JSONObject rules = new JSONObject(value);
        revision = rules.getInt("revision");
        double lifetime = rules.getDouble("hybridWheelLifetimeSeconds");
        zeroThreshold = rules.getDouble("gpsZeroThresholdKph");
        if (rules.getInt("schema") != 1 || revision < 1
                || !(lifetime >= 0.5 && lifetime <= 6)
                || !(zeroThreshold >= 0 && zeroThreshold <= 3)) {
            throw new IllegalArgumentException("无效测速规则");
        }
        wheelMillis = Math.round(lifetime * 1000);
    }

    private void apply() {
        Ride.hybridWheelLifetimeMillis = wheelMillis;
        Ride.gpsZeroThresholdKph = zeroThreshold;
        Ride.speedRuleRevision = revision;
    }

    static void restore(SharedPreferences prefs) {
        String saved = prefs.getString(KEY, null);
        if (saved == null) return;
        try {
            SpeedRuleUpdates rules = new SpeedRuleUpdates(saved);
            if (rules.revision > Ride.speedRuleRevision) rules.apply();
        } catch (Exception ignored) {
            // Keep the bundled or previously applied rules.
        }
    }

    static void check(MainActivity activity, SharedPreferences prefs, Button button) {
        button.setEnabled(false);
        new Thread(() -> {
            try {
                String body = download();
                SpeedRuleUpdates rules = new SpeedRuleUpdates(body);
                activity.runOnUiThread(() -> {
                    if (rules.revision > Ride.speedRuleRevision) {
                        prefs.edit().putString(KEY, body).apply();
                        rules.apply();
                        activity.toast("已应用新版测速规则");
                    } else {
                        activity.toast("测速规则已是最新");
                    }
                    button.setEnabled(true);
                });
            } catch (Exception error) {
                activity.runOnUiThread(() -> {
                    activity.toast("测速规则更新失败，继续使用当前规则。");
                    button.setEnabled(true);
                });
            }
        }, "speed-rule-update").start();
    }

    private static String download() throws Exception {
        HttpURLConnection connection = (HttpURLConnection) new URL(ENDPOINT).openConnection();
        connection.setConnectTimeout(10000);
        connection.setReadTimeout(10000);
        connection.setUseCaches(false);
        try {
            if (connection.getResponseCode() != 200) throw new IllegalStateException("测速规则不可用");
            try (InputStream source = connection.getInputStream();
                 ByteArrayOutputStream bytes = new ByteArrayOutputStream()) {
                byte[] buffer = new byte[1024];
                int count;
                while ((count = source.read(buffer)) != -1) {
                    if (bytes.size() + count > 4096) throw new IllegalArgumentException("测速规则过大");
                    bytes.write(buffer, 0, count);
                }
                return new String(bytes.toByteArray(), StandardCharsets.UTF_8);
            }
        } finally {
            connection.disconnect();
        }
    }
}
