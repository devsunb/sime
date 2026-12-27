import Foundation

enum TTYMode: Equatable {
    case canonical
    case raw
    case unreadable(errno: Int32)
}

enum ShellTTY {
    static func path(pid: pid_t) -> String? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        let device = dev_t(bitPattern: info.e_tdev)
        guard device != -1, let name = devname(device, S_IFCHR) else { return nil }
        return "/dev/" + String(cString: name)
    }

    static func mode(path: String) -> TTYMode {
        let fd = open(path, O_RDONLY | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { return .unreadable(errno: errno) }
        defer { close(fd) }
        var attributes = termios()
        guard tcgetattr(fd, &attributes) == 0 else { return .unreadable(errno: errno) }
        return attributes.c_lflag & tcflag_t(ICANON) != 0 ? .canonical : .raw
    }
}

enum ShellOrigin {
    static func apps(pid: pid_t) -> [String] {
        var apps: [String] = []
        var current = pid
        for _ in 0..<64 {
            guard current > 1 else { break }
            if let path = executablePath(current) { apps += bundles(containing: path) }
            guard let next = parent(of: current), next != current else { break }
            current = next
        }
        return apps
    }

    static func parent(of pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, UInt32(query.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }

    static func includes(_ client: String, in apps: [String]) -> Bool {
        apps.contains { $0 == client || $0.hasPrefix(client + ".") }
    }

    static func bundles(containing path: String) -> [String] {
        var url = URL(fileURLWithPath: path)
        var ids: [String] = []
        while url.pathComponents.count > 1 {
            if url.pathExtension == "app", let id = Bundle(url: url)?.bundleIdentifier { ids.append(id) }
            url.deleteLastPathComponent()
        }
        return ids
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}

struct Typeahead {
    static let window: TimeInterval = 2
    static let enterLead: TimeInterval = 1
    static let letterWindow: TimeInterval = 0.3

    private var armed: (tty: String, client: String, time: TimeInterval)?
    private var lastEnter: (time: TimeInterval, client: String?)?
    private var line: [(character: Character, time: TimeInterval)] = []

    mutating func note(_ key: SessionKey, client: String?, at time: TimeInterval) {
        switch key {
        case let .character(ch, _, _):
            line.append((ch, time))
        case .space:
            line.append((" ", time))
        case .backspace:
            if !line.isEmpty { line.removeLast() }
        case .enter:
            line.removeAll()
            lastEnter = (time, client)
        case .tab, .move, .reset:
            line.removeAll()
        case .flip:
            break
        }
    }

    @discardableResult
    mutating func arm(tty: String, apps: [String], at time: TimeInterval) -> Bool {
        guard let lastEnter, let client = lastEnter.client, time >= lastEnter.time, time - lastEnter.time <= Self.enterLead,
              ShellOrigin.includes(client, in: apps) else { return false }
        armed = (tty, client, time)
        return true
    }

    func letterJustTyped(at time: TimeInterval) -> Bool {
        guard let last = line.last else { return false }
        return last.character.isLetter && time - last.time <= Self.letterWindow
    }

    func tty(client: String?) -> String? {
        guard let armed, client == armed.client, let start = wordStart,
              start <= armed.time + Self.window, !quoted else { return nil }
        return armed.tty
    }

    private var wordStart: TimeInterval? {
        let start = line.lastIndex { $0.character.isWhitespace }.map { $0 + 1 } ?? 0
        return start < line.count ? line[start].time : nil
    }

    private var quoted: Bool {
        var open: Character?
        var escaped = false
        var wordHasQuote = false
        for ch in line.map(\.character) {
            if escaped {
                escaped = false
            } else if let quote = open {
                if ch == quote { open = nil } else if ch == "\\", quote == "\"" { escaped = true }
            } else if ch == "\\" {
                escaped = true
            } else if ch == "\"" || ch == "'" {
                open = ch
                wordHasQuote = true
            } else if ch.isWhitespace {
                wordHasQuote = false
            }
        }
        return open != nil || wordHasQuote
    }
}
