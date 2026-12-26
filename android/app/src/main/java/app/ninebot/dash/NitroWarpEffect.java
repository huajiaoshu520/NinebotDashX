// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Modified 2026-12-10 for the unofficial DashX derivative, adapting NinebotDash v1.7.0's Nitro overlay.
// Modified 2026-12-13 to support the strobe-only delay from NinebotDash 20a899f.

package app.ninebot.dash;

import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.graphics.Typeface;

final class NitroWarpEffect {
    private static final Typeface HEAVY = Typeface.create("sans-serif-black", Typeface.NORMAL);
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private LinearGradient leftAura, rightAura;
    private int paletteColor = -1, hot, label, shaded, background;
    private long onset = -1, endedAt = -1, strobeDelayMillis;

    void reset() {
        onset = endedAt = -1;
    }

    void draw(Canvas canvas, Ride ride, LivePowerDisplay power, long now, long releaseStart,
              long strobeDelayMillis, double strength, int rgb) {
        boolean strobeOnly = strobeDelayMillis == Dashboard.NOS_STROBE_ONLY_MILLIS;
        boolean started = releaseStart >= 0 && (onset != releaseStart || this.strobeDelayMillis != strobeDelayMillis);
        if (releaseStart >= 0) {
            onset = releaseStart;
            endedAt = -1;
            this.strobeDelayMillis = strobeDelayMillis;
        } else if (onset < 0) {
            return;
        } else if (strobeOnly != (this.strobeDelayMillis == Dashboard.NOS_STROBE_ONLY_MILLIS)) {
            reset();
            return;
        } else if (endedAt < 0) {
            endedAt = now;
        }
        double fade = endedAt < 0 ? 1 : Math.max(0, 1 - (now - endedAt) / 500.0);
        if (fade <= 0) {
            reset();
            return;
        }
        double elapsed = Math.max(0, ((endedAt < 0 ? now : endedAt) - onset) / 1000.0);
        if (releaseStart >= 0 && paletteColor != rgb) {
            paletteColor = rgb;
            hot = mix(rgb, 0xffffff, .8);
            label = mix(rgb, 0xffffff, .55);
            shaded = mix(rgb, 0, .18);
            background = mix(0x07070c, rgb, .08);
            leftAura = new LinearGradient(0, 0, 48, 0, color(rgb, 1), rgb, Shader.TileMode.CLAMP);
            rightAura = new LinearGradient(848, 0, 800, 0, color(rgb, 1), rgb, Shader.TileMode.CLAMP);
        }
        if (strobeOnly) {
            double pulse = started ? 1 : strobePulse(Math.max(0, (now - onset) / 1000.0), 2.0);
            drawRails(canvas, pulse * strength * fade);
            return;
        }
        double strobeDelay = this.strobeDelayMillis / 1000.0;
        double warpElapsed = elapsed - strobeDelay;
        boolean immediate = strobeDelay == 0;
        double steadyRails = immediate ? 1 : smooth(warpElapsed / .28);
        double shuttle = immediate ? 1 : smooth(warpElapsed / .20);
        double takeover = immediate ? 1 : smooth(warpElapsed / .72);
        double backdrop = smooth(takeover / .64) * fade;
        if (backdrop > 0) rect(canvas, 0, 0, 848, 480, background, backdrop);
        double pulse = steadyRails < 1 ? strobePulse(elapsed, strobeDelay) : 0;
        double rails = ((1 - steadyRails) * pulse + steadyRails * .72) * strength * fade;
        drawRails(canvas, rails);
        double streaks = Math.min(1, shuttle * strength * fade);
        if (streaks > .01) drawShuttle(canvas, elapsed, streaks);
        double hud = smooth((takeover - .52) / .48);
        if (hud > .01) {
            double opacity = hud * fade;
            float zoom = (float) (.86 + .14 * hud);
            text(canvas, "NOS", 77, 25 * zoom, label, opacity);
            text(canvas, Ride.fmt("%.0f", Math.max(0, ride.speed)), 110, 148 * zoom, 0xffffff, opacity);
            text(canvas, "km/h", 288, 20 * zoom, label, opacity);
            String value = Double.isFinite(ride.power) ? power.integerValue(ride.power) + " " + power.getUnit()
                : Ride.fmt("%+.2f G", ride.g);
            text(canvas, value, 326, 35 * zoom, 0xffffff, opacity);
            Integer remaining = ride.nosPercent(now);
            if (remaining != null) text(canvas, remaining + "%", 389, 22 * zoom, label, opacity);
        }
    }

    private void drawRails(Canvas canvas, double strength) {
        if (strength <= .01) return;
        double opacity = Math.min(1, strength);
        drawRail(canvas, 0, leftAura, opacity);
        drawRail(canvas, 841, rightAura, opacity);
    }

    private void drawShuttle(Canvas canvas, double elapsed, double mix) {
        double travel = elapsed * 3.4 + .22 * (1 - Math.exp(-elapsed / .22));
        double stretch = 848.0 / 480 * .84;
        paint.setStrokeCap(Paint.Cap.ROUND);
        for (int index = 0; index < 96; index++) {
            double angle = (index + (hash(index, 19) - .5) * .72) / 96 * 2 * Math.PI;
            double phase = (hash(index, 47) + travel * (.66 + .68 * hash(index, 31))) % 1;
            double radius = 480 * .27 * Math.exp(phase * 1.42);
            double length = (20 + 136 * phase * phase) * (.45 + .55 * mix);
            double dx = Math.cos(angle) * stretch, dy = Math.sin(angle) * .96;
            double opacity = Math.min(1, Math.min(phase / .15, (1 - phase) / .10)) * (.38 + .62 * phase) * mix;
            if (opacity <= .02) continue;
            float x1 = (float) (424 + dx * radius), y1 = (float) (220.8 + dy * radius);
            float x2 = (float) (424 + dx * (radius + length)), y2 = (float) (220.8 + dy * (radius + length));
            int variant = index % 3;
            int color = variant == 0 ? paletteColor : variant == 1 ? label : shaded;
            if (variant == 0) {
                paint.setStrokeWidth((float) (2.8 + 2.6 * phase));
                paint.setColor(color(color, opacity * .66));
                canvas.drawLine(x1, y1, x2, y2, paint);
            }
            paint.setStrokeWidth((float) (1.5 + 1.4 * phase));
            paint.setColor(color(variant == 0 ? hot : color, opacity * .9));
            canvas.drawLine(x1, y1, x2, y2, paint);
        }
    }

    private void drawRail(Canvas canvas, int x, LinearGradient aura, double mix) {
        paint.setShader(aura);
        paint.setAlpha((int) Math.round(168 * mix));
        canvas.drawRect(x == 0 ? 0 : 800, 0, x == 0 ? 48 : 848, 480, paint);
        paint.setShader(null);
        rect(canvas, x, 0, x + 7, 480, paletteColor, mix);
        rect(canvas, x + 1.75f, 0, x + 5.25f, 480, hot, .54 * mix);
    }

    private void text(Canvas canvas, String value, float top, float size, int rgb, double opacity) {
        paint.setColor(color(rgb, opacity));
        paint.setTypeface(HEAVY);
        paint.setTextSize(size);
        paint.setTextAlign(Paint.Align.CENTER);
        canvas.drawText(value, 424, top - paint.ascent(), paint);
    }

    private void rect(Canvas canvas, float left, float top, float right, float bottom, int rgb, double opacity) {
        paint.setColor(color(rgb, opacity));
        canvas.drawRect(left, top, right, bottom, paint);
    }

    private static int color(int rgb, double opacity) {
        return ((int) Math.round(255 * Math.min(1, Math.max(0, opacity))) << 24) | rgb;
    }

    private static int mix(int start, int end, double fraction) {
        int red = mixChannel(start >> 16 & 255, end >> 16 & 255, fraction);
        int green = mixChannel(start >> 8 & 255, end >> 8 & 255, fraction);
        int blue = mixChannel(start & 255, end & 255, fraction);
        return red << 16 | green << 8 | blue;
    }

    private static int mixChannel(int start, int end, double fraction) {
        return (int) Math.round(start + (end - start) * fraction);
    }

    private static double smooth(double value) {
        double x = Math.min(1, Math.max(0, value));
        return x * x * (3 - 2 * x);
    }

    private static double strobePulse(double elapsed, double delay) {
        double preElapsed = Math.min(elapsed, delay);
        double turns = .06 + preElapsed * (3.6 + .6 * preElapsed / delay) + 4.8 * (elapsed - preElapsed);
        double phase = turns % 1;
        double rise = Math.min(1, phase / .04);
        double fall = Math.max(0, Math.min(1, (.46 - phase) / .07));
        return rise * fall;
    }

    private static double hash(int index, int salt) {
        int x = index * 374761393 + salt * 668265263;
        x = (x ^ (x >>> 13)) * 1274126177;
        return ((x ^ (x >>> 16)) & 0xffff) / 65536.0;
    }
}
