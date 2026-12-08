package app.ninebot.dash;

import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.Shader;

// Adapted from NinebotDash FireflyTheme.swift (zyfzsi, 2de45ec), 2026-12-08.
// SPDX-License-Identifier: GPL-3.0-only
final class FireflyScene {
    private static final int MINT = 0x56ecbb, WARM = 0xffb368;
    private static final DashPathEffect HEX_DASH = new DashPathEffect(new float[]{14, 10}, 0);
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private long lastFrame = -1;
    private double time = 1.2, wing = 0.8, flight = 95;
    double energy, wind;

    void update(long now, double speed, double power) {
        double target = unit(Math.max(speed * 0.85, power * 1.05));
        double targetWind = unit(speed * 0.92 + power * 0.25);
        double dt = lastFrame < 0 ? 2 : (now - lastFrame) / 1000.0;
        if (dt == 0) return;
        lastFrame = now;
        if (dt < 0 || dt >= 2) {
            energy = target;
            wind = targetWind;
            return;
        }
        energy += (target - energy) * (1 - Math.exp(-dt / (target >= energy ? 0.16 : 0.34)));
        wind += (targetWind - wind) * (1 - Math.exp(-dt / 0.24));
        time += dt;
        wing += dt * (1.15 + 0.55 * energy);
        flight += dt * (16 + 24 * energy);
    }

    void backdrop(Canvas canvas) {
        float radius = (float)(128 + 6 * energy);
        Path hex = new Path();
        for (int index = 0; index < 6; index++) {
            double phase = Math.toRadians(time * 3.5 + index * 60);
            float x = 468 + radius * (float)Math.cos(phase);
            float y = 248 + radius * (float)Math.sin(phase);
            if (index == 0) hex.moveTo(x, y); else hex.lineTo(x, y);
        }
        hex.close();
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeCap(Paint.Cap.ROUND);
        paint.setStrokeWidth(1.8f);
        paint.setColor(alpha(MINT, 0.14 + 0.16 * energy));
        paint.setPathEffect(HEX_DASH);
        canvas.drawPath(hex, paint);
        paint.setPathEffect(null);
        float outer = radius + 14;
        canvas.drawArc(468 - outer, 248 - outer, 468 + outer, 248 + outer, 205, 130, false, paint);

        if (energy < 0.08) return;
        for (int index = 0; index < 3; index++) {
            float offset = index * 28;
            double phase = wing + index * 1.1;
            Path ribbon = new Path();
            ribbon.moveTo(342 + offset * 0.7f, 408);
            ribbon.quadTo((float)(410 + Math.sin(wing * 0.9) * 10 + Math.sin(phase) * 12),
                    290 - offset * 0.5f, 568 - offset * 0.5f, (float)(148 + offset * 0.9 + Math.cos(phase) * 8));
            paint.setColor(alpha(index == 2 ? WARM : MINT, (0.07 + 0.18 * energy) * (1 - index * 0.18)));
            paint.setStrokeWidth((float)(8 + 6 * energy - index * 2));
            canvas.drawPath(ribbon, paint);
        }
    }

    void visor(Canvas canvas) {
        float radius = (float)(12 + 29 * energy);
        int center = alpha(0xcfff9e, (0.20 + 0.52 * energy) * (0.90 + 0.10 * Math.sin(wing)));
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(0xffffffff);
        paint.setShader(new RadialGradient(448, 142, radius, center, 0x00cfff9e, Shader.TileMode.CLAMP));
        canvas.drawCircle(448, 142, radius, paint);
        paint.setShader(null);
    }

    void foreground(Canvas canvas, double speed) {
        paint.setStyle(Paint.Style.FILL);
        for (int index = 0; index < 8; index++) {
            double seed = seed(index, 103);
            double rate = 0.72 + 0.56 * seed(index, 149);
            double travel = (seed(index, 131) * 448 + flight * rate) % 448;
            float y = (float)(456 - travel);
            float x = (float)(290 + seed * 480 + Math.sin(time * 1.15 + seed * 10) * 16 - wind * travel / 28);
            double face = Math.hypot((x - 470) / 56.0, (y - 236) / 62.0);
            double opacity = unit(Math.min(Math.min(travel / 42, (y - 6) / 42), (face - 0.92) * 3));
            float length = (float)(10 + 10 * seed(index, 163) + 5 * energy);
            Path feather = new Path();
            feather.moveTo(-length / 2, 0);
            feather.quadTo(0, length * 0.27f, length / 2, 0);
            feather.quadTo(0, -length * 0.27f, -length / 2, 0);
            paint.setColor(alpha(index % 3 == 0 ? WARM : MINT, opacity * (0.16 + 0.42 * energy)));
            canvas.save();
            canvas.translate(x, y);
            canvas.rotate((float)Math.toDegrees(-0.75 + Math.sin(time * 1.4 + index) * 0.25));
            canvas.drawPath(feather, paint);
            canvas.restore();
        }
        double flare = unit(Math.max((energy - 0.72) / 0.28, (speed - 0.84) / 0.08));
        if (flare <= 0) return;
        int color = alpha(speed > 0.9 ? 0xff3c58 : WARM, flare * (0.23 + 0.07 * Math.sin(time * 7.23)));
        wash(canvas, 0, 0, 58, 480, 0, 0, 58, 0, color);
        wash(canvas, 790, 0, 848, 480, 848, 0, 790, 0, color);
        wash(canvas, 0, 0, 848, 42, 0, 0, 0, 42, color);
        wash(canvas, 0, 434, 848, 480, 0, 480, 0, 434, color);
    }

    private void wash(Canvas canvas, float left, float top, float right, float bottom,
                      float x1, float y1, float x2, float y2, int color) {
        paint.setColor(0xffffffff);
        paint.setShader(new LinearGradient(x1, y1, x2, y2, color, color & 0xffffff, Shader.TileMode.CLAMP));
        canvas.drawRect(left, top, right, bottom, paint);
        paint.setShader(null);
    }

    private static int alpha(int color, double opacity) {
        return ((int)Math.round(unit(opacity) * 255) << 24) | color;
    }

    private static double unit(double value) {
        return Math.max(0, Math.min(1, value));
    }

    private static double seed(int index, int salt) {
        int value = index * 374_761_393 + salt * 668_265_263;
        value = (value ^ (value >>> 13)) * 1_274_126_177;
        return ((value ^ (value >>> 16)) & 0xffff) / 65536.0;
    }
}
