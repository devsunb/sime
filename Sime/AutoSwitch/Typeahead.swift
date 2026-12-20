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

struct Typeahead {
    static let window: TimeInterval = 2
    static let enterLead: TimeInterval = 1

    private var armed: (tty: String, client: String, time: TimeInterval)?
    private var lastEnter: TimeInterval?
    private var line: [(character: Character, time: TimeInterval)] = []

    mutating func note(_ key: SessionKey, at time: TimeInterval) {
        switch key {
        case let .character(ch, _, _):
            line.append((ch, time))
        case .space:
            line.append((" ", time))
        case .backspace:
            if !line.isEmpty { line.removeLast() }
        case .enter:
            line.removeAll()
            lastEnter = time
        case .tab, .move, .reset:
            line.removeAll()
        case .flip:
            break
        }
    }

    @discardableResult
    mutating func arm(tty: String, client: String, at time: TimeInterval) -> Bool {
        guard let lastEnter, time >= lastEnter, time - lastEnter <= Self.enterLead else { return false }
        armed = (tty, client, time)
        return true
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
