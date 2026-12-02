import AppKit
import ApplicationServices

struct FinderFileSelection {
    let container: AXUIElement
    var elementsByPath: [String: AXUIElement]

    func showMenu() -> Bool {
        let elements = elementsByPath.keys.sorted().compactMap { elementsByPath[$0] }
        guard let first = elements.first,
              AXUIElementSetAttributeValue(container, kAXSelectedChildrenAttribute as CFString,
                                            elements as CFArray) == .success else { return false }
        return AXUIElementPerformAction(first, kAXShowMenuAction as CFString) == .success
    }

    static func find(in app: AXUIElement, urls: [URL]) -> FinderFileSelection? {
        let requested = Set(urls.map { $0.standardizedFileURL.path })
        var candidates: [FinderFileSelection] = []
        var visited = 0

        func visit(_ element: AXUIElement, ancestors: [AXUIElement]) {
            guard visited < 2500, ancestors.count < 18 else { return }
            visited += 1
            if let path = fileURL(of: element)?.standardizedFileURL.path, requested.contains(path) {
                for (index, ancestor) in ancestors.enumerated() {
                    var settable: DarwinBoolean = false
                    guard AXUIElementIsAttributeSettable(ancestor, kAXSelectedChildrenAttribute as CFString,
                                                         &settable) == .success, settable.boolValue else { continue }
                    let child = index + 1 < ancestors.count ? ancestors[index + 1] : element
                    if let existing = candidates.firstIndex(where: { CFEqual($0.container, ancestor) }) {
                        candidates[existing].elementsByPath[path] = child
                    } else {
                        candidates.append(FinderFileSelection(container: ancestor, elementsByPath: [path: child]))
                    }
                }
                return
            }
            for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                visit(child, ancestors: ancestors + [element])
            }
        }

        for window in attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            visit(window, ancestors: [])
        }
        return candidates.last { Set($0.elementsByPath.keys) == requested }
    }

    private static func fileURL(of element: AXUIElement) -> URL? {
        let value = attribute(element, kAXURLAttribute)
        if let url = value as? URL { return url }
        if let string = value as? String { return URL(string: string) }
        return nil
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
