import Foundation

final class KeyboardDubeol: Keyboard {
    private var doubleConsonant = false
    private var reorder = false

    init(clock: TimeProvider = SystemTimeProvider(), fixedReorder: Bool? = nil) {
        super.init(clock: clock)
        name = "두벌식"
        jongsungLayout = DubeolLayout.jongsungLayout
        let settings = OptHandler.shared
        setDoubleConsonant(fixedReorder == nil && settings.dubeolDouble > 0)
        setReorder(fixedReorder ?? (settings.dubeolReorder != 0))
        if fixedReorder == nil { setupDubeolNotifications() }
    }

    private func setupDubeolNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDubeolDoubleChange(_:)),
            name: .dubeolDoubleDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDubeolReorderChange(_:)),
            name: .dubeolReorderDidChange,
            object: nil
        )
    }

    @objc private func handleDubeolReorderChange(_ notification: Notification) {
        guard let value = notification.userInfo?["value"] as? Int else { return }
        setReorder(value != 0)
    }

    @objc private func handleDubeolDoubleChange(_ notification: Notification) {
        guard let value = notification.userInfo?["value"] as? Int else { return }
        setDoubleConsonant(value > 0)
        if value > 0 {
            timingManager.doubleKeyThreshold = TimeInterval(value)
        }
    }

    func setReorder(_ enabled: Bool) {
        reorder = enabled
        jungsungLayout = enabled
            ? DubeolLayout.jungsungLayout.merging(DubeolLayout.vowelDoubleTapLayout) { standard, _ in standard }
            : DubeolLayout.jungsungLayout
    }

    func setDoubleConsonant(_ enabled: Bool) {
        doubleConsonant = enabled
        chosungLayout = enabled ? DubeolLayout.doubleTapChosungLayout : DubeolLayout.shiftChosungLayout
    }

    override func chosungProc(comp: inout Composition, nobreak: Bool, current: [String], i: Int) -> Bool {
        guard i < current.count else {
            Log.shared.error("[Automata] chosungProc index out of bounds: i=\(i), count=\(current.count)")
            return false
        }
        guard comp.jungsung.isEmpty || (reorder && comp.chosung.isEmpty) else { return false }
        guard chosungLayout[comp.chosung + current[i]] != nil else { return false }
        if doubleConsonant, !comp.chosung.isEmpty, !timingManager.isDoubleKeyInputFast(at: i) {
            comp.done = true
            return false
        }
        return true
    }

    override func jungsungProc(comp: inout Composition, nobreak: Bool, current: [String], i: Int) -> Bool {
        guard i < current.count else {
            Log.shared.error("[Automata] jungsungProc index out of bounds: i=\(i), count=\(current.count)")
            return false
        }
        guard jungsungLayout[current[i]] != nil else { return false }

        if !comp.jongsung.isEmpty {
            if DubeolLayout.doubleConsonantJongsungKeys.contains(comp.jongsung) {
                comp.jongsung = ""
                comp.done = true
                return false
            }

            var jongArr = Array(comp.jongsung)
            let lastJong = jongArr.removeLast()
            if chosungLayout[String(lastJong)] != nil {
                comp.jongsung = String(jongArr)
                comp.done = true
                return false
            }
        }

        return jungsungLayout[comp.jungsung + current[i]] != nil
    }

    override func jongsungProc(comp: inout Composition, nobreak: Bool, current: [String], i: Int) -> Bool {
        guard i < current.count else {
            Log.shared.error("[Automata] jongsungProc index out of bounds: i=\(i), count=\(current.count)")
            return false
        }
        guard !comp.jungsung.isEmpty, reorder || !comp.chosung.isEmpty else { return false }

        let key = current[i]

        if DubeolLayout.noJongsungKeys.contains(key) {
            comp.done = true
            return false
        }

        let jongKey = comp.jongsung + key

        if !doubleConsonant && DubeolLayout.doubleConsonantJongsungKeys.contains(jongKey) {
            comp.done = true
            return false
        }

        if doubleConsonant && DubeolLayout.doubleConsonantKeys.contains(key) {
            if comp.jongsung == key && i == current.count - 1 {
                if !timingManager.isDoubleKeyInputFast(at: i) {
                    comp.done = true
                    return false
                }
            }
        }

        return jongsungLayout[jongKey] != nil
    }

    override func fallbackProc(comp: inout Composition, current: [String], i: Int) {
        if doubleConsonant {
            splitDoubleTapFromCompoundJongsung(comp: &comp, current: current, i: i)
        }
        super.fallbackProc(comp: &comp, current: current, i: i)
    }

    private func splitDoubleTapFromCompoundJongsung(comp: inout Composition, current: [String], i: Int) {
        guard i > 0, i < current.count else { return }
        guard !comp.jongsung.isEmpty else { return }

        let key = current[i]
        let prevKey = current[i - 1]

        guard key == prevKey, DubeolLayout.doubleConsonantKeys.contains(key) else { return }

        guard comp.jongsung.hasSuffix(key) else { return }

        guard timingManager.isDoubleKeyInputFast(at: i) else { return }

        comp.jongsung.removeLast()
        Log.shared.debug("[Automata] 겹받침 연타 쌍자음: '\(key)' 제거 → 종성 '\(comp.jongsung)'")
    }
}
