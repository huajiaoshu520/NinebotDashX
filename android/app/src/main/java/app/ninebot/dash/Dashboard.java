package app.ninebot.dash;

import android.content.*;
import android.content.res.AssetManager;
import android.graphics.*;
import android.net.Uri;
import android.os.Build;
import android.util.LruCache;
import com.zyfzsi.ninebotdash.renderer.AdaptiveTextContrast;
import com.zyfzsi.ninebotdash.renderer.DashScreenProfile;
import org.json.*;
import java.io.*;
import java.util.*;

final class Dashboard {
    static final String[] IDS = GeneratedDashboardThemeRegistry.ids;
    static final String[] NAMES = GeneratedDashboardThemeRegistry.names;
    static final String[] SUBTITLES = GeneratedDashboardThemeRegistry.subtitles;
    static final String EVA = "eva02";
    static volatile boolean evaSelected;
    static final String WARP_TUNNEL = "warpTunnel";
    static final int[] LIMITS={25,40,60,80,100,120};
    static final String USE_RIGHT_SPACE_KEY = "useRightSpace";
    static final String NOS_TRIGGER_KEY = "nosTriggerMode";
    static final String NOS_STYLE_KEY = "nosEffectStyle";
    static final String NOS_ENABLED_KEY = "nosVisualEnabled";
    static final String NOS_PALETTE_KEY = "nosPalette";
    static final String NOS_DELAY_KEY = "nosStrobeDelay";
    static final String NOS_COOLDOWN_KEY = "nosStationaryCooldown";
    static final String NOS_SENSITIVITY_KEY = "nosSensitivity";
    static final String DEFAULT_NOS_STYLE = "purpleWarp";
    static final int DEFAULT_NOS_DELAY_TENTHS = 20;
    static final int MAX_NOS_DELAY_TENTHS = 30;
    static final int NOS_STROBE_ONLY_TENTHS = 31;
    static final long NOS_STROBE_ONLY_MILLIS = 100L * NOS_STROBE_ONLY_TENTHS;
    static final String NOS_EFFECT_STRENGTH_KEY = "nosEffectStrength";
    static final int NOS_EFFECT_PERCENT_STEP = 10;
    static final int MAX_NOS_EFFECT_PERCENT = 200;

    static int nosEffectPercent(SharedPreferences prefs) {
        int percent = Math.max(0, Math.min(MAX_NOS_EFFECT_PERCENT, prefs.getInt(NOS_EFFECT_STRENGTH_KEY, 100)));
        return Math.round((float) percent / NOS_EFFECT_PERCENT_STEP) * NOS_EFFECT_PERCENT_STEP;
    }

    static int nosStrobeDelayTenths(SharedPreferences prefs) {
        int delay = prefs.getInt(NOS_DELAY_KEY, DEFAULT_NOS_DELAY_TENTHS);
        return delay == NOS_STROBE_ONLY_TENTHS ? delay : Math.max(0, Math.min(MAX_NOS_DELAY_TENTHS, delay));
    }

    static long nosStrobeDelayMillis(SharedPreferences prefs) {
        return 100L * nosStrobeDelayTenths(prefs);
    }

    static int builtInIndex(SharedPreferences prefs) {
        int index = prefs.getInt("theme", 3);
        return index >= 0 && index < IDS.length ? index : 3;
    }

    static ThemeStore.Installed selectedStoreTheme(Context context, SharedPreferences prefs) {
        String id = prefs.getString(ThemeStore.SELECTION, null);
        return id == null ? null : ThemeStore.get(context).find(id);
    }

    static String selectedId(Context context, SharedPreferences prefs) {
        if (evaSelected) return EVA;
        ThemeStore.Installed selected = selectedStoreTheme(context, prefs);
        return selected == null ? IDS[builtInIndex(prefs)] : ThemeStore.PREFIX + selected.getEntry().getId();
    }

    static boolean selectedUsesMap(Context context, SharedPreferences prefs) {
        if (evaSelected) return false;
        ThemeStore.Installed selected = selectedStoreTheme(context, prefs);
        return selected == null ? builtInIndex(prefs) == RideNavigation.THEME : selected.getTheme().getHasNavigation();
    }

    private static final Typeface TIRE_PRESSURE_FONT = Typeface.create("sans-serif-black", Typeface.NORMAL);
    private static final Typeface TIRE_TEMPERATURE_FONT = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
            ? Typeface.create(Typeface.DEFAULT, 800, false) : Typeface.DEFAULT_BOLD;
    private final NavigationHUD navHUD=new NavigationHUD();
    private String navigationTheme = "";
    private RideNavigation.Frame lastNavigationFrame;
    private final SyncedDashboardThemes syncedThemes=new SyncedDashboardThemes();
    private final DashboardNOS nos=new DashboardNOS();
    private EVACockpit evaCockpit;
    private final NitroWarpEffect nitroWarp = new NitroWarpEffect();
    private NitroSimulation nitroSimulation;
    private boolean factoryNitroSeen;
    private String lastTriggerMode = "";

    private final Context context;
    private final SharedPreferences prefs;
    private final AssetManager assets;
    private final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG);
    private final Paint wallpaperPaint=new Paint(Paint.ANTI_ALIAS_FLAG|Paint.FILTER_BITMAP_FLAG);
    private final Rect glyph=new Rect();
    private final Paint tireText = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fireflyChartPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final FireflyScene fireflyScene = new FireflyScene();
    private final Paint fireflyLight = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final RadialGradient FIREFLY_MINT = new RadialGradient(
        0, 0, 1, 0xff56ecbb, 0x0056ecbb, Shader.TileMode.CLAMP);
    private static final RadialGradient FIREFLY_GOLD = new RadialGradient(
        0, 0, 1, 0xffffe89e, 0x00ffe89e, Shader.TileMode.CLAMP);
    private static final DashPathEffect FIREFLY_AVERAGE_DASH = new DashPathEffect(new float[]{4, 4}, 0);
    private static final LinearGradient FIREFLY_CHART_FILL = new LinearGradient(
        630, 351, 630, 387, 0x5761ffc4, 0x0061ffc4, Shader.TileMode.CLAMP);
    private static final LinearGradient FIREFLY_CHART_STROKE = new LinearGradient(
        630, 351, 820, 351, 0xff61ffc4, 0xffffd16f, Shader.TileMode.CLAMP);
    private final LruCache<String,Bitmap> images=new LruCache<String,Bitmap>(12*1024){
        protected int sizeOf(String k, Bitmap v){return Math.max(1,v.getAllocationByteCount()/1024);}
    };
    private String id="", ordinaryWallpaperUri="";
    private JSONObject layouts, layers;
    private int selectedLimit;
    private List<Slot> slots=new ArrayList<>();
    private Bitmap backdrop, wallpaperFrame;
    private WallpaperMedia ordinaryWallpaper = WallpaperMedia.EMPTY;
    private WallpaperMedia visibleWallpaper = WallpaperMedia.EMPTY;
    private long wallpaperPlayhead;
    Dashboard(Context ctx){
        context=ctx.getApplicationContext();
        assets=context.getAssets();
        prefs=context.getSharedPreferences("dash",Context.MODE_PRIVATE);
        tireText.setTextSize(100);
    }
    static final class Slot{
        final String value;final float x,y,w,h;final int color,align;final boolean italic,outline;final Typeface font;
        Slot(JSONArray a)throws JSONException{
            value=a.getString(0);x=(float)a.getDouble(1);y=(float)a.getDouble(2);w=(float)a.getDouble(3);h=(float)a.getDouble(4);
            color=(int)Long.parseLong(a.getString(5),16);align=a.getInt(6);italic=a.getBoolean(7);outline=a.getBoolean(9);
            font=Typeface.create(a.getDouble(8)>.5?"sans-serif-black":"sans-serif-medium",Typeface.NORMAL);
        }
        String value(Ride r, LivePowerDisplay powerDisplay){
            if(value.equals("{power}"))
                return Double.isFinite(r.power) ? powerDisplay.integerValue(r.power)+" "+powerDisplay.getUnit()
                    : Ride.fmt("%+.2f G",r.g);
            if(value.equals("{levelCN}") && !Double.isFinite(r.power))return "纵向加速度";
            if(value.equals("车电"))return "电量";
            if(value.equals("骑行时长"))return r.field("timeLabel");
            int start=value.indexOf('{');if(start<0)return value;
            StringBuilder result=new StringBuilder();int pos=0;
            while(start>=0){int end=value.indexOf('}',start);result.append(value,pos,start).append(r.field(value.substring(start+1,end)));pos=end+1;start=value.indexOf('{',pos);}
            return result.append(value,pos,value.length()).toString();
        }
    }
    private JSONObject json(String file)throws Exception{
        try(InputStream in=assets.open(file);ByteArrayOutputStream data=new ByteArrayOutputStream()){
            byte[] buf=new byte[8192];for(int n;(n=in.read(buf))!=-1;)data.write(buf,0,n);
            return new JSONObject(data.toString("UTF-8"));
        }
    }
    private Bitmap image(String name)throws IOException{
        String path=id+"/"+name+".png";Bitmap bitmap=images.get(path);
        if(bitmap==null){try(InputStream in=assets.open(path)){bitmap=BitmapFactory.decodeStream(in);}
            if(bitmap==null)throw new IOException(path);bitmap.setDensity(Bitmap.DENSITY_NONE);images.put(path,bitmap);}
        return bitmap;
    }
    private void layer(Canvas c,String key)throws Exception{
        JSONArray xy=layers.optJSONArray(key);if(xy!=null)c.drawBitmap(image(key),xy.getInt(0),xy.getInt(1),null);
    }
    private void prepare(String theme,int limit)throws Exception{
        if(!theme.equals(id)){id=theme;layouts=json(id+"/text.json");layers=json(id+"/layers.json");backdrop=image("base");selectedLimit=0;}
        if(selectedLimit!=limit){
            JSONArray rows=layouts.getJSONArray(String.valueOf(limit));slots=new ArrayList<>(rows.length());
            for(int i=0;i<rows.length();i++)slots.add(new Slot(rows.getJSONArray(i)));selectedLimit=limit;
        }
    }
    static boolean supportsWallpaper(String theme) {
        return !EVA.equals(theme) && !(ThemeStore.PREFIX + "puremap").equals(theme);
    }

    private boolean selectWallpaper(String theme, ThemeResources.Style style, long now, long releaseStart) {
        if (!supportsWallpaper(theme)) {
            visibleWallpaper = WallpaperMedia.EMPTY;
            wallpaperFrame = null;
            return false;
        }
        String ordinaryUri = prefs.getString(WallpaperMedia.preferenceKey(theme, false), "");
        if (ordinaryUri.isEmpty() && style.gif != null) ordinaryUri = Uri.fromFile(style.gif).toString();
        if (!ordinaryUri.equals(ordinaryWallpaperUri)) {
            ordinaryWallpaperUri = ordinaryUri;
            ordinaryWallpaper = WallpaperMedia.read(context, ordinaryUri);
        }
        String releaseUri = prefs.getString(WallpaperMedia.preferenceKey(theme, true), "");
        WallpaperMedia release = WallpaperMedia.nos(context, releaseUri);
        Bitmap releaseFrame = release.motionMime == null ? null
            : MotionWallpaper.NOS.frame(context, releaseUri, release.motionMime, now, releaseStart);
        if (releaseStart >= 0 && release.canDraw(releaseFrame)) {
            visibleWallpaper = release;
            wallpaperFrame = releaseFrame;
            wallpaperPlayhead = now - releaseStart;
            return true;
        }
        visibleWallpaper = ordinaryWallpaper;
        wallpaperFrame = ordinaryWallpaper.motionMime == null ? null
            : MotionWallpaper.ORDINARY.frame(context, ordinaryWallpaperUri, ordinaryWallpaper.motionMime, now, -1);
        wallpaperPlayhead = now;
        return false;
    }

    private boolean hasWallpaper(){return visibleWallpaper.canDraw(wallpaperFrame);}

    void draw(Canvas canvas, Bitmap frame, Ride ride, String theme, long now) throws Exception {
        draw(canvas, frame, ride, theme, now, false);
    }

    void draw(Canvas canvas, Bitmap frame, Ride r, String theme, long now, boolean dashboardConnected) throws Exception {
        ThemeStore.Installed installed = null;
        if (theme.startsWith(ThemeStore.PREFIX)) {
            installed = ThemeStore.get(context).find(theme.substring(ThemeStore.PREFIX.length()));
            if (installed == null) theme = IDS[builtInIndex(prefs)];
        }
        String nativeRenderer = installed == null ? null : installed.getNativeRendererId();
        ThemeStore.Theme storeTheme = installed != null && nativeRenderer == null ? installed.getTheme() : null;
        ThemeStore.HotTheme hotTheme = storeTheme == null ? null : storeTheme.getHot();
        boolean reservesStatusRow = storeTheme != null && storeTheme.getVector() != null
            && storeTheme.getVector().getSchema() == 3;
        LivePowerDisplay powerDisplay=LivePowerDisplay.fromPreferences(prefs);
        ThemeResources.Style style=ThemeResources.current(context).themes.get(theme);
        if(style==null)style=ThemeResources.DEFAULT;
        String triggerMode = prefs.getString(NOS_TRIGGER_KEY, "auto");
        if (!triggerMode.equals(lastTriggerMode)) {
            lastTriggerMode = triggerMode;
            nitroSimulation = null;
        }
        factoryNitroSeen = r.authenticated && !r.demo && (factoryNitroSeen || r.hasFactoryNosSample());
        if (!r.demo && ("algorithm".equals(triggerMode) || ("auto".equals(triggerMode) && !factoryNitroSeen))) {
            if (nitroSimulation == null) nitroSimulation = new NitroSimulation();
            NitroSimulation.Sensitivity sensitivity = NitroSimulation.Sensitivity.fromPreference(
                prefs.getString(NOS_SENSITIVITY_KEY, ""));
            nitroSimulation.apply(r, now, sensitivity, prefs.getBoolean(NOS_COOLDOWN_KEY, true));
        } else {
            nitroSimulation = null;
        }
        boolean nosEnabled = prefs.getBoolean(NOS_ENABLED_KEY, true);
        long releaseStart = nosEnabled ? r.nosReleaseStart(now) : -1;
        long strobeDelay = nosStrobeDelayMillis(prefs);
        boolean strobeOnly = strobeDelay == NOS_STROBE_ONLY_MILLIS;
        long effectStart = releaseStart >= 0 && !strobeOnly ? releaseStart + strobeDelay : -1;
        boolean inStrobe = releaseStart >= 0 && (strobeOnly || now < effectStart);
        long nosReleaseStart = inStrobe ? -1 : effectStart;
        double nosStrength = nosEnabled ? nosEffectPercent(prefs) / 100.0 : 0;
        boolean hasNOSWallpaper = selectWallpaper(theme, style, now, nosReleaseStart);
        boolean useWarp = strobeOnly || (!hasNOSWallpaper && "purpleWarp".equals(prefs.getString(NOS_STYLE_KEY, DEFAULT_NOS_STYLE)));
        double backdropStrength = useWarp || hasNOSWallpaper ? 0 : nosStrength;
        NitroPalette palette = NitroPalette.fromPreference(prefs.getString(NOS_PALETTE_KEY, ""));
        int nosColor = palette.colorAt(releaseStart < 0 ? 0 : now - releaseStart);
        DashboardNOS.Frame nosFrame = new DashboardNOS.Frame(
            nosReleaseStart, inStrobe ? releaseStart : -1, nosStrength, backdropStrength, nosColor, hasNOSWallpaper, palette, strobeDelay,
            DashScreenProfile.fiveInch(prefs.getBoolean(USE_RIGHT_SPACE_KEY, false)));
        boolean wallpaperVisible = hasWallpaper();
        AdaptiveTextContrast adaptiveText = wallpaperVisible ? new AdaptiveTextContrast(frame) : null;
        Ride.TireReadings tires=r.tires==null?Ride.TireReadings.EMPTY:r.tires;
        boolean hotNitroDrawn = false;
        if (EVA.equals(theme)) {
            if (evaCockpit == null) evaCockpit = new EVACockpit(assets);
            evaCockpit.draw(canvas, r, false, nosFrame.getScreen().getFloatingKeepout() == null);
            nos.drawBackdrop(canvas, now, nosFrame, false);
        } else if(theme.equals("firefly")){
            prepare(theme,r.limit);
            RideNavigation nav = RideNavigation.get(context);
            boolean hasNav = nav.enabled() && (nav.car() || nav.frame.active);
            int podOffset = nosFrame.getScreen().getFloatingKeepout() == null && !hasNav ? -148 : 0;
            canvas.drawBitmap(backdrop, 0, 0, null);
            if (podOffset != 0) {
                // The battery pod is part of the Firefly background. Keep its original bezel and bar together.
                p.setColor(0xff0d1b1f);
                p.setStyle(Paint.Style.FILL);
                canvas.drawRect(614, 272, 836, 404, p);
            }
            drawWallpaper(canvas);
            double speedFraction = fireflyUnit(r.speed / r.limit);
            fireflyScene.update(now, speedFraction, r.output());
            drawFireflyBackdrop(canvas, r);
            fireflyScene.backdrop(canvas);
            drawFireflyParticles(canvas, r, now, false);
            nos.drawBackdrop(canvas, now, nosFrame, false);
            drawFireflyLayers(canvas, r, now, hasNav, podOffset);
            fireflyScene.foreground(canvas, speedFraction);
            drawFireflyParticles(canvas, r, now, true);
            if (hasNav) {
                navHUD.drawMapPanel(canvas, r, nav, new com.zyfzsi.ninebotdash.renderer.DashRect(346, 49, 214, 212), false);
            }
            canvas.save();
            canvas.translate(0, podOffset);
            drawFireflyChart(canvas, r);
            canvas.restore();
            drawFireflyReadings(canvas, r, style, powerDisplay, adaptiveText, tires, podOffset);
            nos.drawFireflyArc(canvas, r.nosPercent(now), nosReleaseStart >= 0, nosColor);
        }else{
            RideNavigation nav=RideNavigation.get(context);
            // Original and vector layouts reserve the navigation viewport only while navigating.
            boolean fullMap = storeTheme != null && VectorStoreThemeRenderer.usesFullMap(theme, storeTheme.getVector());
            boolean navigationActive;
            if (nativeRenderer != null || hotTheme != null || (storeTheme != null && storeTheme.getVector() != null)) {
                navigationActive = nav.enabled() && (storeTheme == null || storeTheme.getHasNavigation())
                    && (fullMap || nav.car() || nav.frame.active);
            } else {
                navigationActive = nav.enabled() && (storeTheme != null ? storeTheme.getHasNavigation()
                    : theme.equals("navHUD") || (!nav.car() && nav.frame.active));
            }
            if (!navigationTheme.equals(theme)) {
                navigationTheme = theme;
                lastNavigationFrame = null;
            }
            if (navigationActive) lastNavigationFrame = nav.frame;
            RideNavigation.Frame exitingFrame = navigationActive || fullMap ? null : lastNavigationFrame;
            int phoneBattery=navHUD.phonePercent(nav);
            String renderer = nativeRenderer == null ? theme : nativeRenderer;
            hotNitroDrawn = syncedThemes.draw(canvas,r,renderer,style,now,dashboardConnected,navigationActive,phoneBattery,powerDisplay,nos,
                nosFrame,wallpaperVisible,adaptiveText,()->drawWallpaper(canvas),
                viewport->navHUD.drawMapPanel(canvas,r,nav,viewport,fullMap,exitingFrame), storeTheme, fullMap && nav.streets(),
                (hotTheme != null || "chromaflux".equals(renderer)) && !r.demo ? nav.weatherSnapshot() : null,
                hotTheme != null && navigationActive ? nav : null);
            if(wallpaperVisible && !reservesStatusRow && hotTheme == null){
                // The OEM status row uses the wallpaper's own brightness.
                canvas.save();
                canvas.clipRect(0,0,848,48);
                drawWallpaper(canvas);
                canvas.restore();
            }
        }
        if (hotNitroDrawn) {
            nitroWarp.reset();
            return;
        }
        if (useWarp && nosStrength > 0) {
            nitroWarp.draw(canvas, r, powerDisplay, now, releaseStart, strobeDelay, nosStrength, nosColor);
        } else {
            nitroWarp.reset();
            if (inStrobe) nos.drawStrobe(canvas, now, nosFrame);
            if (!reservesStatusRow && nosReleaseStart >= 0 && !hasNOSWallpaper) {
                boolean lightTheme = hotTheme == null ? theme.equals("daylight")
                    : hotTheme.getRecord().getManifest().isLightAppearance();
                nos.drawCenterWaveOverlay(canvas, now, nosFrame, lightTheme, hotTheme != null);
            }
        }
        p.setStyle(Paint.Style.FILL);p.setTextSkewX(0);
    }
    private void drawWallpaper(Canvas canvas){
        if(!hasWallpaper())return;
        Movie movie=visibleWallpaper.movie;
        Bitmap image=wallpaperFrame!=null?wallpaperFrame:visibleWallpaper.image;
        int w=movie!=null?movie.width():image.getWidth(), h=movie!=null?movie.height():image.getHeight();
        if(w<=0||h<=0)return;
        float scale=Math.max(848f/w,480f/h);
        canvas.save();
        canvas.translate((848-w*scale)/2,(480-h*scale)/2);
        canvas.scale(scale,scale);
        if(movie!=null){
            // NOS GIFs are shared by the phone preview and the projection renderer.
            synchronized (movie) {
                movie.setTime((int)(wallpaperPlayhead%Math.max(1,movie.duration())));
                movie.draw(canvas,0,0,wallpaperPaint);
            }
        }
        else canvas.drawBitmap(image,null,new Rect(0,0,w,h),wallpaperPaint);
        canvas.restore();
    }
    private void drawFireflyReadings(Canvas canvas, Ride ride, ThemeResources.Style style,
                                     LivePowerDisplay powerDisplay, AdaptiveTextContrast adaptiveText,
                                     Ride.TireReadings tires, int podOffset) {
        boolean hasTires = tires.hasSample();
        boolean hasVoltage = Double.isFinite(ride.batteryVoltage);
        for (Slot slot : slots) {
            if (hasTires && slot.x >= 616 && slot.y >= 414) continue;
            String text = slot.value(ride, powerDisplay);
            if (hasVoltage) {
                if (slot.value.equals("续航")) text = "电压";
                if (slot.value.equals("{range}")) text = Ride.fmt("%.1fV", ride.batteryVoltage);
            }
            if (podOffset != 0 && slot.x >= 616 && slot.y >= 274 && slot.y < 402) {
                canvas.save();
                canvas.translate(0, podOffset);
                drawSlot(canvas, ride, style, slot, text, adaptiveText);
                canvas.restore();
            } else {
                drawSlot(canvas, ride, style, slot, text, adaptiveText);
            }
        }

        p.setStyle(Paint.Style.FILL);
        p.setColor(0x3061ffc4);
        for (int x = 166; x <= 446; x += 140) {
            canvas.drawRect(x, 425, x + 1, 455, p);
        }
        tireText.setTypeface(TIRE_TEMPERATURE_FONT);
        tireText.setColor(0xff8797a7);
        drawTireInk(canvas, "km", 122, 424, 35, 9, Paint.Align.RIGHT, adaptiveText);
        drawTireInk(canvas, "km/h", 393, 424, 45, 9, Paint.Align.RIGHT, adaptiveText);
        drawTireInk(canvas, "km/h", 533, 424, 45, 9, Paint.Align.RIGHT, adaptiveText);

        if (hasTires) {
            drawFireflyTire(canvas, 628, "F", tires.frontPressureText, tires.frontTemperatureText,
                tires.frontPressure, tires.frontTemperature, adaptiveText);
            drawFireflyTire(canvas, 727, "R", tires.rearPressureText, tires.rearTemperatureText,
                tires.rearPressure, tires.rearTemperature, adaptiveText);
        }
    }

    private void drawFireflyTire(Canvas canvas, float x, String wheel, String pressure, String temperature,
                                 double pressureBar, double temperatureC, AdaptiveTextContrast adaptiveText) {
        int wheelAlert = Ride.TireReadings.alertLevel(pressureBar, temperatureC);
        int pressureInk = tireAlertInk(wheelAlert, 0xfff3f8ff);
        int temperatureInk = tireAlertInk(Ride.TireReadings.alertLevel(Double.NaN, temperatureC), 0xff78f4dc);
        tireText.setColor(tireAlertInk(wheelAlert, 0xff78f4dc));
        canvas.drawCircle(x + 2.5f, 441, 2.3f, tireText);
        tireText.setTypeface(TIRE_TEMPERATURE_FONT);
        tireText.setColor(0xffc6d4e7);
        drawTireInk(canvas, wheel, x + 9, 435, 13, 12, Paint.Align.LEFT, adaptiveText);
        tireText.setTypeface(TIRE_PRESSURE_FONT);
        tireText.setColor(pressureInk);
        drawTireInk(canvas, pressure, x + 23, 432, 31, 18, Paint.Align.LEFT, adaptiveText);
        tireText.setTypeface(TIRE_TEMPERATURE_FONT);
        tireText.setColor(temperatureInk);
        drawTireInk(canvas, temperature + "°C", x + 60, 435, 34, 12, Paint.Align.LEFT, adaptiveText);
    }

    private int tireAlertInk(int level, int normal) {
        if (level == 2) return 0xffff6576;
        if (level == 1) return 0xffffbc58;
        return normal;
    }

    private void drawTireInk(Canvas canvas,String value,float x,float y,float width,float height,
                             Paint.Align align,AdaptiveTextContrast adaptiveText) {
        float alignment=align==Paint.Align.RIGHT?1:align==Paint.Align.CENTER?.5f:0;
        if(value.equals("—")){
            float dashWidth=Math.min(width,height*1.05f);
            float left=x+(width-dashWidth)*alignment, top=y+height*.47f;
            canvas.drawRect(left,top,left+dashWidth,top+Math.max(1,height*.08f),tireText);
            return;
        }
        tireText.getTextBounds(value,0,value.length(),glyph);
        if(glyph.isEmpty())return;
        float scale=Math.min(width/glyph.width(),height/glyph.height());
        float offset=(width-glyph.width()*scale)*alignment;
        canvas.save();
        canvas.translate(x+offset,y+(height-glyph.height()*scale)/2);
        canvas.scale(scale,scale);
        int ink=tireText.getColor();
        if(adaptiveText!=null){
            tireText.setColor(adaptiveText.drawEdge(canvas,tireText,value,-glyph.left,-glyph.top,
                0,0,glyph.width(),glyph.height(),ink,glyph.height(),true));
        }
        canvas.drawText(value,-glyph.left,-glyph.top,tireText);
        tireText.setColor(ink);
        canvas.restore();
    }
    private void drawFireflyGlow(Canvas canvas, float x, float y, float radius, int opacity, Shader color) {
        canvas.save();
        canvas.translate(x, y);
        canvas.scale(radius, radius);
        fireflyLight.setStyle(Paint.Style.FILL);
        fireflyLight.setShader(color);
        fireflyLight.setAlpha(opacity);
        canvas.drawCircle(0, 0, 1, fireflyLight);
        fireflyLight.setShader(null);
        canvas.restore();
    }

    private void drawFireflyBackdrop(Canvas canvas, Ride ride) {
        float fraction = (float)Math.max(0, Math.min(1, ride.speed / ride.limit));
        drawFireflyGlow(canvas, 468, 236, 290 + 55 * (float)ride.output(), 46, FIREFLY_MINT);
        drawFireflyGlow(canvas, 184, 260, 220, Math.round(26 + 25 * fraction), FIREFLY_MINT);
    }

    private static double fireflyUnit(double number) {
        return Math.max(0, Math.min(1, number));
    }

    private static double fireflySeed(int index, int salt) {
        int value = index * 374_761_393 + salt * 668_265_263;
        value = (value ^ (value >>> 13)) * 1_274_126_177;
        return ((value ^ (value >>> 16)) & 0xffff) / 65536.0;
    }

    private void drawFireflyParticles(Canvas canvas, Ride ride, long now, boolean foreground) {
        double phase = (now % 3600000) / 1000.0;
        double fraction = fireflyUnit(ride.speed / ride.limit);
        double energy = fireflyUnit(Math.max(fraction * 0.85, ride.output() * 1.05));
        double wind = fireflyUnit(fraction * 0.92 + ride.output() * 0.25);
        double distance = ride.tripDistanceKm() * 1100;
        for (int index = foreground ? 16 : 0; index < (foreground ? 26 : 16); index++) {
            double seedX = fireflySeed(index, 17);
            double rate = 0.65 + 0.70 * fireflySeed(index, 47);
            double travel = (fireflySeed(index, 31) * 476 + (140 + phase * 26 + distance) * rate) % 476;
            float y = (float)(478 - travel);
            float x = (float)(18 + seedX * 812 + Math.sin(phase * (0.75 + 0.45 * rate) + seedX * 12)
                * (12 + 8 * rate) - wind * 20 * travel / 476);
            double dx = (x - 470) / 62.0, dy = (y - 232) / 66.0;
            double faceClear = foreground ? fireflyUnit((dx * dx + dy * dy - 0.85) / 0.65) : 1;
            double fade = fireflyUnit((478 - y) / 42.0) * fireflyUnit((y - 4) / 38.0);
            double twinkle = 0.62 + 0.38 * Math.sin(phase * (1.6 + rate * 1.2) + index * 1.7);
            double alpha = fade * faceClear * twinkle * (0.48 + 0.40 * energy) * (foreground ? 1 : 0.72);
            if (alpha < 0.02) continue;
            boolean gold = index % 3 == 0;
            float core = (float)((1.5 + 1.8 * fireflySeed(index, 61)) * (foreground ? 1.05 : 0.85));
            drawFireflyGlow(canvas, x, y, core * (float)(4 + 1.5 * energy),
                (int)(alpha * 0.68 * 255), gold ? FIREFLY_GOLD : FIREFLY_MINT);
            if (fraction > 0.18) {
                float tail = (float)((5 + 22 * fraction) * rate);
                fireflyLight.setColor(gold ? 0xffffe89e : 0xff56ecbb);
                fireflyLight.setAlpha((int)(alpha * 0.46 * 255));
                fireflyLight.setStrokeWidth(core * 0.95f);
                fireflyLight.setStrokeCap(Paint.Cap.ROUND);
                canvas.drawLine(x, y, x + tail * 0.50f, y + tail * 0.82f, fireflyLight);
            }
            fireflyLight.setColor(Color.WHITE);
            fireflyLight.setAlpha((int)(fireflyUnit(alpha * 1.25) * 255));
            canvas.drawCircle(x, y, core, fireflyLight);
        }
        fireflyLight.setStrokeCap(Paint.Cap.BUTT);
    }

    private void drawFireflyRingDetail(Canvas canvas, Ride ride) {
        if (ride.speed > .25f) {
            float fraction = (float)Math.max(0, Math.min(1, ride.speed / ride.limit));
            double angle = Math.toRadians(132 + 276 * fraction);
            float x = 184 + 134 * (float)Math.cos(angle);
            float y = 258 + 134 * (float)Math.sin(angle);
            drawFireflyGlow(canvas, x, y, 26, 207, FIREFLY_GOLD);
            fireflyLight.setColor(Color.WHITE);
            canvas.drawCircle(x, y, 5.5f, fireflyLight);
        }
    }

    private void drawFireflyLayers(Canvas canvas, Ride r, long now, boolean compact, int podOffset) throws Exception {
        canvas.save();
        if (compact) {
            canvas.clipRect(320, 263, 616, 413);
            canvas.translate(141, 139);
            canvas.scale(0.74f, 0.74f);
        }
        layer(canvas, "f" + ((now / 205) % 20));
        fireflyScene.visor(canvas);
        canvas.restore();
        layer(canvas,"s"+Math.min(40,Math.max(0,Math.round(r.speed/r.limit*40))));
        if(r.output()>0||r.recovery()>0)
            layer(canvas,"p"+(r.power<0?-Math.round(r.recovery()*8):Math.round(r.output()*20)));
        long level = Math.round(Math.abs(r.g) * 10);
        layer(canvas, "g" + (r.g < 0 ? -level : level));
        canvas.save();
        canvas.translate(0, podOffset);
        if (podOffset != 0) {
            canvas.save();
            canvas.clipRect(614, 272, 836, 404);
            canvas.drawBitmap(backdrop, 0, 0, null);
            canvas.restore();
        }
        if(Double.isFinite(r.battery))layer(canvas,"b"+Math.round(r.battery/5));
        canvas.restore();
        drawFireflyRingDetail(canvas, r);
    }
    private void drawSlot(Canvas canvas,Ride r,ThemeResources.Style style,Slot s,String text,
                          AdaptiveTextContrast adaptiveText) {
        if(text.isEmpty())return;
        p.setColor(s.color);p.setTypeface(s.font);p.setTextSize(100);p.setTextSkewX(s.italic?-.17f:0);
        p.setStyle(s.outline?Paint.Style.STROKE:Paint.Style.FILL);p.setStrokeWidth(2);
        if(r.power<0&&(s.value.contains("{power")||s.value.contains("{watts")))p.setColor(0xff30e694);
        if(s.value.equals("{band}")&&r.speed>=r.limit*.5)p.setColor(0xffffa63d);
        ThemeResources.Slot patch=style.slot(s.x,s.y);
        if(patch!=null && patch.color!=null)p.setColor(patch.color);
        p.getTextBounds(text,0,text.length(),glyph);if(glyph.isEmpty())return;
        float scale=Math.min(s.w/glyph.width(),s.h/glyph.height()),inkWidth=glyph.width()*scale;
        float dx=s.align==1?(s.w-inkWidth)/2:s.align==2?s.w-inkWidth:0;
        canvas.save();
        canvas.translate(s.x+dx+(patch==null?0:patch.dx),s.y+(patch==null?0:patch.dy));
        canvas.scale(scale,scale);
        if(adaptiveText!=null && !s.outline){
            p.setColor(adaptiveText.drawEdge(canvas,p,text,-glyph.left,-glyph.top,
                0,0,glyph.width(),glyph.height(),p.getColor(),glyph.height(),true));
        }
        canvas.drawText(text,-glyph.left,-glyph.top,p);
        canvas.restore();
    }
    private void drawFireflyChart(Canvas canvas, Ride ride) {
        final float left = 630, top = 351, right = 820, bottom = 387;
        double[] speeds = ride.history();
        if (speeds.length < 2) speeds = new double[]{0, ride.speed};
        double maxSpeed = Math.max(40, ride.limit);
        for (double speed : speeds) {
            if (Double.isFinite(speed)) maxSpeed = Math.max(maxSpeed, speed * 1.05);
        }
        float lastX = left;
        float lastY = fireflyChartY(speeds[0], maxSpeed, top, bottom);
        Path line = new Path();
        line.moveTo(lastX, lastY);
        for (int i = 1; i < speeds.length; i++) {
            float x = left + (right - left) * i / (speeds.length - 1f);
            float y = fireflyChartY(speeds[i], maxSpeed, top, bottom);
            line.quadTo(lastX, lastY, (lastX + x) / 2, (lastY + y) / 2);
            lastX = x;
            lastY = y;
        }
        line.lineTo(lastX, lastY);
        Path area = new Path(line);
        area.lineTo(lastX, bottom);
        area.lineTo(left, bottom);
        area.close();

        Paint ink = fireflyChartPaint;
        ink.setStyle(Paint.Style.FILL);
        ink.setColor(Color.WHITE);
        ink.setShader(FIREFLY_CHART_FILL);
        canvas.drawPath(area, ink);
        ink.setShader(null);

        ink.setStyle(Paint.Style.STROKE);
        ink.setStrokeWidth(1.4f);
        ink.setColor(0x4878f4dc);
        ink.setStrokeCap(Paint.Cap.BUTT);
        ink.setPathEffect(FIREFLY_AVERAGE_DASH);
        float averageY = fireflyChartY(ride.avg(), maxSpeed, top, bottom);
        canvas.drawLine(left, averageY, right, averageY, ink);
        ink.setPathEffect(null);

        ink.setStrokeJoin(Paint.Join.ROUND);
        ink.setStrokeCap(Paint.Cap.ROUND);
        ink.setColor(0x5961ffc4);
        ink.setStrokeWidth(6);
        canvas.drawPath(line, ink);
        ink.setColor(Color.WHITE);
        ink.setStrokeWidth(2.6f);
        ink.setShader(FIREFLY_CHART_STROKE);
        canvas.drawPath(line, ink);
        ink.setStyle(Paint.Style.FILL);
        ink.setShader(new RadialGradient(lastX, lastY, 11, 0xe6ffd16f, 0x00ffd16f, Shader.TileMode.CLAMP));
        canvas.drawCircle(lastX, lastY, 11, ink);
        ink.setShader(null);
        canvas.drawCircle(lastX, lastY, 3.6f, ink);
    }

    private static float fireflyChartY(double speed, double peak, float top, float bottom) {
        double fraction = Double.isFinite(speed) ? Math.max(0, Math.min(1, speed / peak)) : 0;
        return (float) (bottom - (bottom - top) * fraction);
    }

}
