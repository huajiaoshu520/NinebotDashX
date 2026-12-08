// Adapted from NinebotDash Sources/NinebotDashCore/Weather/AmapWeather.swift.
// Copyright (c) 2026 shaun071212-cell <https://github.com/shaun071212-cell>
// SPDX-License-Identifier: GPL-3.0-only

package app.ninebot.dash;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Calendar;
import java.util.concurrent.Executor;
import java.util.function.BooleanSupplier;
import java.util.function.LongSupplier;

final class AmapRideWeather {
    private static final long REFRESH_MS = 900_000;
    private static final long RETRY_MS = 120_000;
    private static final long MAX_AGE_MS = 2 * REFRESH_MS;
    private static final double DISTRICT_MOVE_METERS = 3000;
    private static final String WEATHER_PATH = "/v3/weather/weatherInfo";

    interface Fetch {
        JSONObject get(NavigationProvider.Request request) throws Exception;
    }

    static final class Reading {
        final String condition;
        final Double temperature;
        final String alert;
        final Double alertAge;

        Reading(String condition, Double temperature, String alert, Double alertAge) {
            this.condition = condition;
            this.temperature = temperature;
            this.alert = alert;
            this.alertAge = alertAge;
        }
    }

    private static final class Live {
        final String condition;
        final Double temperature;

        Live(String condition, Double temperature) {
            this.condition = condition;
            this.temperature = temperature;
        }
    }

    private String key = "", adcode = "", alert = "";
    private RideRoute.Point districtAnchor;
    private Live live;
    private JSONObject forecast;
    private long lastAttempt = -REFRESH_MS, liveAt = -1, forecastAt = -1, alertAt = -1, alertSince = -1;
    private boolean inFlight, failed;

    synchronized Reading current(String currentKey, long now) {
        if (!currentKey.equals(key)) return null;
        boolean freshLive = live != null && now - liveAt < MAX_AGE_MS;
        boolean freshAlert = !alert.isEmpty() && now - alertAt < MAX_AGE_MS;
        if (!freshLive && !freshAlert) return null;
        return new Reading(freshLive ? live.condition : "", freshLive ? live.temperature : null,
                freshAlert ? alert : "", freshAlert ? Math.max(0, now - alertSince) / 1000.0 : null);
    }

    synchronized void update(String token, RideRoute.Point point, LongSupplier clock, Executor worker,
                             BooleanSupplier canFetch, Fetch fetch) {
        if (inFlight || token.isEmpty() || !canFetch.getAsBoolean()) return;
        long now = clock.getAsLong();
        if (!token.equals(key)) {
            key = token;
            adcode = "";
            districtAnchor = null;
            live = null;
            forecast = null;
            alert = "";
            lastAttempt = -REFRESH_MS;
        }
        boolean needsDistrict = districtAnchor == null || point.meters(districtAnchor) > DISTRICT_MOVE_METERS;
        long cooldown = needsDistrict || failed ? RETRY_MS : REFRESH_MS;
        if (now - lastAttempt < cooldown) return;

        inFlight = true;
        lastAttempt = now;
        String cachedDistrict = needsDistrict ? "" : adcode;
        worker.execute(() -> refresh(point, cachedDistrict, clock, canFetch, fetch));
    }

    private void refresh(RideRoute.Point point, String district, LongSupplier clock,
                         BooleanSupplier canFetch, Fetch fetch) {
        boolean success = false;
        try {
            boolean resolvingDistrict = district.isEmpty();
            if (resolvingDistrict) {
                // Weather is inferred from the district. A rounded position suffices for the lookup.
                RideRoute.Point coarse = new RideRoute.Point(Math.rint(point.lon * 1000) / 1000,
                        Math.rint(point.lat * 1000) / 1000);
                JSONObject geocode = request(canFetch, fetch,
                        new NavigationProvider.Request("/v3/geocode/regeo", "location", coarse.query(), "extensions", "base"));
                district = parseDistrict(geocode);
                if (district.isEmpty()) return;
            }
            Live updatedLive = parseLive(request(canFetch, fetch,
                    new NavigationProvider.Request(WEATHER_PATH, "city", district, "extensions", "base")));
            JSONObject today = todayCast(request(canFetch, fetch,
                    new NavigationProvider.Request(WEATHER_PATH, "city", district, "extensions", "all")));
            if (!canFetch.getAsBoolean()) return;
            long now = clock.getAsLong();
            synchronized (this) {
                if (!district.equals(adcode)) {
                    live = null;
                    forecast = null;
                    alert = "";
                    alertSince = -1;
                }
                if (resolvingDistrict) districtAnchor = point;
                adcode = district;
                if (updatedLive == null && today == null) return;
                if (updatedLive != null) {
                    live = updatedLive;
                    liveAt = now;
                }
                if (today != null) {
                    forecast = today;
                    forecastAt = now;
                }
                Live recentLive = live != null && now - liveAt < MAX_AGE_MS ? live : null;
                JSONObject recentForecast = forecast != null && now - forecastAt < MAX_AGE_MS ? forecast : null;
                String next = evaluate(recentLive, recentForecast, Calendar.getInstance().get(Calendar.HOUR_OF_DAY));
                if (!next.equals(alert)) alertSince = now;
                alert = next;
                alertAt = now;
                success = updatedLive != null && today != null;
            }
        } finally {
            synchronized (this) {
                failed = !success;
                inFlight = false;
            }
        }
    }

    private static JSONObject request(BooleanSupplier canFetch, Fetch fetch, NavigationProvider.Request request) {
        if (!canFetch.getAsBoolean()) return null;
        try {
            return fetch.get(request);
        } catch (Exception unavailable) {
            return null;
        }
    }

    private static String parseDistrict(JSONObject root) {
        JSONObject regeo = root == null ? null : root.optJSONObject("regeocode");
        JSONObject address = regeo == null ? null : regeo.optJSONObject("addressComponent");
        String code = address == null ? "" : address.optString("adcode").trim();
        return code.matches("[0-9]{6}") ? code : "";
    }

    private static Live parseLive(JSONObject root) {
        JSONArray lives = root == null ? null : root.optJSONArray("lives");
        JSONObject first = lives == null ? null : lives.optJSONObject(0);
        String condition = RideRoute.string(first, "weather").trim();
        if (condition.isEmpty()) return null;
        double degrees = first.optDouble("temperature", Double.NaN);
        return new Live(condition, degrees > -80 && degrees < 70 ? degrees : null);
    }

    private static JSONObject todayCast(JSONObject root) {
        JSONArray forecasts = root == null ? null : root.optJSONArray("forecasts");
        JSONObject forecast = forecasts == null ? null : forecasts.optJSONObject(0);
        JSONArray casts = forecast == null ? null : forecast.optJSONArray("casts");
        return casts == null ? null : casts.optJSONObject(0);
    }

    private static String evaluate(Live live, JSONObject today, int hour) {
        if (live != null && wet(live.condition)) return "正在下" + live.condition + " · 注意路滑";
        String day = RideRoute.string(today, "dayweather").trim();
        String night = RideRoute.string(today, "nightweather").trim();
        if (hour < 18 && wet(day)) return "今天白天有" + day + " · 记得带雨具";
        return wet(night) ? "今晚有" + night + " · 记得带雨具" : "";
    }

    private static boolean wet(String text) {
        return text.contains("雨") || text.contains("雪") || text.contains("冰雹");
    }
}
