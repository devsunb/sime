import Foundation

// Hammerspoon 알림처럼 잠깐 켜졌다 꺼지는 컨트롤러 뒤에는 아직 켜진 앞 컨트롤러로 돌아가야 이벤트 탭이 Emacs의 Cmd/Opt+방향키를 계속 잡는다
final class ActivationStack<Element: AnyObject> {
    private final class Entry {
        weak var value: Element?
        init(_ value: Element) { self.value = value }
    }

    private var entries: [Entry] = []

    var current: Element? { entries.last { $0.value != nil }?.value }

    func activate(_ element: Element) {
        remove(element)
        entries.append(Entry(element))
    }

    func deactivate(_ element: Element) {
        remove(element)
    }

    private func remove(_ element: Element) {
        entries.removeAll { $0.value == nil || $0.value === element }
    }
}
