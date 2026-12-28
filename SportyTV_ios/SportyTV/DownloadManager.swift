import Foundation
import SwiftUI
import Combine

// MARK: - Model

struct DownloadItem: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let quality: String
    let urlString: String
    let sourceRaw: String
    var fileName: String
    var totalBytes: Int64
    var state: String        // downloading | done | failed
    var createdAt: Double

    var isDone: Bool { state == "done" }
    var source: MediaSource { MediaSource(rawValue: sourceRaw) ?? .cinemaBox }
}

private func stableId(_ s: String) -> String {
    var h: UInt64 = 5381
    for b in s.utf8 {
        h = ((h << 5) &+ h) &+ UInt64(b)
    }
    return String(h, radix: 16)
}

private func safeFileName(_ raw: String) -> String {
    var s = raw
    let bad = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
    s = s.components(separatedBy: bad).joined(separator: " ")
    s = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.count > 80 { s = String(s.prefix(80)) }
    return s.isEmpty ? "video" : s
}

// MARK: - Delegate

final class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
    weak var manager: DownloadManager?

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let tid = downloadTask.taskIdentifier
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : 0
        manager?.handleProgress(taskId: tid, written: totalBytesWritten, expected: expected)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tid = downloadTask.taskIdentifier
        // Move the temp file before returning (iOS deletes it afterwards).
        let dir = DownloadManager.downloadsDir()
        let name = manager?.pendingFileName(for: tid) ?? "video.mp4"
        let dest = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        var ok = false
        do {
            try FileManager.default.moveItem(at: location, to: dest)
            ok = true
        } catch {
            if let data = try? Data(contentsOf: location) {
                ok = (try? data.write(to: dest)) != nil
            }
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        manager?.handleFinish(taskId: tid, success: ok, size: size)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            manager?.handleFailure(taskId: task.taskIdentifier, message: error.localizedDescription)
        } else {
            manager?.handleFinish(taskId: task.taskIdentifier, success: true, size: 0)
        }
    }
}

// MARK: - Manager

final class DownloadManager: ObservableObject {
    @Published private(set) var items: [DownloadItem] = []
    @Published private(set) var progress: [String: Double] = [:]

    private var tasks: [Int: String] = [:]          // taskIdentifier -> item id
    private var taskIdByItem: [String: Int] = [:]
    private var liveTasks: [String: URLSessionDownloadTask] = [:]
    private let lock = NSLock()
    private var session: URLSession!
    private let delegate = DownloadDelegate()

    private let storeKey = "sptv_downloads_v1"

    static func downloadsDir() -> URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    init() {
        delegate.manager = self
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 3600
        session = URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
        load()
        // Anything left in "downloading" state from a previous run is dead.
        var changed = false
        for i in items.indices where items[i].state == "downloading" {
            items[i].state = "failed"
            changed = true
        }
        if changed { save() }
        // Re-verify that finished files still exist.
        items = items.filter { item in
            if item.state == "done" {
                return FileManager.default.fileExists(atPath: DownloadManager.downloadsDir().appendingPathComponent(item.fileName).path)
            }
            return true
        }
    }

    // MARK: Queries

    func item(for urlString: String) -> DownloadItem? {
        items.first { $0.urlString == urlString }
    }

    func isDone(_ urlString: String) -> Bool {
        item(for: urlString)?.state == "done"
    }

    func isActive(_ urlString: String) -> Bool {
        item(for: urlString)?.state == "downloading"
    }

    func progressFor(_ urlString: String) -> Double? {
        guard let it = item(for: urlString), it.state == "downloading" else { return nil }
        return progress[it.id] ?? 0
    }

    var activeItems: [DownloadItem] { items.filter { $0.state == "downloading" } }
    var doneItems: [DownloadItem] { items.filter { $0.state == "done" } }

    func localURL(for item: DownloadItem) -> URL {
        DownloadManager.downloadsDir().appendingPathComponent(item.fileName)
    }

    func playSource(for item: DownloadItem) -> PlaySource {
        PlaySource(
            id: item.id,
            label: item.quality,
            rank: 100,
            url: localURL(for: item).absoluteString,
            embed: nil,
            source: item.source
        )
    }

    // MARK: Actions

    func start(title: String, quality: String, source: PlaySource) {
        guard let url = source.url ?? source.embed, !url.isEmpty else { return }
        let id = stableId(url)
        if let existing = items.first(where: { $0.id == id }), existing.state == "done" { return }
        if items.contains(where: { $0.id == id && $0.state == "downloading" }) { return }

        let base = safeFileName(title)
        let q = safeFileName(quality)
        let name = "\(base) - \(q).mp4"

        var item = DownloadItem(
            id: id,
            title: title,
            quality: quality,
            urlString: url,
            sourceRaw: source.source.rawValue,
            fileName: name,
            totalBytes: 0,
            state: "downloading",
            createdAt: Date().timeIntervalSince1970
        )
        item.totalBytes = 0
        items.removeAll { $0.id == id }
        items.insert(item, at: 0)
        progress[id] = 0
        save()

        guard let u = URL(string: url) else { return }
        let task = session.downloadTask(with: u)
        lock.lock()
        tasks[task.taskIdentifier] = id
        taskIdByItem[id] = task.taskIdentifier
        liveTasks[id] = task
        lock.unlock()
        task.resume()
    }

    func cancel(_ item: DownloadItem) {
        lock.lock()
        let task = liveTasks[item.id]
        liveTasks[item.id] = nil
        lock.unlock()
        task?.cancel()
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: idx)
        }
        progress[item.id] = nil
        save()
        let dest = DownloadManager.downloadsDir().appendingPathComponent(item.fileName)
        try? FileManager.default.removeItem(at: dest)
    }

    func retry(_ item: DownloadItem) {
        let src = PlaySource(id: item.id, label: item.quality, rank: 100, url: item.urlString, embed: nil, source: item.source)
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: idx)
        }
        progress[item.id] = nil
        start(title: item.title, quality: item.quality, source: src)
    }

    func remove(_ item: DownloadItem) {
        try? FileManager.default.removeItem(at: DownloadManager.downloadsDir().appendingPathComponent(item.fileName))
        items.removeAll { $0.id == item.id }
        progress[item.id] = nil
        save()
    }

    // MARK: Delegate bridge

    fileprivate func pendingFileName(for taskId: Int) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let itemId = tasks[taskId], let it = items.first(where: { $0.id == itemId }) else { return nil }
        return it.fileName
    }

    fileprivate func handleProgress(taskId: Int, written: Int64, expected: Int64) {
        lock.lock()
        let itemId = tasks[taskId]
        lock.unlock()
        guard let id = itemId else { return }
        let p: Double = expected > 0 ? min(1.0, Double(written) / Double(expected)) : 0
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.progress[id] = p
            if let idx = self.items.firstIndex(where: { $0.id == id }) {
                self.items[idx].totalBytes = written
            }
        }
    }

    fileprivate func handleFinish(taskId: Int, success: Bool, size: Int64) {
        lock.lock()
        guard let itemId = tasks[taskId] else {
            lock.unlock()
            return
        }
        tasks[taskId] = nil
        liveTasks[itemId] = nil
        taskIdByItem[itemId] = nil
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let idx = self.items.firstIndex(where: { $0.id == itemId }) else { return }
            if self.items[idx].state == "done" { return }
            let file = self.localURL(for: self.items[idx])
            let exists = FileManager.default.fileExists(atPath: file.path)
            let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
            let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            if success && exists && fileSize > 1024 {
                self.items[idx].state = "done"
                self.items[idx].totalBytes = fileSize
                self.progress[itemId] = 1
            } else {
                self.items[idx].state = "failed"
                self.progress[itemId] = nil
            }
            self.save()
        }
    }

    fileprivate func handleFailure(taskId: Int, message: String) {
        lock.lock()
        guard let itemId = tasks[taskId] else {
            lock.unlock()
            return
        }
        tasks[taskId] = nil
        liveTasks[itemId] = nil
        taskIdByItem[itemId] = nil
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let idx = self.items.firstIndex(where: { $0.id == itemId }) else { return }
            if self.items[idx].state == "done" { return }
            self.items[idx].state = "failed"
            self.progress[itemId] = nil
            self.save()
        }
    }

    // MARK: Persistence

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let list = try? JSONDecoder().decode([DownloadItem].self, from: data) {
            items = list
        }
    }

    private func save() {
        let snapshot = items
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }
}

// MARK: - Download sheet (pick quality)

struct DownloadSheet: View {
    @EnvironmentObject var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss
    let title: String
    let sources: [PlaySource]

    private var ordered: [PlaySource] {
        sources.sorted { $0.rank > $1.rank }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bgGrad.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("اختر الجودة للتنزيل — التنزيل يكمّل داخل التطبيق")
                            .font(.custom("Tajawal-Medium", size: 12))
                            .foregroundColor(Palette.dim)
                            .padding(.horizontal, 16)

                        if ordered.isEmpty {
                            Text("ما فيه روابط تنزيل متاحة لهذا العمل.")
                                .font(.custom("Tajawal-Bold", size: 13))
                                .foregroundColor(Palette.dim)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            ForEach(ordered) { src in
                                row(src)
                            }
                        }
                    }
                    .padding(.vertical, 14)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("إغلاق") { dismiss() }
                        .font(.custom("Tajawal-Bold", size: 13))
                }
            }
            .toolbarBackground(Palette.bg, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private func row(_ src: PlaySource) -> some View {
        let key = src.url ?? src.embed ?? ""
        let item = downloads.item(for: key)
        let prog = downloads.progressFor(key)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.accent.opacity(0.18))
                    .frame(width: 46, height: 46)
                Text(src.label)
                    .font(.custom("Tajawal-ExtraBold", size: 12))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(3)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("جودة \(src.label)")
                    .font(.custom("Tajawal-Bold", size: 14))
                    .foregroundColor(.white)
                if item?.state == "downloading" {
                    ProgressView(value: prog ?? 0)
                        .tint(Palette.accent2)
                        .frame(width: 130)
                } else if item?.state == "done" {
                    Text("تم التنزيل ✓")
                        .font(.custom("Tajawal-Bold", size: 11))
                        .foregroundColor(Palette.green)
                } else if item?.state == "failed" {
                    Text("فشل التنزيل — حاول مرة ثانية")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.red)
                } else {
                    Text("مصدر")
                        .font(.custom("Tajawal-Medium", size: 11))
                        .foregroundColor(Palette.dim)
                }
            }

            Spacer(minLength: 0)

            actionButton(src: src, item: item)
        }
        .padding(12)
        .glass(16)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func actionButton(src: PlaySource, item: DownloadItem?) -> some View {
        let key = src.url ?? src.embed ?? ""
        if item?.state == "downloading" {
            Button {
                if let it = item { downloads.cancel(it) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)
        } else if let it = item, it.state == "done" {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundColor(Palette.green)
        } else if let it = item, it.state == "failed" {
            Button {
                downloads.retry(it)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.black)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Palette.gold))
            }
            .buttonStyle(.plain)
        } else {
            Button {
                downloads.start(title: title, quality: src.label, source: src)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 14))
                    Text("تنزيل")
                        .font(.custom("Tajawal-Bold", size: 12))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Palette.brand)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}
