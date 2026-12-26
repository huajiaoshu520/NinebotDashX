package app.ninebot.dash;

import android.graphics.Color;

enum NitroPalette {
    PURPLE("purple", "紫", 0xad38ff),
    BLUE("blue", "蓝", 0x24acff),
    RED("red", "红", 0xf41944),
    GOLD("gold", "金", 0xffb62a),
    GREEN("green", "绿", 0x22e394),
    PINK("pink", "粉", 0xff54bc),
    SILVER("silver", "银", 0xc9d9eb),
    RGB("rgb", "RGB", 0xff41c9);

    private static final NitroPalette[] ALL = values();
    final String key, title;
    private final int rgb;

    NitroPalette(String key, String title, int rgb) {
        this.key = key;
        this.title = title;
        this.rgb = rgb;
    }

    static NitroPalette fromPreference(String value) {
        for (NitroPalette palette : ALL) if (palette.key.equals(value)) return palette;
        return PURPLE;
    }

    int colorAt(long elapsedMillis) {
        if (this != RGB) return rgb;
        float hue = ((Math.max(0, elapsedMillis) / 50) % 36) * 10f;
        return Color.HSVToColor(new float[]{hue, .77f, 1f}) & 0xffffff;
    }
}
