package app.ninebot.dash;

import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.text.InputType;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.BaseAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;
import app.ninebot.dash.hotruntime.core.hottheme.HotThemePackageException;
import app.ninebot.dash.hotruntime.core.hottheme.HotThemeSourceKind;
import app.ninebot.dash.hotruntime.core.hottheme.InstalledHotTheme;
import app.ninebot.dash.hotruntime.core.hottheme.ThemeRegistryEntry;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;

final class ThemeStoreDialog {
    private static final int UPDATE_ACTION = 0x7f0bff01;
    private static final int DELETE_ACTION = 0x7f0bff02;
    private final MainActivity activity;
    private final ThemeStore store;
    private final SharedPreferences prefs;
    private final Consumer<ThemeStore.Installed> useTheme;
    private final Map<String, Long> rowKeys = new LinkedHashMap<>();
    private final Map<String, ThemeRegistryEntry> registry = new LinkedHashMap<>();
    private AlertDialog dialog;
    private TextView status;
    private ThemeList list;
    private final Rows rows = new Rows();
    private List<ThemeStore.Entry> entries = new ArrayList<>();
    private ThemeStore.Catalog catalog;
    private boolean refreshing;
    private String busyMessage;
    private String openId;
    private Button importLink, importFile;

    ThemeStoreDialog(MainActivity activity, Consumer<ThemeStore.Installed> useTheme) {
        this.activity = activity;
        this.useTheme = useTheme;
        store = ThemeStore.get(activity);
        prefs = activity.getSharedPreferences("dash", 0);
    }

    void show() {
        LinearLayout panel = new LinearLayout(activity);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(activity.dp(12), 0, activity.dp(12), 0);
        status = new TextView(activity);
        status.setPadding(activity.dp(12), activity.dp(8), activity.dp(12), activity.dp(8));
        status.setText("正在载入主题");
        panel.addView(status);
        LinearLayout imports = new LinearLayout(activity);
        importLink = new Button(activity);
        importLink.setText("导入仓库链接");
        importLink.setOnClickListener(view -> promptLink());
        imports.addView(importLink, new LinearLayout.LayoutParams(0, -2, 1));
        importFile = new Button(activity);
        importFile.setText("导入离线主题包");
        importFile.setOnClickListener(view -> activity.chooseHotThemeFile());
        imports.addView(importFile, new LinearLayout.LayoutParams(0, -2, 1));
        panel.addView(imports);
        list = new ThemeList();
        panel.addView(list, new LinearLayout.LayoutParams(-1, -2));
        list.setAdapter(rows);
        dialog = new AlertDialog.Builder(activity)
            .setTitle("主题商店")
            .setView(panel)
            .setNeutralButton("刷新目录", null)
            .setNegativeButton("关闭", null)
            .show();
        dialog.getButton(DialogInterface.BUTTON_NEUTRAL).setEnabled(false);
        dialog.getButton(DialogInterface.BUTTON_NEUTRAL).setOnClickListener(view -> refresh());
        store.getWorker().execute(() -> {
            ThemeStore.Catalog local = store.localCatalog();
            List<ThemeStore.Entry> saved = store.installedEntries();
            List<ThemeRegistryEntry> cached = store.cachedHotCatalog();
            activity.runOnUiThread(() -> {
                if (!isOpen()) return;
                setRegistry(cached);
                showCatalog(local, saved);
                refresh();
            });
        });
    }

    boolean isOpen() {
        return dialog != null && !activity.isDestroyed() && !activity.isFinishing() && dialog.isShowing();
    }

    private void refresh() {
        if (refreshing || busyMessage != null || catalog == null) return;
        refreshing = true;
        updateStatus();
        store.getCatalogWorker().execute(() -> {
            ThemeStore.Catalog latest = store.refresh();
            List<ThemeStore.Entry> saved = store.installedEntries();
            activity.runOnUiThread(() -> {
                if (isOpen()) showCatalog(latest, saved);
            });
            List<ThemeRegistryEntry> community;
            try {
                community = store.refreshHotCatalog();
            } catch (Exception error) {
                community = store.cachedHotCatalog();
            }
            List<ThemeRegistryEntry> refreshed = community;
            List<ThemeStore.Entry> current = store.installedEntries();
            ThemeStore.Catalog available = refreshed.isEmpty() && latest.getEntries().isEmpty()
                ? store.localCatalog() : latest;
            activity.runOnUiThread(() -> {
                if (!isOpen()) return;
                refreshing = false;
                setRegistry(refreshed);
                showCatalog(available, current);
            });
        });
    }

    private void setRegistry(List<ThemeRegistryEntry> community) {
        registry.clear();
        for (ThemeRegistryEntry entry : community) registry.put(entry.getInstallId(), entry);
    }

    private void showCatalog(ThemeStore.Catalog catalog, List<ThemeStore.Entry> saved) {
        this.catalog = catalog;
        LinkedHashMap<String, ThemeStore.Entry> merged = new LinkedHashMap<>();
        if (catalog.getOnline() || registry.isEmpty()) {
            for (ThemeStore.Entry entry : catalog.getEntries()) merged.put(entry.getId(), entry);
        }
        for (ThemeStore.Entry entry : saved) {
            if (store.find(entry.getId()) != null) merged.putIfAbsent(entry.getId(), entry);
        }
        for (ThemeRegistryEntry entry : registry.values()) {
            merged.putIfAbsent(entry.getInstallId(), new ThemeStore.Entry(entry.getInstallId(),
                entry.getName(), entry.getSubtitle(), ""));
        }
        entries = new ArrayList<>(merged.values());
        list.stopSwipe();
        if (openId != null && store.find(openId) == null) openId = null;
        rows.notifyDataSetChanged();
        updateStatus();
    }

    private void updateStatus() {
        dialog.getButton(DialogInterface.BUTTON_NEUTRAL).setEnabled(!refreshing && busyMessage == null && catalog != null);
        importLink.setEnabled(busyMessage == null);
        importFile.setEnabled(busyMessage == null);
        boolean show = busyMessage != null || refreshing || entries.isEmpty() || catalog == null || !catalog.getOnline();
        status.setVisibility(show ? View.VISIBLE : View.GONE);
        if (busyMessage != null) status.setText(busyMessage);
        else if (refreshing) status.setText("正在检查主题更新");
        else if (catalog == null) status.setText("正在载入主题");
        else if (entries.isEmpty()) status.setText("暂无可用主题");
        else if (!catalog.getOnline()) status.setText("正在浏览本地目录");
    }

    private void showTheme(ThemeStore.Entry entry) {
        ThemeStore.Installed installed = store.find(entry.getId());
        ThemeRegistryEntry community = registry.get(entry.getId());
        if (community != null || (installed != null && installed.getTheme().getHot() != null)) {
            showHotTheme(entry, installed, community);
            return;
        }
        boolean current = installed != null && entry.isSameVersion(installed.getEntry());
        String description = entry.getSubtitle();
        ThemeStore.Attribution credit = installed == null ? null : installed.getTheme().getAttribution();
        if (credit != null) {
            description += (description.isEmpty() ? "" : "\n\n") + "作者　" + credit.getAuthor()
                + "\n" + credit.getAuthorUrl() + "\n" + credit.getSourceUrl() + "\n改编日期　" + credit.getModified();
        }
        AlertDialog.Builder details = new AlertDialog.Builder(activity)
            .setTitle(entry.getTitle())
            .setMessage(description)
            .setNegativeButton("返回", null)
            .setPositiveButton(current ? "使用" : installed == null ? "下载并使用" : "更新并使用",
                (unused, which) -> {
                    if (current) select(installed);
                    else download(entry, installed);
                });
        if (installed != null && !current) {
            details.setNeutralButton("使用已下载版本", (unused, which) -> select(installed));
        }
        details.show();
    }

    private void showHotTheme(ThemeStore.Entry entry, ThemeStore.Installed installed, ThemeRegistryEntry community) {
        InstalledHotTheme local = installed == null ? null : installed.getTheme().getHot().getRecord();
        String description = local == null ? community.getDescription() : local.getManifest().getDescription();
        String author = local == null ? community.getAuthor() : local.getManifest().getAuthor();
        String version = local == null ? community.getVersion() : local.getManifest().getVersion();
        String license = local == null ? community.getLicense() : local.getManifest().getLicense();
        String source = local == null ? community.getRepo() : local.getSourceUrl();
        boolean update = local != null && store.hasHotUpdate(entry.getId());
        AlertDialog.Builder details = new AlertDialog.Builder(activity).setTitle(entry.getTitle())
            .setMessage((description.trim().isEmpty() ? "" : description + "\n\n") + "作者　" + author
                + "\n版本　" + version + "\n许可证　" + license + (source == null ? "" : "\n" + source))
            .setNegativeButton("返回", null)
            .setPositiveButton(local == null ? "下载并使用" : "使用", (unused, which) -> {
                if (local == null) runHotInstall(() -> store.installHotRegistry(community), null);
                else select(installed);
            });
        if (update) details.setNeutralButton("更新", (unused, which) -> update(installed));
        details.show();
    }

    void importFile(Uri uri, String subpath) {
        runHotInstall(() -> store.importHotFile(uri, subpath), selected -> importFile(uri, selected));
    }

    private void promptLink() {
        if (busyMessage != null) return;
        EditText address = new EditText(activity);
        address.setSingleLine();
        address.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI);
        address.setHint("https://github.com/作者/主题");
        AlertDialog prompt = new AlertDialog.Builder(activity).setTitle("导入主题仓库")
            .setView(address).setNegativeButton("取消", null).setPositiveButton("导入", null).show();
        prompt.getButton(DialogInterface.BUTTON_POSITIVE).setOnClickListener(view -> {
            String link = address.getText().toString().trim();
            if (link.isEmpty()) {
                address.setError("请输入仓库或主题包链接");
                return;
            }
            prompt.dismiss();
            importLink(link, null);
        });
    }

    private void importLink(String link, String subpath) {
        runHotInstall(() -> store.importHotLink(link, subpath), selected -> importLink(link, selected));
    }

    private interface HotInstall {
        ThemeStore.Installed run() throws Exception;
    }

    private void runHotInstall(HotInstall install, Consumer<String> chooseSubpath) {
        if (!startOperation("正在安装主题")) return;
        store.getWorker().execute(() -> {
            try {
                ThemeStore.Installed installed = install.run();
                activity.runOnUiThread(() -> {
                    if (!isOpen()) return;
                    busyMessage = null;
                    select(installed);
                });
            } catch (Exception error) {
                activity.runOnUiThread(() -> {
                    if (!isOpen()) return;
                    busyMessage = null;
                    updateStatus();
                    List<String> paths = error instanceof HotThemePackageException
                        ? ((HotThemePackageException) error).getMonorepoSubpaths() : null;
                    if (paths != null && !paths.isEmpty() && chooseSubpath != null) {
                        new AlertDialog.Builder(activity).setTitle("选择要导入的主题")
                            .setItems(paths.toArray(new String[0]), (unused, which) -> chooseSubpath.accept(paths.get(which)))
                            .setNegativeButton("取消", null).show();
                    } else {
                        String message = error.getLocalizedMessage();
                        new AlertDialog.Builder(activity).setTitle("主题安装失败")
                            .setMessage(message == null || message.trim().isEmpty() ? "请检查主题包后重试。" : message)
                            .setPositiveButton("确定", null).show();
                    }
                });
            }
        });
    }

    private void select(ThemeStore.Installed installed) {
        useTheme.accept(installed);
        dialog.dismiss();
    }

    private boolean startOperation(String message) {
        if (busyMessage != null || !isOpen()) return false;
        setOpen(null);
        busyMessage = message;
        updateStatus();
        return true;
    }

    private void download(ThemeStore.Entry entry, ThemeStore.Installed old) {
        if (!startOperation("正在下载主题")) return;
        store.getWorker().execute(() -> {
            ThemeStore.Installed result;
            try {
                if (old == null) result = store.download(entry);
                else result = store.update(old, entry) ? store.find(entry.getId()) : null;
            } catch (Exception error) {
                result = null;
            }
            ThemeStore.Installed installed = result;
            activity.runOnUiThread(() -> {
                if (!isOpen()) return;
                busyMessage = null;
                if (installed != null) select(installed);
                else {
                    updateStatus();
                    activity.toast("主题下载或校验失败，请重试");
                }
            });
        });
    }

    private void update(ThemeStore.Installed expected) {
        if (expected.getTheme().getHot() != null) {
            updateHot(expected);
            return;
        }
        if (!startOperation("正在检查主题更新")) return;
        store.getCatalogWorker().execute(() -> {
            ThemeStore.Catalog latest = store.refresh();
            store.getWorker().execute(() -> {
                String message;
                try {
                    String id = expected.getEntry().getId();
                    ThemeStore.Entry updated = null;
                    for (ThemeStore.Entry entry : latest.getEntries()) {
                        if (entry.getId().equals(id)) {
                            updated = entry;
                            break;
                        }
                    }
                    if (store.find(id) != expected) message = "本地主题已变更，请重试";
                    else if (updated == null) message = latest.getOnline()
                        ? "当前目录已下架此主题，已保留本地版本" : "无法连接主题商店，已保留本地主题";
                    else if (updated.isSameVersion(expected.getEntry())) message = latest.getOnline()
                        ? "此主题已是最新版本" : "本地目录中没有更新版本";
                    else message = store.update(expected, updated) ? "主题已更新" : "本地主题已变更，请重试";
                } catch (Exception error) {
                    message = "主题更新失败，已保留本地版本";
                }
                finishOperation(latest, message);
            });
        });
    }

    private void updateHot(ThemeStore.Installed expected) {
        InstalledHotTheme record = expected.getTheme().getHot().getRecord();
        if (record.getSourceKind() == HotThemeSourceKind.ZIP) {
            activity.toast("请重新导入新版离线主题包");
            return;
        }
        if (!startOperation("正在检查主题更新")) return;
        store.getWorker().execute(() -> {
            String message;
            try {
                if (!store.hasHotUpdate(record.getInstallId())) store.checkHotUpdates();
                message = store.updateHot(expected) != null ? "主题已更新" : "暂未找到可用的主题更新";
            } catch (Exception error) {
                message = "主题更新失败，已保留本地版本";
            }
            finishOperation(null, message);
        });
    }

    private void confirmDelete(ThemeStore.Installed expected) {
        if (busyMessage != null) return;
        setOpen(null);
        new AlertDialog.Builder(activity)
            .setTitle("删除「" + expected.getEntry().getTitle() + "」")
            .setMessage(expected.getTheme().getHot() == null ? "删除本地下载的主题，可在商店重新下载。" : "删除此主题的本地安装文件。")
            .setNegativeButton("取消", null)
            .setPositiveButton("删除", (unused, which) -> delete(expected))
            .show();
    }

    private void delete(ThemeStore.Installed expected) {
        if (!startOperation("正在删除主题")) return;
        store.getWorker().execute(() -> {
            String message;
            try {
                message = store.delete(expected) ? "已删除本地主题" : "本地主题已变更，请重试";
            } catch (Exception error) {
                message = "无法删除本地主题";
            }
            finishOperation(null, message);
        });
    }

    private void finishOperation(ThemeStore.Catalog latest, String message) {
        List<ThemeStore.Entry> saved = store.installedEntries();
        activity.runOnUiThread(() -> {
            activity.refreshStoreTheme();
            if (!isOpen()) return;
            busyMessage = null;
            if (latest != null || catalog != null) showCatalog(latest == null ? catalog : latest, saved);
            activity.toast(message);
        });
    }

    private void setOpen(String id) {
        openId = id;
        for (int i = 0; i < list.getChildCount(); i++) {
            ThemeRow row = (ThemeRow) list.getChildAt(i);
            row.setOffset(row.entry.getId().equals(id) ? row.actionWidth : 0);
        }
    }

    private final class Rows extends BaseAdapter {
        public int getCount() { return entries.size(); }
        public ThemeStore.Entry getItem(int position) { return entries.get(position); }
        public long getItemId(int position) {
            return rowKeys.computeIfAbsent(getItem(position).getId(), id -> (long) rowKeys.size());
        }
        public boolean hasStableIds() { return true; }

        public View getView(int position, View reusable, ViewGroup parent) {
            ThemeRow row = reusable instanceof ThemeRow ? (ThemeRow) reusable : new ThemeRow();
            row.bind(getItem(position));
            return row;
        }
    }

    private final class ThemeRow extends FrameLayout {
        final int actionWidth = activity.dp(144);
        final LinearLayout actions;
        final TextView content;
        ThemeStore.Entry entry;
        ThemeStore.Installed installed;

        ThemeRow() {
            super(activity);
            setLayoutDirection(View.LAYOUT_DIRECTION_LTR);
            actions = new LinearLayout(activity);
            addView(actions, new FrameLayout.LayoutParams(actionWidth, -1, Gravity.RIGHT));
            Button update = actionButton("更新", 0xff176688);
            update.setOnClickListener(v -> { if (installed != null) ThemeStoreDialog.this.update(installed); });
            Button delete = actionButton("删除", 0xffac3644);
            delete.setOnClickListener(v -> { if (installed != null) confirmDelete(installed); });

            content = new TextView(activity);
            content.setGravity(Gravity.CENTER_VERTICAL);
            content.setPadding(activity.dp(14), activity.dp(9), activity.dp(14), activity.dp(9));
            content.setMinimumHeight(activity.dp(58));
            content.setTextSize(16);
            TypedValue background = new TypedValue();
            activity.getTheme().resolveAttribute(android.R.attr.colorBackground, background, true);
            content.setBackgroundColor(background.data);
            addView(content, new FrameLayout.LayoutParams(-1, -2));
            content.setOnClickListener(v -> {
                if (busyMessage != null) return;
                boolean closeOnly = entry.getId().equals(openId);
                setOpen(null);
                if (!closeOnly) showTheme(entry);
            });
            content.setOnLongClickListener(v -> {
                if (installed == null || busyMessage != null) return false;
                setOpen(entry.getId().equals(openId) ? null : entry.getId());
                return true;
            });
            content.setAccessibilityDelegate(new View.AccessibilityDelegate() {
                public void onInitializeAccessibilityNodeInfo(View host, AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    if (installed == null) return;
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(UPDATE_ACTION, "更新主题"));
                    info.addAction(new AccessibilityNodeInfo.AccessibilityAction(DELETE_ACTION, "删除主题"));
                }
                public boolean performAccessibilityAction(View host, int action, Bundle arguments) {
                    if (installed != null && busyMessage == null && (action == UPDATE_ACTION || action == DELETE_ACTION)) {
                        if (action == UPDATE_ACTION) ThemeStoreDialog.this.update(installed);
                        else confirmDelete(installed);
                        return true;
                    }
                    return super.performAccessibilityAction(host, action, arguments);
                }
            });
        }

        private Button actionButton(String label, int color) {
            Button button = new Button(activity);
            button.setText(label);
            button.setTextColor(Color.WHITE);
            button.setBackgroundTintList(ColorStateList.valueOf(color));
            button.setPadding(0, 0, 0, 0);
            button.setMinWidth(0);
            actions.addView(button, new LinearLayout.LayoutParams(0, -1, 1));
            return button;
        }

        void bind(ThemeStore.Entry entry) {
            this.entry = entry;
            installed = store.find(entry.getId());
            boolean current = installed != null && entry.isSameVersion(installed.getEntry()) && !store.hasHotUpdate(entry.getId());
            String action = installed == null ? "可下载" : current ? "已下载" : "可更新";
            if (entry.getId().equals(prefs.getString(ThemeStore.SELECTION, "")) && installed != null) {
                action = current ? "使用中" : "使用中 · 可更新";
            }
            String subtitle = entry.getSubtitle();
            content.setText(entry.getTitle() + "\n" + (subtitle.isEmpty() ? "" : subtitle + " · ") + action);
            setOffset(installed != null && entry.getId().equals(openId) ? actionWidth : 0);
        }

        void setOffset(float offset) {
            content.setTranslationX(-offset);
            actions.setVisibility(offset > 0 ? View.VISIBLE : View.INVISIBLE);
            actions.setImportantForAccessibility(offset >= actionWidth
                ? View.IMPORTANT_FOR_ACCESSIBILITY_AUTO : View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        }
    }

    private final class ThemeList extends ListView {
        private final int touchSlop = ViewConfiguration.get(activity).getScaledTouchSlop();
        private ThemeRow candidate;
        private String candidateId;
        private float startX, startY, initialOffset;
        private int pointerId;
        private boolean swiping;

        ThemeList() { super(activity); }

        void stopSwipe() {
            if (swiping && candidate != null && candidateId.equals(candidate.entry.getId())) {
                candidate.setOffset(candidateId.equals(openId) ? candidate.actionWidth : 0);
            }
            candidate = null;
            swiping = false;
        }

        @Override public boolean dispatchTouchEvent(MotionEvent event) {
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN) {
                stopSwipe();
                int index = pointToPosition((int) event.getX(), (int) event.getY()) - getFirstVisiblePosition();
                if (index >= 0 && index < getChildCount() && busyMessage == null) {
                    ThemeRow row = (ThemeRow) getChildAt(index);
                    if (row.installed != null) {
                        candidate = row;
                        candidateId = row.entry.getId();
                        startX = event.getX();
                        startY = event.getY();
                        pointerId = event.getPointerId(0);
                        initialOffset = candidateId.equals(openId) ? row.actionWidth : 0;
                    }
                }
            } else if (candidate != null) {
                if (!candidateId.equals(candidate.entry.getId())) {
                    stopSwipe();
                } else if (action == MotionEvent.ACTION_MOVE) {
                    int pointer = event.findPointerIndex(pointerId);
                    if (pointer < 0) { stopSwipe(); return super.dispatchTouchEvent(event); }
                    float dx = event.getX(pointer) - startX;
                    float dy = event.getY(pointer) - startY;
                    if (!swiping && Math.abs(dy) > touchSlop && Math.abs(dy) >= Math.abs(dx)) {
                        candidate = null;
                    } else if (!swiping && Math.abs(dx) > touchSlop && Math.abs(dx) > Math.abs(dy) * 1.25f
                        && (dx < 0 || initialOffset > 0)) {
                        swiping = true;
                        MotionEvent cancel = MotionEvent.obtain(event);
                        cancel.setAction(MotionEvent.ACTION_CANCEL);
                        super.dispatchTouchEvent(cancel);
                        cancel.recycle();
                        requestDisallowInterceptTouchEvent(true);
                        setOpen(null);
                    }
                    if (swiping) {
                        candidate.setOffset(Math.max(0, Math.min(candidate.actionWidth, initialOffset - dx)));
                        return true;
                    }
                } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL
                    || (action == MotionEvent.ACTION_POINTER_UP && event.getPointerId(event.getActionIndex()) == pointerId)) {
                    if (swiping) {
                        float dx = event.getX(event.getActionIndex()) - startX;
                        boolean show = action == MotionEvent.ACTION_CANCEL ? initialOffset > 0
                            : initialOffset == 0 ? -dx >= activity.dp(36) : dx < activity.dp(36);
                        setOpen(show ? candidateId : null);
                        stopSwipe();
                        return true;
                    }
                    stopSwipe();
                } else if (swiping) return true;
            }
            return super.dispatchTouchEvent(event);
        }
    }
}
