import Foundation

/// 켜진 입력기 컨트롤러를 켜진 차례로 든다. 이벤트 탭과 편집기 알림은 맨 나중에 켜진 컨트롤러(current)에 보낸다.
/// 앱마다 컨트롤러가 따로 있어, 한 컨트롤러가 켜진 채로 다른 컨트롤러가 켜졌다 꺼질 수 있다. Emacs에서 치는 중에
/// 알림 창이 뜨면 Hammerspoon의 컨트롤러가 Emacs 다음에 켜졌다가 꺼진다. 그때 비우지 않고 아직 켜진 Emacs 쪽으로
/// 돌아가야, Emacs가 입력기보다 먼저 가져가는 Cmd/Opt+방향키를 이벤트 탭이 계속 붙잡는다.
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
