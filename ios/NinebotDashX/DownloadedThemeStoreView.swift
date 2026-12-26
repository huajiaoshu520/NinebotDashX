import SwiftUI
#if canImport(DashXThemeRuntime)
import UniformTypeIdentifiers
import DashXThemeRuntime
#endif

struct DownloadedThemeStoreView: View {
    @ObservedObject var store: DownloadedThemeStore
    @State private var pendingDeletion: DownloadedThemeStore.Installed?
    #if canImport(DashXThemeRuntime)
    @State private var importLink = ""
    @State private var showLink = false
    @State private var showFile = false
    @State private var choicePaths: [String] = []
    @State private var showChoices = false
    @State private var pendingFile: URL?
    @State private var pendingLink = ""
    @State private var importError: String?
    #endif
    let selectedID: String?
    let select: (String) -> Void
    let didInstall: (String) -> Void
    let didDelete: (String) -> Void

    private var installed: [DownloadedThemeStore.Installed] {
        store.installed.values.sorted { $0.bundle.title.localizedStandardCompare($1.bundle.title) == .orderedAscending }
    }

    private var transferInProgress: Bool {
        #if canImport(DashXThemeRuntime)
        store.installingID != nil || store.hotBusy
        #else
        store.installingID != nil
        #endif
    }

    var body: some View {
        List {
            #if canImport(DashXThemeRuntime)
            hotImportSection
            #endif
            if let status = store.status {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            if !installed.isEmpty {
                Section("已安装") {
                    ForEach(installed) { item in
                        installedRow(item)
                    }
                }
            }
            availableThemes
        }
        .navigationTitle("主题商店")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if store.isRefreshing {
                    ProgressView().accessibilityLabel("正在刷新主题")
                } else {
                    Button {
                        Task { await refreshMarket() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新主题")
                    .disabled(transferInProgress)
                }
            }
        }
        .task { await refreshMarket() }
        #if canImport(DashXThemeRuntime)
        .safeAreaInset(edge: .bottom, spacing: 0) { hotDownloadStatusBar }
        .alert("导入主题仓库", isPresented: $showLink) {
            TextField("https://github.com/作者/主题", text: $importLink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("导入") {
                pendingFile = nil
                pendingLink = importLink.trimmingCharacters(in: .whitespacesAndNewlines)
                startHotImport()
            }
            .disabled(importLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("取消", role: .cancel) {}
        }
        .fileImporter(isPresented: $showFile,
                      allowedContentTypes: [.zip, UTType(importedAs: "app.ninebotdashx.theme-package", conformingTo: .zip)]) { result in
            do {
                pendingFile = try result.get()
                pendingLink = ""
                startHotImport()
            } catch {
                importError = error.localizedDescription
            }
        }
        .confirmationDialog("选择要导入的主题", isPresented: $showChoices) {
            ForEach(choicePaths, id: \.self) { path in
                Button(path) { startHotImport(subpath: path) }
            }
        }
        #endif
        .refreshable { await refreshMarket() }
        .alert(item: $pendingDeletion) { item in
            Alert(
                title: Text("删除已下载主题？"),
                message: Text("删除「\(item.bundle.title)」的本地主题文件。壁纸会保留。"),
                primaryButton: .destructive(Text("删除")) {
                    if store.delete(item.id) { didDelete(item.id) }
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
        .accessibilityIdentifier("themeStore")
    }

    private func refreshMarket() async {
        #if canImport(DashXThemeRuntime)
        await store.refreshMarket()
        #else
        await store.refresh()
        #endif
    }

    @ViewBuilder
    private var availableThemes: some View {
        let converted = store.entries.filter { store.installed[$0.id] == nil }
        #if canImport(DashXThemeRuntime)
        let upstream = store.hotCatalog.filter { store.installed[$0.installId] == nil }
        let hasDownloads = !converted.isEmpty || !upstream.isEmpty
        #else
        let hasDownloads = !converted.isEmpty
        #endif
        if hasDownloads {
            Section("可下载") {
                ForEach(converted) { entry in
                    HStack(spacing: 10) {
                        metadata(entry.title, entry.subtitle)
                        installButton(entry)
                    }
                }
                #if canImport(DashXThemeRuntime)
                ForEach(upstream) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            metadata(entry.name, entry.subtitle)
                            hotCredit(author: entry.author, authorURL: entry.authorUrl, source: entry.repo)
                        }
                        if let download = store.hotDownload, download.id == entry.installId {
                            Text(download.phase == .installing ? "安装中" : "下载中")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Button("下载") {
                                Task {
                                    if let id = await store.installHot(entry) { didInstall(id) }
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(transferInProgress)
                        }
                    }
                }
                #endif
            }
        } else if installed.isEmpty && !store.isRefreshing {
            Text("暂无可用主题").foregroundStyle(.secondary)
        }
    }

    #if canImport(DashXThemeRuntime)
    @ViewBuilder
    private var hotDownloadStatusBar: some View {
        if let download = store.hotDownload {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    switch download.phase {
                    case .downloading:
                        ProgressView(value: Double(download.completed), total: Double(download.total)) {
                            Text("正在下载「\(download.title)」").lineLimit(1)
                        } currentValueLabel: {
                            Text("\(download.completed) / \(download.total) 个文件").monospacedDigit()
                        }
                    case .cancelling:
                        ProgressView("正在取消「\(download.title)」").lineLimit(1)
                    case .installing:
                        ProgressView("正在安装「\(download.title)」").lineLimit(1)
                    }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                if download.phase == .downloading {
                    Button("取消", action: store.cancelHotDownload).buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial)
        } else if let message = store.hotDownloadMessage {
            HStack(spacing: 12) {
                Text(message).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: store.dismissHotDownloadMessage) {
                    Image(systemName: "xmark.circle.fill").imageScale(.large)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("关闭下载提示")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial)
        }
    }

    @ViewBuilder
    private var hotImportSection: some View {
        Section("主题导入") {
            Button { showLink = true } label: {
                Label("从仓库链接导入", systemImage: "link")
            }
            .disabled(transferInProgress)
            Button { showFile = true } label: {
                Label("导入离线主题包", systemImage: "doc.badge.plus")
            }
            .disabled(transferInProgress)
            if store.hotBusy && store.hotDownload == nil { ProgressView("正在处理主题") }
            if let text = importError ?? store.hotStatus {
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
        }
        if !store.availableUpdates.isEmpty {
            Section("主题更新") {
                if store.availableUpdates.count > 1 {
                    Button("更新全部") {
                        Task { for id in await store.installAvailableUpdates() { didInstall(id) } }
                    }.disabled(transferInProgress)
                }
                ForEach(store.availableUpdates) { entry in
                    HStack {
                        Text(entry.title)
                        Spacer()
                        Button("更新") {
                            Task { if await store.update(entry.id) { didInstall(entry.id) } }
                        }
                        .buttonStyle(.bordered)
                        .disabled(transferInProgress)
                    }
                }
            }
        }
    }

    private func hotCredit(author: String, authorURL: String?, source: String?) -> some View {
        HStack {
            if let url = httpsURL(authorURL) {
                Link(author, destination: url)
            } else {
                Text(author).foregroundStyle(.secondary)
            }
            if let url = httpsURL(source) { Link("来源", destination: url) }
        }
        .font(.caption)
        .buttonStyle(.borderless)
    }

    private func httpsURL(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    private func startHotImport(subpath: String? = nil) {
        let file = pendingFile
        let link = pendingLink
        importError = nil
        Task {
            let result: DownloadedThemeStore.HotImportResult
            if let file {
                result = await store.importHotFile(file, subpath: subpath)
            } else {
                result = await store.importHotURL(link, subpath: subpath)
            }
            switch result {
            case .installed(let id): didInstall(id)
            case .choices(let paths):
                choicePaths = paths
                showChoices = true
            case .none: break
            }
        }
    }
    #endif

    private func installedRow(_ item: DownloadedThemeStore.Installed) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                metadata(item.bundle.title, item.bundle.subtitle, attribution: item.bundle.attribution)
                #if canImport(DashXThemeRuntime)
                if let hot = item.hot?.installed {
                    hotCredit(author: hot.manifest.author, authorURL: hot.manifest.authorUrl, source: hot.sourceURL)
                }
                #endif
            }
            if store.installingID == item.id {
                ProgressView().accessibilityLabel("正在更新")
            }
            if selectedID == item.id {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("使用中")
            } else {
                Button("使用") { select(item.id) }.buttonStyle(.borderedProminent)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            deleteButton(item)
                .tint(.red)
            updateButton(item)
                .tint(.blue)
        }
        .contextMenu {
            updateButton(item)
            deleteButton(item, role: .destructive)
        }
    }

    private func updateButton(_ item: DownloadedThemeStore.Installed) -> some View {
        Button {
            Task {
                if await store.update(item.id) { didInstall(item.id) }
            }
        } label: {
            Label("更新", systemImage: "arrow.clockwise")
        }
        .disabled(transferInProgress || store.isRefreshing)
    }

    private func deleteButton(_ item: DownloadedThemeStore.Installed, role: ButtonRole? = nil) -> some View {
        Button(role: role) { pendingDeletion = item } label: {
            Label("删除", systemImage: "trash")
        }
        .disabled(transferInProgress)
    }

    private func metadata(_ title: String, _ subtitle: String,
                          attribution: DownloadedTheme.Attribution? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline)
            if !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            if let attribution,
               let author = URL(string: attribution.authorUrl),
               let source = URL(string: attribution.sourceUrl) {
                HStack {
                    Link(attribution.author, destination: author)
                    Link("来源", destination: source)
                }
                .font(.caption)
                .buttonStyle(.borderless)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func installButton(_ entry: DownloadedThemeEntry) -> some View {
        if store.installingID == entry.id {
            ProgressView().accessibilityLabel("正在下载")
        } else {
            Button("下载") {
                Task {
                    if await store.install(entry) { didInstall(entry.id) }
                }
            }
            .buttonStyle(.bordered)
            .disabled(transferInProgress)
        }
    }
}


#if canImport(DashXThemeRuntime)
struct HotThemeUpdateNotice: View {
    @ObservedObject var store: DownloadedThemeStore
    let openThemes: () -> Void

    var body: some View {
        if !store.availableUpdates.isEmpty {
            Button(action: openThemes) {
                Label("\(store.availableUpdates.count) 款主题可更新", systemImage: "arrow.down.circle")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
        }
    }
}
#endif
