package app.ninebot.dash;

import android.content.res.AssetManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import java.io.IOException;
import java.io.InputStream;

final class EVACockpit {
    private static final int GOLD = 0xffffcf75;
    private static final int RED = 0xffff492e;
    private static final int GREEN = 0xff72ffa5;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Bitmap cruising;
    private final Bitmap boosting;
    private final RectF bounds = new RectF(0, 0, 848, 480);

    EVACockpit(AssetManager assets) throws IOException {
        try (InputStream normal = assets.open("eva/cruising.jpg");
             InputStream nitro = assets.open("eva/boosting.jpg")) {
            cruising = BitmapFactory.decodeStream(normal);
            boosting = BitmapFactory.decodeStream(nitro);
        }
        paint.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
    }

    void draw(Canvas canvas, Ride ride, boolean nitro) {
        canvas.drawColor(0xff0b0910);
        canvas.drawBitmap(nitro ? boosting : cruising, null, bounds, paint);
        canvas.drawColor(0x48000000);
        float cx = 425, cy = 191;
        hexagon(canvas, cx, cy, 74, 0xd9181217, GOLD);
        hexagon(canvas, cx, cy, 64, 0xef110c12, RED);
        text(canvas, "EVA-02", cx, 104, 21, GOLD);
        text(canvas, ride.field("speed"), cx, 213, 61, 0xffffffff);
        text(canvas, "KM/H", cx, 246, 19, GOLD);
        if (nitro) {
            card(canvas, 293, 282, 557, 300, RED);
            paint.setColor(GOLD);
            float fraction = (float) Math.max(0, Math.min(1, ride.speed / Math.max(1, ride.limit)));
            canvas.drawRoundRect(295, 284, 295 + 260 * fraction, 298, 6, 6, paint);
            return;
        }
        card(canvas, 30, 53, 221, 94, RED);
        text(canvas, "EVA-02  /  " + ride.field("time"), 125, 79, 16, GOLD);
        card(canvas, 317, 302, 607, 360, RED);
        text(canvas, "同步功率", 367, 326, 15, GOLD);
        text(canvas, ride.field("wattsUnit"), 506, 339, 26, 0xffffffff);
        metric(canvas, 317, 416, "本次里程", ride.field("trip1") + " km");
        metric(canvas, 421, 508, "本次极速", ride.field("peakInt") + " km/h");
        metric(canvas, 513, 607, "平均车速", ride.field("meanInt") + " km/h");
        card(canvas, 619, 284, 828, 435, RED);
        text(canvas, "电量", 724, 311, 16, GOLD);
        text(canvas, ride.field("batteryPct"), 724, 365, 45, GREEN);
        text(canvas, "续航  " + ride.field("range"), 724, 411, 19, 0xffffffff);
        Ride.TireReadings tires = ride.tires;
        if (tires != null && tires.hasSample()) {
            card(canvas, 317, 442, 607, 469, GOLD);
            text(canvas, "F " + tires.frontPressureText + " bar   R " + tires.rearPressureText + " bar",
                    462, 461, 15, 0xffffffff);
        }
    }

    private void metric(Canvas canvas, float left, float right, String label, String value) {
        card(canvas, left, 366, right, 435, RED);
        float center = (left + right) / 2;
        text(canvas, label, center, 388, 14, GOLD);
        text(canvas, value, center, 420, 17, 0xffffffff);
    }

    private void card(Canvas canvas, float l, float t, float r, float b, int edge) {
        paint.setColor(0xe5161219);
        canvas.drawRoundRect(l, t, r, b, 8, 8, paint);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(2);
        paint.setColor(edge);
        canvas.drawRoundRect(l, t, r, b, 8, 8, paint);
        paint.setStyle(Paint.Style.FILL);
    }

    private void hexagon(Canvas canvas, float x, float y, float radius, int fill, int edge) {
        Path path = new Path();
        for (int i = 0; i < 6; i++) {
            double angle = Math.PI * (i / 3.0 - .5);
            float px = x + radius * (float) Math.cos(angle);
            float py = y + radius * (float) Math.sin(angle);
            if (i == 0) path.moveTo(px, py); else path.lineTo(px, py);
        }
        path.close();
        paint.setColor(fill);
        canvas.drawPath(path, paint);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(2);
        paint.setColor(edge);
        canvas.drawPath(path, paint);
        paint.setStyle(Paint.Style.FILL);
    }

    private void text(Canvas canvas, String text, float center, float baseline, float size, int color) {
        paint.setTextAlign(Paint.Align.CENTER);
        paint.setTextSize(size);
        paint.setColor(color);
        canvas.drawText(text, center, baseline, paint);
    }
}
