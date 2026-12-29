import Foundation

// One long-lived, unprivileged reader. Closing stdin stops the polling loop.
final class CodexFeed {
    struct Snapshot: Decodable {
        let source: String
        let error: String?
        let jobs: [Cat.Job]
    }
    private var reader: Process?
    private var input: Pipe?
    private var snapshots: [String: Snapshot] = [:]
    var changed: (() -> Void)?
    var jobs: [Cat.Job] { snapshots.values.flatMap { $0.jobs } }
    func status(_ key: String) -> String {
        guard let entry = snapshots[key] else { return "正在连接…" }
        if let error = entry.error { return error }
        let count = entry.jobs.filter { $0.status == "busy" }.count
        return count == 0 ? "已连接 · 空闲" : "已连接 · \(count) 项进行中"
    }
    func start(muted: Set<String>) {
        reader = nil
        input?.fileHandleForWriting.closeFile()
        input = nil
        snapshots.removeAll()
        let sources = ["desktop","cloud"].filter { !muted.contains($0) }
        guard !sources.isEmpty else { return }
        let child = Process(), output = Pipe()
        let script = Bundle.main.url(forResource:"codex_feed", withExtension:"py")!
        child.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
        input = Pipe()
        child.standardInput = input
        child.standardOutput = output
        child.arguments = ["-B", script.path] + sources
        reader = child
        func failed(_ reason: String) {
            guard self.reader === child else { return }
            for key in sources { self.snapshots[key] = Snapshot(source:key, error:reason, jobs:[]) }
            self.changed?()
        }
        do { try child.run() }
        catch { failed("无法启动读取器 · 请检查 Python 3"); return }
        DispatchQueue.global(qos:.utility).async {
            var pending = Data()
            while true {
                let chunk = output.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                pending.append(chunk)
                while let end = pending.firstIndex(of:10) {
                    do {
                        let state = try JSONDecoder().decode(Snapshot.self, from:pending[..<end])
                        DispatchQueue.main.async {
                            guard self.reader === child else { return }
                            self.snapshots[state.source] = state
                            self.changed?()
                        }
                    } catch {
                        DispatchQueue.main.async { failed("任务状态格式错误") }
                    }
                    pending.removeSubrange(...end)
                }
            }
            DispatchQueue.main.async { failed("读取器已退出") }
        }
    }
}
