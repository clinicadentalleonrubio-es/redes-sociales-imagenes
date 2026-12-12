import SwiftUI
import AppKit
import Combine

// MARK: - Formato y colores

func fmt(_ b: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
}

extension Color {
    static let deep1 = Color(red: 0.035, green: 0.09, blue: 0.12)
    static let deep2 = Color(red: 0.03, green: 0.20, blue: 0.25)
    static let coral = Color(red: 1.0, green: 0.46, blue: 0.34)
    static let mintGlow = Color(red: 0.27, green: 0.88, blue: 0.80)
    static let skyBlue = Color(red: 0.18, green: 0.58, blue: 1.0)
}

func usageColors(_ f: Double) -> [Color] {
    if f < 0.75 { return [.mintGlow, .skyBlue] }
    if f < 0.90 { return [.orange, .coral] }
    return [.coral, .red]
}

func usageColor(_ f: Double) -> Color {
    f < 0.75 ? .mintGlow : (f < 0.90 ? .orange : .red)
}

extension View {
    func glassCard(_ r: CGFloat = 20) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}

// MARK: - Modelo

enum Cat: String, CaseIterable, Identifiable, Hashable {
    case caches, telegram, logs, xcode, mail, downloads, large, trash
    var id: String { rawValue }

    /// Apartados que pueden contener archivos útiles: nunca entran en el escaneo ni en el total.
    var reviewOnly: Bool { self == .large || self == .downloads }
    static var auto: [Cat] { allCases.filter { !$0.reviewOnly } }
    static var review: [Cat] { allCases.filter { $0.reviewOnly } }

    var title: String {
        switch self {
        case .caches: return "Cachés de apps"
        case .telegram: return "Telegram"
        case .logs: return "Registros y fallos"
        case .xcode: return "Restos de Xcode"
        case .mail: return "Adjuntos de Mail"
        case .downloads: return "Descargas antiguas"
        case .large: return "Archivos grandes"
        case .trash: return "Papelera"
        }
    }

    var short: String {
        switch self {
        case .caches: return "Se regeneran solas"
        case .telegram: return "Fotos y vídeos descargados"
        case .logs: return "Registros de actividad"
        case .xcode: return "DerivedData y simuladores"
        case .mail: return "Copias de adjuntos"
        case .downloads: return "Sin abrir en 90 días"
        case .large: return "Más de 500 MB"
        case .trash: return "Ya desechado"
        }
    }

    var subtitle: String {
        switch self {
        case .caches: return "Archivos temporales que las apps vuelven a crear solas. Cierra las apps antes para un mejor resultado."
        case .telegram: return "Fotos, vídeos, audios y documentos que Telegram ha guardado en caché. Siguen en la nube y se vuelven a descargar al abrirlos (los de chats secretos no)."
        case .logs: return "Registros de actividad e informes de fallos de las apps."
        case .xcode: return "Datos derivados, soporte de dispositivos y cachés de simuladores. Xcode los vuelve a generar."
        case .mail: return "Copias de los adjuntos que has abierto desde Mail. Los originales siguen en el correo."
        case .downloads: return "Elementos que llevan más de 90 días en Descargas y no has abierto en 90 días. Pueden servirte: revisa uno a uno."
        case .large: return "Archivos de más de 500 MB en tu carpeta personal. Muchos serán importantes (vídeos, copias, imágenes de disco): revisa uno a uno."
        case .trash: return "Lo que ya está en la Papelera. Se elimina para siempre."
        }
    }

    var symbol: String {
        switch self {
        case .caches: return "shippingbox.fill"
        case .telegram: return "paperplane.fill"
        case .logs: return "doc.text.magnifyingglass"
        case .xcode: return "hammer.fill"
        case .mail: return "envelope.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .large: return "square.stack.3d.up.fill"
        case .trash: return "trash.fill"
        }
    }

    var color: Color {
        switch self {
        case .caches: return Color(red: 1.0, green: 0.62, blue: 0.20)
        case .telegram: return Color(red: 0.16, green: 0.64, blue: 0.95)
        case .logs: return Color(red: 0.98, green: 0.78, blue: 0.20)
        case .xcode: return Color(red: 0.40, green: 0.45, blue: 1.0)
        case .mail: return Color(red: 0.20, green: 0.80, blue: 0.92)
        case .downloads: return Color(red: 0.30, green: 0.82, blue: 0.45)
        case .large: return Color(red: 0.95, green: 0.35, blue: 0.65)
        case .trash: return Color(red: 0.98, green: 0.33, blue: 0.33)
        }
    }
}

enum Page: Hashable {
    case scan, disks, protected, cat(Cat)
}

enum ScanState: Equatable {
    case idle, scanning, done
}

struct CleanItem: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    let name: String
    let size: Int64
    var selected: Bool
    /// true = se vacía el contenido de la carpeta (no se borra la carpeta)
    let emptyContents: Bool
}

struct ScanResult: Sendable {
    var items: [CleanItem] = []
    var blocked = false
}

struct Disk: Identifiable {
    let id: String
    let name: String
    let total: Int64
    let free: Int64
    let isInternal: Bool
    let isLocal: Bool
    let removable: Bool
    let format: String
    let isRoot: Bool

    var used: Int64 { max(0, total - free) }
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    var symbol: String {
        if isRoot { return "internaldrive.fill" }
        if !isLocal { return "server.rack" }
        if removable || !isInternal { return "externaldrive.fill" }
        return "internaldrive"
    }

    var kind: String {
        let k = isRoot ? "Disco de arranque" : (!isLocal ? "Red" : (isInternal ? "Interno" : "Externo"))
        return format.isEmpty ? k : "\(k) · \(format)"
    }
}

struct Toast: Equatable {
    let id = UUID()
    let text: String
    let symbol: String
}

// MARK: - Escáner

enum Scanner {
    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    static func list(_ url: URL) -> ([URL], Bool) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return ([], false) }
        do {
            let k = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])
            return (k.filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }, false)
        } catch {
            return ([], true)
        }
    }

    static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey,
                                         .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let v = try? url.resourceValues(forKeys: keys) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isDirectory != true {
            return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        guard let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys),
                                                      options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in en {
            guard let fv = try? f.resourceValues(forKeys: keys), fv.isRegularFile == true else { continue }
            total += Int64(fv.totalFileAllocatedSize ?? fv.fileAllocatedSize ?? 0)
        }
        return total
    }

    /// Cachés del sistema e iCloud que es mejor no tocar.
    static func isSystemCache(_ n: String) -> Bool {
        let skip = ["com.apple.bird", "cloudkit", "com.apple.cloudkit", "com.apple.icloud", "com.apple.nsurlsessiond",
                    "com.apple.containermanagerd", "familycircle", "com.apple.homed", "com.apple.ap.adprivacyd",
                    "com.apple.amsengagementd", "com.apple.akd", "com.apple.mediaanalysisd", "com.apple.photoanalysisd"]
        let l = n.lowercased()
        return skip.contains { l == $0 || l.hasPrefix($0 + ".") }
    }

    static func isTelegram(_ n: String) -> Bool {
        let l = n.lowercased()
        return l.contains("keepcoder.telegram") || l.contains("org.telegram") || l.hasPrefix("telegram")
    }

    static func displayName(_ u: URL) -> String {
        let n = u.lastPathComponent
        if n.contains("."), !n.contains(" "), n.split(separator: ".").count >= 3,
           let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: n) {
            return FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: "")
        }
        return FileManager.default.displayName(atPath: u.path)
    }

    /// Busca carpetas `named` cuyo padre se llame `parent`, hasta `depth` niveles.
    static func findDirs(named: String, parent: String, in root: URL, depth: Int) -> [URL] {
        var out: [URL] = []
        for c in list(root).0 {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: c.path, isDirectory: &isDir), isDir.boolValue else { continue }
            if c.lastPathComponent == named && root.lastPathComponent == parent {
                out.append(c)
                continue
            }
            if depth > 0 { out += findDirs(named: named, parent: parent, in: c, depth: depth - 1) }
        }
        return out
    }

    static func scan(_ cat: Cat) -> ScanResult {
        let h = home
        var res = ScanResult()

        func add(_ urls: [URL], selected: Bool, empty: Bool = false, name: ((URL) -> String)? = nil) {
            for u in urls {
                let s = size(of: u)
                if s > 0 {
                    res.items.append(CleanItem(url: u, name: name?(u) ?? displayName(u), size: s,
                                               selected: selected, emptyContents: empty))
                }
            }
        }

        switch cat {
        case .caches:
            let (kids, b) = list(h.appendingPathComponent("Library/Caches"))
            res.blocked = b
            add(kids.filter { !isTelegram($0.lastPathComponent) && !isSystemCache($0.lastPathComponent) }, selected: true)

        case .telegram:
            // Telegram para macOS (App Store / web)
            let (containers, b) = list(h.appendingPathComponent("Library/Group Containers"))
            res.blocked = b
            var n = 0
            for c in containers where isTelegram(c.lastPathComponent) {
                for m in findDirs(named: "media", parent: "postbox", in: c, depth: 5) {
                    n += 1
                    let label = "Fotos, vídeos y archivos · cuenta \(n)"
                    add([m], selected: true, empty: true, name: { _ in label })
                }
            }
            // Caché propia de la app
            let caches = list(h.appendingPathComponent("Library/Caches")).0
            add(caches.filter { isTelegram($0.lastPathComponent) }, selected: true, name: { _ in "Caché de la app Telegram" })
            // Telegram Desktop
            let desk = h.appendingPathComponent("Library/Application Support/Telegram Desktop/tdata/user_data")
            if FileManager.default.fileExists(atPath: desk.path) {
                add([desk], selected: true, empty: true, name: { _ in "Telegram Desktop · caché de medios" })
            }

        case .logs:
            let (kids, b) = list(h.appendingPathComponent("Library/Logs"))
            res.blocked = b
            add(kids, selected: true)

        case .xcode:
            for p in ["Library/Developer/Xcode/DerivedData",
                      "Library/Developer/Xcode/iOS DeviceSupport",
                      "Library/Developer/CoreSimulator/Caches"] {
                add(list(h.appendingPathComponent(p)).0, selected: true)
            }

        case .mail:
            let (kids, b) = list(h.appendingPathComponent("Library/Containers/com.apple.mail/Data/Library/Mail Downloads"))
            res.blocked = b
            add(kids, selected: true)

        case .downloads:
            let (kids, b) = list(h.appendingPathComponent("Downloads"))
            res.blocked = b
            let cutoff = Date().addingTimeInterval(-90 * 86_400)
            add(kids.filter { u in
                let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey, .contentAccessDateKey])
                let added = v?.addedToDirectoryDate ?? v?.contentModificationDate ?? Date()
                let opened = v?.contentAccessDate ?? added
                return added < cutoff && opened < cutoff
            }, selected: false)

        case .large:
            let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
            let homePath = h.standardizedFileURL.path
            if let en = FileManager.default.enumerator(at: h, includingPropertiesForKeys: keys,
                                                       options: [.skipsPackageDescendants],
                                                       errorHandler: { _, _ in true }) {
                for case let u as URL in en {
                    let n = u.lastPathComponent
                    if (n == "Library" || n == ".Trash"),
                       u.deletingLastPathComponent().standardizedFileURL.path == homePath {
                        en.skipDescendants()
                        continue
                    }
                    guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
                    if v.isDirectory == true { continue }
                    let s = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                    if v.isRegularFile == true && s >= 500_000_000 {
                        res.items.append(CleanItem(url: u, name: u.lastPathComponent, size: s,
                                                   selected: false, emptyContents: false))
                    }
                }
            }

        case .trash:
            let (kids, b) = list(h.appendingPathComponent(".Trash"))
            res.blocked = b
            add(kids, selected: true)
        }

        res.items.sort { $0.size > $1.size }
        return res
    }
}

// MARK: - Borrado

enum Cleaner {
    static func isSafe(_ u: URL) -> Bool {
        let h = Scanner.home.standardizedFileURL.path
        let p = u.standardizedFileURL.path
        let protectedRel = ["Library", "Library/Caches", "Library/Logs", "Downloads", "Desktop", "Documents",
                            ".Trash", "Library/Group Containers", "Library/Application Support",
                            "Library/Containers", "Pictures", "Movies", "Music"]
        if p == h || protectedRel.contains(where: { p == h + "/" + $0 }) { return false }
        return p.hasPrefix(h + "/")
    }

    static func clean(_ it: CleanItem, cat: Cat, permanent: Bool) -> Bool {
        guard isSafe(it.url) else { return false }
        let fm = FileManager.default
        do {
            if it.emptyContents {
                var ok = true
                for c in (try? fm.contentsOfDirectory(at: it.url, includingPropertiesForKeys: nil, options: [])) ?? [] {
                    do { try fm.removeItem(at: c) } catch { ok = false }
                }
                return ok
            } else if permanent || cat == .trash {
                try fm.removeItem(at: it.url)
            } else {
                try fm.trashItem(at: it.url, resultingItemURL: nil)
            }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Estado

@MainActor
final class Store: ObservableObject {
    @Published var results: [Cat: [CleanItem]] = [:]
    @Published var states: [Cat: ScanState] = [:]
    @Published var blocked: Set<Cat> = []
    @Published var disks: [Disk] = []
    @Published var scanning = false
    @Published var current: Cat?
    @Published var progress: Double = 0
    @Published var completions = 0
    @Published var permanent = false
    @Published var cleaning = false
    @Published var toast: Toast?
    @Published var ignored: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "protegidos") ?? [])

    func isIgnored(_ u: URL) -> Bool {
        let p = u.path
        return ignored.contains { p == $0 || p.hasPrefix($0 + "/") }
    }

    func protect(_ c: Cat, _ it: CleanItem) {
        ignored.insert(it.url.path)
        saveIgnored()
        withAnimation(.spring) { results[c]?.removeAll { $0.id == it.id } }
        show(Toast(text: "«\(it.name)» protegido: no volverá a aparecer.", symbol: "lock.shield.fill"))
    }

    func unprotect(_ p: String) {
        _ = withAnimation(.spring) { ignored.remove(p) }
        saveIgnored()
    }

    private func saveIgnored() {
        UserDefaults.standard.set(Array(ignored).sorted(), forKey: "protegidos")
    }

    func state(_ c: Cat) -> ScanState { states[c] ?? .idle }
    func found(_ c: Cat) -> Int64 { (results[c] ?? []).reduce(0) { $0 + $1.size } }
    func selected(_ c: Cat) -> Int64 { (results[c] ?? []).filter(\.selected).reduce(0) { $0 + $1.size } }
    func selectedCount(_ c: Cat) -> Int { (results[c] ?? []).filter(\.selected).count }
    var totalFound: Int64 { Cat.auto.reduce(0) { $0 + found($1) } }
    var totalSelected: Int64 { Cat.auto.reduce(0) { $0 + selected($1) } }
    var totalSelectedCount: Int { Cat.auto.reduce(0) { $0 + selectedCount($1) } }
    var hasResults: Bool { Cat.auto.contains { results[$0] != nil } }

    func allSelected(_ c: Cat) -> Bool {
        let i = results[c] ?? []
        return !i.isEmpty && i.allSatisfy(\.selected)
    }

    func setAll(_ c: Cat, _ v: Bool) {
        guard var i = results[c] else { return }
        for k in i.indices { i[k].selected = v }
        withAnimation(.snappy) { results[c] = i }
    }

    func binding(_ c: Cat, _ id: UUID) -> Binding<Bool> {
        Binding(
            get: { self.results[c]?.first(where: { $0.id == id })?.selected ?? false },
            set: { v in
                if let i = self.results[c]?.firstIndex(where: { $0.id == id }) {
                    self.results[c]![i].selected = v
                }
            }
        )
    }

    var telegramApps: [NSRunningApplication] {
        ["ru.keepcoder.Telegram", "org.telegram.desktop"].flatMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0)
        }
    }
    var telegramRunning: Bool { !telegramApps.isEmpty }

    func scanAll() async {
        guard !scanning else { return }
        withAnimation(.spring) { scanning = true; progress = 0 }
        let all = Cat.auto
        for (i, c) in all.enumerated() {
            current = c
            await scan(c)
            withAnimation(.easeOut(duration: 0.5)) { progress = Double(i + 1) / Double(all.count) }
        }
        current = nil
        withAnimation(.spring) { scanning = false }
        NSApp.dockTile.badgeLabel = totalSelected > 0 ? fmt(totalSelected) : nil
        loadDisks()
    }

    func scan(_ c: Cat) async {
        states[c] = .scanning
        let r = await Task.detached(priority: .userInitiated) { Scanner.scan(c) }.value
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            results[c] = r.items.filter { !isIgnored($0.url) }
            states[c] = .done
            completions += 1
        }
        if r.blocked { blocked.insert(c) } else { blocked.remove(c) }
    }

    func clean(_ cats: [Cat]) async {
        let perm = permanent
        let jobs: [(Cat, CleanItem)] = cats.flatMap { c in (results[c] ?? []).filter(\.selected).map { (c, $0) } }
        guard !jobs.isEmpty else { return }
        withAnimation { cleaning = true }

        if cats.contains(.telegram) && selected(.telegram) > 0 && telegramRunning {
            telegramApps.forEach { $0.terminate() }
            for _ in 0..<24 {
                if !telegramRunning { break }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }

        let (freed, fails) = await Task.detached(priority: .userInitiated) { () -> (Int64, Int) in
            var f: Int64 = 0
            var n = 0
            for (c, it) in jobs {
                if Cleaner.clean(it, cat: c, permanent: perm) { f += it.size } else { n += 1 }
            }
            return (f, n)
        }.value

        for c in Set(cats) { await scan(c) }
        if !perm && !cats.contains(.trash) { await scan(.trash) }
        loadDisks()
        withAnimation { cleaning = false }
        NSApp.dockTile.badgeLabel = nil

        let movedToTrash = !perm && jobs.contains { $0.0 != .trash && !$0.1.emptyContents }
        var text = movedToTrash
            ? "\(fmt(freed)) movidos a la Papelera. Vacíala para recuperar el espacio."
            : "¡Listo! \(fmt(freed)) liberados."
        if fails > 0 { text += " \(fails) elemento(s) no se pudieron borrar (en uso o sin permiso)." }
        show(Toast(text: text, symbol: fails > 0 ? "exclamationmark.triangle.fill" : "checkmark.seal.fill"))
    }

    func show(_ t: Toast) {
        withAnimation(.spring) { toast = t }
        Task {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if toast?.id == t.id { withAnimation(.easeOut) { toast = nil } }
        }
    }

    func loadDisks() {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey,
                                      .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsLocalKey,
                                      .volumeLocalizedFormatDescriptionKey, .volumeIsRootFileSystemKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        let list: [Disk] = urls.compactMap { u in
            guard let v = try? u.resourceValues(forKeys: Set(keys)),
                  let total = v.volumeTotalCapacity, total > 0 else { return nil }
            let important = v.volumeAvailableCapacityForImportantUsage ?? 0
            let free = max(important, Int64(v.volumeAvailableCapacity ?? 0))
            return Disk(id: u.path,
                        name: v.volumeName ?? u.lastPathComponent,
                        total: Int64(total),
                        free: free,
                        isInternal: v.volumeIsInternal ?? false,
                        isLocal: v.volumeIsLocal ?? true,
                        removable: (v.volumeIsRemovable ?? false) || (v.volumeIsEjectable ?? false),
                        format: v.volumeLocalizedFormatDescription ?? "",
                        isRoot: v.volumeIsRootFileSystem ?? false)
        }
        withAnimation(.spring) {
            disks = list.sorted { a, b in a.isRoot != b.isRoot ? a.isRoot : a.name < b.name }
        }
    }

    func eject(_ d: Disk) {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: URL(fileURLWithPath: d.id))
            loadDisks()
            show(Toast(text: "\(d.name) expulsado.", symbol: "eject.fill"))
        } catch {
            show(Toast(text: "No se pudo expulsar \(d.name): está en uso.", symbol: "exclamationmark.triangle.fill"))
        }
    }

    func openFullDiskAccess() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(u)
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct LimpiezaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 960, minHeight: 640)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1160, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Limpieza") {
                Button("Escanear") { Task { await store.scanAll() } }
                    .keyboardShortcut("e")
                Button("Actualizar discos") { store.loadDisks() }
                    .keyboardShortcut("d")
            }
        }
    }
}

// MARK: - Vista principal

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var page: Page? = .scan

    var body: some View {
        NavigationSplitView {
            Sidebar(page: $page)
                .navigationSplitViewColumnWidth(min: 230, ideal: 250, max: 300)
        } detail: {
            ZStack {
                AnimatedBackground()
                detail
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
            .animation(.easeInOut(duration: 0.25), value: page)
        }
        .onAppear { store.loadDisks() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
            store.loadDisks()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
            store.loadDisks()
        }
        .overlay {
            if store.cleaning {
                ZStack {
                    Color.black.opacity(0.35).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.coral)
                            .symbolEffect(.pulse)
                        Text("Limpiando…").font(.system(size: 18, weight: .semibold, design: .rounded))
                        ProgressView().controlSize(.small)
                    }
                    .padding(36)
                    .glassCard(24)
                }
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if let t = store.toast {
                HStack(spacing: 12) {
                    Image(systemName: t.symbol)
                        .font(.title2)
                        .foregroundStyle(Color.mintGlow)
                        .symbolEffect(.bounce, value: t.id)
                    Text(t.text).font(.callout.weight(.medium))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .glassCard(16)
                .padding(.bottom, 96)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder var detail: some View {
        switch page ?? .scan {
        case .scan: ScanView(page: $page)
        case .disks: DisksView()
        case .protected: ProtectedView()
        case .cat(let c): CategoryView(cat: c).id(c)
        }
    }
}

// MARK: - Fondo animado

struct AnimatedBackground: View {
    @State private var move = false
    var body: some View {
        ZStack {
            LinearGradient(colors: [.deep2, .deep1], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color.mintGlow.opacity(0.16))
                .frame(width: 520, height: 520)
                .blur(radius: 120)
                .offset(x: move ? 260 : -200, y: move ? -180 : 120)
            Circle()
                .fill(Color.coral.opacity(0.12))
                .frame(width: 460, height: 460)
                .blur(radius: 130)
                .offset(x: move ? -240 : 220, y: move ? 220 : -140)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { move = true }
        }
    }
}

// MARK: - Iconos animados

struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 28
    var trigger: Int = 0
    var active: Bool = false
    @State private var bump = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: color.opacity(active ? 0.8 : 0.4), radius: active ? 10 : 3)
            Image(systemName: symbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .symbolEffect(.bounce, value: trigger &+ bump)
                .symbolEffect(.pulse, isActive: active)
        }
        .frame(width: size, height: size)
        .scaleEffect(active ? 1.08 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: active)
        .onHover { if $0 { bump += 1 } }
    }
}

// MARK: - Barra lateral

struct SideRow: View {
    let title: String
    let symbol: String
    let color: Color
    var detail: String? = nil
    var trigger: Int = 0
    var active: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: color, size: 26, trigger: trigger, active: active)
            Text(title)
            Spacer(minLength: 4)
            if let detail {
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
        }
        .padding(.vertical, 3)
    }
}

struct Sidebar: View {
    @EnvironmentObject var store: Store
    @Binding var page: Page?

    var body: some View {
        List(selection: $page) {
            Section {
                SideRow(title: "Escaneo inteligente", symbol: "sparkles", color: .coral,
                        trigger: page == Page.scan ? 1 : 0, active: store.scanning)
                    .tag(Optional(Page.scan))
                SideRow(title: "Discos", symbol: "internaldrive.fill", color: .skyBlue,
                        detail: store.disks.first.map { fmt($0.free) },
                        trigger: page == Page.disks ? 1 : 0)
                    .tag(Optional(Page.disks))
            }
            Section("Limpieza") {
                ForEach(Cat.auto) { c in
                    SideRow(title: c.title, symbol: c.symbol, color: c.color,
                            detail: store.state(c) == .done ? fmt(store.found(c)) : nil,
                            trigger: page == Page.cat(c) ? 1 : 0,
                            active: store.state(c) == .scanning)
                        .tag(Optional(Page.cat(c)))
                }
            }
            Section("Revisar a mano") {
                ForEach(Cat.review) { c in
                    SideRow(title: c.title, symbol: c.symbol, color: c.color,
                            detail: store.state(c) == .done ? fmt(store.found(c)) : nil,
                            trigger: page == Page.cat(c) ? 1 : 0,
                            active: store.state(c) == .scanning)
                        .tag(Optional(Page.cat(c)))
                }
                SideRow(title: "Protegidos", symbol: "lock.shield.fill", color: Color(red: 0.55, green: 0.5, blue: 0.95),
                        detail: store.ignored.isEmpty ? nil : "\(store.ignored.count)",
                        trigger: page == Page.protected ? 1 : 0)
                    .tag(Optional(Page.protected))
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top) {
            HStack(spacing: 10) {
                IconTile(symbol: "wand.and.stars", color: .mintGlow, size: 30, trigger: store.completions, active: store.cleaning)
                Text("Limpieza").font(.system(size: 19, weight: .bold, design: .rounded))
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 4)
        }
        .safeAreaInset(edge: .bottom) { MiniDisk() }
    }
}

struct MiniDisk: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let d = store.disks.first {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: d.symbol).foregroundStyle(usageColor(d.fraction))
                    Text(d.name).font(.caption.bold()).lineLimit(1)
                    Spacer()
                    Text("\(fmt(d.free)) libres").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
                UsageBar(fraction: d.fraction, height: 6)
            }
            .padding(12)
            .glassCard(12)
            .padding(10)
        }
    }
}

struct UsageBar: View {
    let fraction: Double
    var height: CGFloat = 8
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: usageColors(fraction), startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, g.size.width * (shown ? fraction : 0)))
            }
        }
        .frame(height: height)
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(0.1)) { shown = true }
        }
    }
}

// MARK: - Escaneo inteligente

struct ScanOrb: View {
    @EnvironmentObject var store: Store
    @State private var breathe = false

    var body: some View {
        let done = store.hasResults && !store.scanning
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.mintGlow.opacity(0.35), .clear], center: .center, startRadius: 20, endRadius: 180))
                .frame(width: 340, height: 340)
                .scaleEffect(breathe ? 1.06 : 0.94)
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: 16)
                .frame(width: 240, height: 240)
            Circle()
                .trim(from: 0, to: store.scanning ? max(0.02, store.progress) : (done ? 1 : 0))
                .stroke(AngularGradient(colors: [.mintGlow, .skyBlue, .coral, .mintGlow], center: .center),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 240, height: 240)
            if store.scanning {
                TimelineView(.animation) { ctx in
                    let a = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6 * 360
                    Circle()
                        .trim(from: 0, to: 0.12)
                        .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 278, height: 278)
                        .rotationEffect(.degrees(a))
                }
            }
            Circle()
                .fill(LinearGradient(colors: [Color.deep2, Color.deep1], startPoint: .top, endPoint: .bottom))
                .frame(width: 200, height: 200)
                .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
            VStack(spacing: 6) {
                Image(systemName: store.scanning ? "magnifyingglass" : (done ? "checkmark.seal.fill" : "sparkles"))
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [.mintGlow, .white], startPoint: .bottom, endPoint: .top))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: store.completions)
                    .symbolEffect(.pulse, isActive: store.scanning)
                if done {
                    Text(fmt(store.totalFound))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                    Text("encontrados").font(.caption).foregroundStyle(.secondary)
                } else if store.scanning {
                    Text("\(Int(store.progress * 100)) %")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                } else {
                    Text("Listo para analizar").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .phaseAnimator([false, true]) { content, up in
            content.offset(y: up ? -5 : 5)
        } animation: { _ in
            .easeInOut(duration: 2.4)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

struct ScanView: View {
    @EnvironmentObject var store: Store
    @Binding var page: Page?
    @State private var confirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                VStack(spacing: 6) {
                    Text(store.hasResults && !store.scanning ? "Esto es lo que puedes liberar" : "Escaneo inteligente")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Solo lo que se puede borrar sin perder nada. Descargas y archivos grandes se revisan aparte, a mano.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                ScanOrb()

                Button {
                    Task { await store.scanAll() }
                } label: {
                    HStack(spacing: 8) {
                        if store.scanning { ProgressView().controlSize(.small) }
                        Text(store.scanning
                             ? "Analizando \(store.current?.title.lowercased() ?? "")…"
                             : (store.hasResults ? "Volver a escanear" : "Escanear"))
                    }
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 36)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(LinearGradient(colors: [.mintGlow, .skyBlue], startPoint: .leading, endPoint: .trailing)))
                    .foregroundStyle(Color.black.opacity(0.8))
                    .shadow(color: Color.mintGlow.opacity(0.45), radius: 14, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(store.scanning)
                .keyboardShortcut(.return)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
                    ForEach(Cat.auto) { c in
                        CatCard(cat: c) { page = .cat(c) }
                    }
                }

                DiskStrip { page = .disks }
            }
            .padding(28)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if store.hasResults && !store.scanning {
                CleanBar(amount: store.totalSelected, count: store.totalSelectedCount) { confirm = true }
            }
        }
        .modifier(CleanAlert(isPresented: $confirm, cats: Cat.auto))
    }
}

struct CatCard: View {
    let cat: Cat
    let open: () -> Void
    @EnvironmentObject var store: Store
    @State private var hover = false

    var body: some View {
        let st = store.state(cat)
        let items = store.results[cat] ?? []
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                IconTile(symbol: cat.symbol, color: cat.color, size: 46, trigger: items.count, active: st == .scanning)
                Spacer()
                if st == .done && !items.isEmpty {
                    Toggle("", isOn: Binding(get: { store.allSelected(cat) }, set: { store.setAll(cat, $0) }))
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                }
            }
            Text(cat.title).font(.headline)
            Group {
                if st == .scanning {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Analizando…").font(.callout)
                    }
                } else if st == .done {
                    Text(fmt(store.found(cat)))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                } else {
                    Text("—").font(.system(size: 24, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(cat.color)
            Text(st == .done ? "\(fmt(store.selected(cat))) seleccionados" : cat.short)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(cat.color.opacity(hover ? 0.7 : 0), lineWidth: 1.5)
        )
        .shadow(color: cat.color.opacity(hover ? 0.25 : 0), radius: 16)
        .scaleEffect(hover ? 1.03 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hover)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: open)
    }
}

struct DiskStrip: View {
    @EnvironmentObject var store: Store
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Espacio en tus discos", systemImage: "internaldrive.fill").font(.headline)
                Spacer()
                Button("Ver discos", action: open).buttonStyle(.link)
            }
            ForEach(store.disks) { d in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: d.symbol).foregroundStyle(usageColor(d.fraction))
                        Text(d.name).fontWeight(.semibold)
                        Spacer()
                        Text("\(fmt(d.free)) libres de \(fmt(d.total))")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    UsageBar(fraction: d.fraction, height: 8)
                }
            }
        }
        .padding(20)
        .glassCard(18)
    }
}

// MARK: - Barra de limpieza y confirmación

struct CleanBar: View {
    @EnvironmentObject var store: Store
    let amount: Int64
    let count: Int
    let action: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Picker("", selection: $store.permanent) {
                Text("A la Papelera").tag(false)
                Text("Eliminar definitivamente").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 310)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(fmt(amount))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("\(count) elementos").font(.caption).foregroundStyle(.secondary)
            }
            Button(action: action) {
                Label("Limpiar", systemImage: "wand.and.stars")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 26)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(LinearGradient(colors: [.coral, Color(red: 0.95, green: 0.3, blue: 0.5)],
                                                              startPoint: .leading, endPoint: .trailing)))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.coral.opacity(0.5), radius: 12, y: 4)
                    .symbolEffect(.bounce, value: amount)
            }
            .buttonStyle(.plain)
            .disabled(amount == 0 || store.cleaning)
            .opacity(amount == 0 ? 0.5 : 1)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
    }
}

struct CleanAlert: ViewModifier {
    @EnvironmentObject var store: Store
    @Binding var isPresented: Bool
    let cats: [Cat]

    func body(content: Content) -> some View {
        let amount = cats.reduce(Int64(0)) { $0 + store.selected($1) }
        content.alert("¿Limpiar \(fmt(amount))?", isPresented: $isPresented) {
            Button("Limpiar", role: .destructive) { Task { await store.clean(cats) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    var message: String {
        var parts: [String] = []
        parts.append(store.permanent
                     ? "Se eliminarán para siempre."
                     : "Se moverán a la Papelera, donde puedes recuperarlos.")
        if cats.contains(.telegram) && store.selected(.telegram) > 0 {
            parts.append("La caché de Telegram se vacía directamente; tus archivos siguen en la nube.")
            if store.telegramRunning { parts.append("Telegram está abierto y se cerrará antes de limpiar.") }
        }
        if cats.contains(.trash) && store.selected(.trash) > 0 {
            parts.append("Lo seleccionado en la Papelera se elimina para siempre.")
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Detalle de categoría

struct Notice: View {
    let symbol: String
    let color: Color
    let text: String
    var button: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .symbolEffect(.pulse)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let button, let action { Button(button, action: action) }
        }
        .padding(12)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct CategoryView: View {
    let cat: Cat
    @EnvironmentObject var store: Store
    @State private var confirm = false
    @State private var appear = 0

    var items: [CleanItem] { store.results[cat] ?? [] }

    var body: some View {
        let st = store.state(cat)
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                IconTile(symbol: cat.symbol, color: cat.color, size: 68, trigger: appear, active: st == .scanning)
                VStack(alignment: .leading, spacing: 4) {
                    Text(cat.title).font(.system(size: 28, weight: .bold, design: .rounded))
                    Text(cat.subtitle)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(fmt(store.found(cat)))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(cat.color)
                        .contentTransition(.numericText())
                    Text("encontrados").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 36)
            .padding(.bottom, 16)

            notices

            HStack {
                Button {
                    Task { await store.scan(cat) }
                } label: {
                    Label("Volver a analizar", systemImage: "arrow.clockwise")
                }
                .disabled(st == .scanning)
                Spacer()
                if !items.isEmpty {
                    Button("Seleccionar todo") { store.setAll(cat, true) }
                    Button("Ninguno") { store.setAll(cat, false) }
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 10)

            content(st)
        }
        .safeAreaInset(edge: .bottom) {
            if !items.isEmpty {
                CleanBar(amount: store.selected(cat), count: store.selectedCount(cat)) { confirm = true }
            }
        }
        .modifier(CleanAlert(isPresented: $confirm, cats: [cat]))
        .task {
            appear += 1
            if store.state(cat) == .idle { await store.scan(cat) }
        }
    }

    @ViewBuilder var notices: some View {
        VStack(spacing: 8) {
            if store.blocked.contains(cat) {
                Notice(symbol: "lock.fill", color: .orange,
                       text: "macOS no deja leer esta carpeta. Da «Acceso total al disco» a Limpieza en Ajustes del Sistema, reabre la app y vuelve a analizar.",
                       button: "Abrir Ajustes", action: { store.openFullDiskAccess() })
            }
            if !cat.reviewOnly && !items.isEmpty {
                Notice(symbol: "lock.shield.fill", color: .mintGlow,
                       text: "¿Algo que quieres conservar? Pulsa su escudo y no volverá a aparecer.")
            }
            if cat == .telegram && store.telegramRunning {
                Notice(symbol: "paperplane.fill", color: cat.color,
                       text: "Telegram está abierto. Se cerrará automáticamente antes de limpiar.")
            }
            if cat == .large || cat == .downloads {
                Notice(symbol: "hand.raised.fill", color: .yellow,
                       text: "Aquí aparecen archivos que pueden servirte, así que nada viene marcado. Pulsa el escudo de un archivo para protegerlo y que no vuelva a salir.")
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 10)
    }

    @ViewBuilder func content(_ st: ScanState) -> some View {
        if st != .done && items.isEmpty {
            VStack(spacing: 16) {
                Image(systemName: cat.symbol)
                    .font(.system(size: 54))
                    .foregroundStyle(cat.color)
                    .symbolEffect(.pulse)
                Text("Analizando…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(cat.color)
                    .symbolEffect(.bounce, value: appear)
                Text("Todo limpio").font(.title2.bold())
                Text("No hay nada que borrar aquí.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let maxSize = items.first?.size ?? 1
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(items) { it in
                        ItemRow(item: it, cat: cat, maxSize: maxSize)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }
}

struct ItemRow: View {
    let item: CleanItem
    let cat: Cat
    let maxSize: Int64
    @EnvironmentObject var store: Store
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: store.binding(cat, item.id))
                .toggleStyle(.checkbox)
                .labelsHidden()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(item.url.path.replacingOccurrences(of: Scanner.home.path, with: "~"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Capsule()
                .fill(LinearGradient(colors: [cat.color, cat.color.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                .frame(width: max(4, 120 * CGFloat(Double(item.size) / Double(max(maxSize, 1)))), height: 6)
                .frame(width: 120, alignment: .leading)
            Text(fmt(item.size))
                .font(.callout.monospacedDigit())
                .frame(width: 84, alignment: .trailing)
            Button {
                store.protect(cat, item)
            } label: {
                Image(systemName: "lock.shield")
            }
            .buttonStyle(.borderless)
            .help("Proteger: no volver a mostrarlo")
            .opacity(hover ? 1 : 0.35)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Mostrar en Finder")
            .opacity(hover ? 1 : 0.35)
        }
        .contextMenu {
            Button("Proteger (no volver a mostrar)") { store.protect(cat, item) }
            Button("Mostrar en Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("Abrir") { NSWorkspace.shared.open(item.url) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.07 : 0.035)))
        .onHover { hover = $0 }
    }
}

// MARK: - Discos

struct DisksView: View {
    @EnvironmentObject var store: Store
    @State private var spin = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Discos").font(.system(size: 32, weight: .bold, design: .rounded))
                        Text(summary).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        spin += 1
                        store.loadDisks()
                    } label: {
                        Label("Actualizar", systemImage: "arrow.clockwise")
                            .symbolEffect(.bounce, value: spin)
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 18)], spacing: 18) {
                    ForEach(store.disks) { d in
                        DiskCard(disk: d).id("\(d.id)-\(d.free)")
                    }
                }
                Text("«Libres» incluye el espacio purgable que macOS puede liberar por sí solo, igual que el Finder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 30)
        }
    }

    var summary: String {
        let free = store.disks.reduce(Int64(0)) { $0 + $1.free }
        let n = store.disks.count
        return "\(n) \(n == 1 ? "disco" : "discos") · \(fmt(free)) libres en total"
    }
}

struct DiskCard: View {
    let disk: Disk
    @EnvironmentObject var store: Store
    @State private var shown = false

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 13)
                Circle()
                    .trim(from: 0, to: shown ? disk.fraction : 0)
                    .stroke(AngularGradient(colors: usageColors(disk.fraction) + [usageColors(disk.fraction)[0]], center: .center),
                            style: StrokeStyle(lineWidth: 13, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Image(systemName: disk.symbol)
                        .font(.system(size: 22))
                        .foregroundStyle(usageColor(disk.fraction))
                        .symbolEffect(.bounce, value: shown)
                    Text("\(Int((disk.fraction * 100).rounded())) %")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("usado").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 120, height: 120)

            VStack(alignment: .leading, spacing: 6) {
                Text(disk.name).font(.title3.bold()).lineLimit(1)
                Text(disk.kind).font(.caption).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(fmt(disk.free))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(usageColor(disk.fraction))
                    Text("libres").foregroundStyle(.secondary)
                }
                Text("\(fmt(disk.used)) usados de \(fmt(disk.total))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                UsageBar(fraction: disk.fraction, height: 6)
                if disk.removable {
                    Button {
                        store.eject(disk)
                    } label: {
                        Label("Expulsar", systemImage: "eject.fill")
                    }
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(22)
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.8).delay(0.15)) { shown = true }
        }
    }
}

// MARK: - Protegidos

struct ProtectedView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let paths = store.ignored.sorted()
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                IconTile(symbol: "lock.shield.fill", color: Color(red: 0.55, green: 0.5, blue: 0.95), size: 68, trigger: paths.count)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Protegidos").font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Archivos y carpetas que Limpieza no volverá a mostrar ni a borrar.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 36)
            .padding(.bottom, 20)

            if paths.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 54))
                        .foregroundStyle(.secondary)
                        .symbolEffect(.pulse)
                    Text("Aún no has protegido nada").font(.title3.bold())
                    Text("Pulsa el escudo junto a cualquier archivo de la lista para protegerlo.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(paths, id: \.self) { p in
                            HStack(spacing: 12) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: p))
                                    .resizable()
                                    .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text((p as NSString).lastPathComponent).lineLimit(1)
                                    Text(p.replacingOccurrences(of: Scanner.home.path, with: "~"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                Button("Quitar protección") { store.unprotect(p) }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.04)))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
    }
}
