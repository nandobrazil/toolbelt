import AppKit

@_silgen_name("_AXUIElementGetWindow")
private func axElementWindowIdentifier(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

@_silgen_name("GetProcessForPID")
private func processSerialNumber(for processIdentifier: pid_t, _ serialNumber: UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus

enum WindowIdentity {
    static func identifier(of element: AXUIElement) -> CGWindowID? {
        var identifier: CGWindowID = 0
        guard axElementWindowIdentifier(element, &identifier) == .success, identifier != 0 else { return nil }
        return identifier
    }
}

struct SwitchableWindow {
    enum State: Equatable {
        case visible
        case otherSpace
        case hidden
        case minimized
    }

    let windowID: CGWindowID
    let processIdentifier: pid_t
    let element: AXUIElement?
    let title: String
    let applicationName: String
    let icon: NSImage?
    let state: State

    var isMinimized: Bool { state == .minimized }

    var displayTitle: String {
        title.isEmpty ? applicationName : title
    }

    func matches(_ query: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return applicationName.range(of: query, options: options) != nil || title.range(of: query, options: options) != nil
    }

    func inState(_ state: State) -> SwitchableWindow {
        SwitchableWindow(
            windowID: windowID,
            processIdentifier: processIdentifier,
            element: element,
            title: title,
            applicationName: applicationName,
            icon: icon,
            state: state
        )
    }

    func minimize() -> SwitchableWindow {
        guard let element else { return self }
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        return inState(.minimized)
    }

    func close() {
        guard let element else { return }
        var button: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXCloseButtonAttribute as CFString, &button) == .success,
              let button, CFGetTypeID(button) == AXUIElementGetTypeID() else { return }
        AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
    }

    func focus() {
        if state == .hidden {
            NSRunningApplication(processIdentifier: processIdentifier)?.unhide()
        }
        if isMinimized, let element {
            AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        let isFocused = WindowServerFocus.bringToFront(windowID: windowID, processIdentifier: processIdentifier)
        guard let element else {
            if !isFocused {
                NSRunningApplication(processIdentifier: processIdentifier)?.activate()
            }
            return
        }
        if !isFocused {
            let application = AXUIElementCreateApplication(processIdentifier)
            AXUIElementSetAttributeValue(application, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }
}

private enum WindowServerFocus {
    private typealias SetFrontProcess = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEventRecord = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError

    private static let userGeneratedMode: UInt32 = 0x200
    private static let eventRecordSize = 0xf8
    private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let setFrontProcess = function(named: "_SLPSSetFrontProcessWithOptions", as: SetFrontProcess.self)
    private static let postEventRecord = function(named: "SLPSPostEventRecordTo", as: PostEventRecord.self)

    static func bringToFront(windowID: CGWindowID, processIdentifier: pid_t) -> Bool {
        guard let setFrontProcess, let postEventRecord else {
            NSLog("Toolbelt: window server focus unavailable, falling back to accessibility")
            return false
        }
        var process = ProcessSerialNumber()
        guard processSerialNumber(for: processIdentifier, &process) == noErr else { return false }
        let result = setFrontProcess(&process, windowID, userGeneratedMode)
        guard result == .success else {
            NSLog("Toolbelt: window server focus failed for window \(windowID): \(result.rawValue)")
            return false
        }
        for phase: UInt8 in [0x01, 0x02] {
            var record = keyWindowRecord(windowID: windowID, phase: phase)
            _ = postEventRecord(&process, &record)
        }
        return true
    }

    private static func keyWindowRecord(windowID: CGWindowID, phase: UInt8) -> [UInt8] {
        var record = [UInt8](repeating: 0, count: eventRecordSize)
        record[0x04] = 0xf8
        record[0x08] = phase
        record[0x3a] = 0x10
        record.replaceSubrange(0x20..<0x30, with: repeatElement(0xff, count: 0x10))
        withUnsafeBytes(of: windowID.littleEndian) { record.replaceSubrange(0x3c..<0x40, with: $0) }
        return record
    }

    private static func function<Function>(named name: String, as type: Function.Type) -> Function? {
        guard let skyLight, let symbol = dlsym(skyLight, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}

enum WindowCatalog {
    private static let messagingTimeout: Float = 0.15
    private static let minimumSide: CGFloat = 60
    private static let minimumDistantSize = CGSize(width: 200, height: 150)

    static func windows(includingMinimized: Bool, includingOtherSpaces: Bool) -> [SwitchableWindow] {
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        let applications = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ownProcess && !$0.isTerminated
        }
        let onScreenOrder = onScreenWindowOrder()

        var perApplication = [[SwitchableWindow]](repeating: [], count: applications.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: applications.count) { index in
            let found = accessibilityWindows(of: applications[index])
            lock.lock()
            perApplication[index] = found
            lock.unlock()
        }

        let all = uniqueWindows(perApplication.flatMap { $0 })
        let visible = all
            .filter { !$0.isMinimized && onScreenOrder[$0.windowID] != nil }
            .sorted { (onScreenOrder[$0.windowID] ?? .max) < (onScreenOrder[$1.windowID] ?? .max) }
        let offScreen = all.filter { !$0.isMinimized && onScreenOrder[$0.windowID] == nil }
        let minimized = includingMinimized ? all.filter { $0.isMinimized } : []
        guard includingOtherSpaces else { return visible + minimized }
        let known = Set(all.map(\.windowID))
        let distant = distantWindows(of: applications, excluding: known)
        return visible + located(offScreen, among: applications) + distant + minimized
    }

    static func uniqueWindows(_ windows: [SwitchableWindow]) -> [SwitchableWindow] {
        var seen: Set<CGWindowID> = []
        return windows.filter { seen.insert($0.windowID).inserted }
    }

    private static func located(_ windows: [SwitchableWindow], among applications: [NSRunningApplication]) -> [SwitchableWindow] {
        let hiddenProcesses = Set(applications.filter(\.isHidden).map(\.processIdentifier))
        return windows.compactMap { window in
            if hiddenProcesses.contains(window.processIdentifier) {
                return window.inState(.hidden)
            }
            return WindowSpaces.isAssignedToSpace(window.windowID) ? window.inState(.otherSpace) : nil
        }
    }

    private static func distantWindows(of applications: [NSRunningApplication], excluding known: Set<CGWindowID>) -> [SwitchableWindow] {
        let applicationsByProcess = Dictionary(applications.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.compactMap { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  (window[kCGWindowIsOnscreen as String] as? Bool) != true,
                  ((window[kCGWindowAlpha as String] as? Double) ?? 0) > 0,
                  let identifier = window[kCGWindowNumber as String] as? CGWindowID, !known.contains(identifier),
                  let processIdentifier = window[kCGWindowOwnerPID as String] as? pid_t,
                  let application = applicationsByProcess[processIdentifier], !application.isHidden,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= minimumDistantSize.width, frame.height >= minimumDistantSize.height,
                  WindowSpaces.isAssignedToSpace(identifier) else { return nil }
            return SwitchableWindow(
                windowID: identifier,
                processIdentifier: processIdentifier,
                element: nil,
                title: window[kCGWindowName as String] as? String ?? "",
                applicationName: application.localizedName ?? "App",
                icon: application.icon,
                state: .otherSpace
            )
        }
    }

    static func frontWindowID(of processIdentifier: pid_t) -> CGWindowID? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.first {
            ($0[kCGWindowOwnerPID as String] as? pid_t) == processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0
        }?[kCGWindowNumber as String] as? CGWindowID
    }

    private static func onScreenWindowOrder() -> [CGWindowID: Int] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        var order: [CGWindowID: Int] = [:]
        for (index, window) in windows.enumerated() {
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let identifier = window[kCGWindowNumber as String] as? CGWindowID else { continue }
            order[identifier] = index
        }
        return order
    }

    private static func accessibilityWindows(of application: NSRunningApplication) -> [SwitchableWindow] {
        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(applicationElement, messagingTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(applicationElement, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return [] }
        let name = application.localizedName ?? "App"
        return elements.compactMap { element in
            AXUIElementSetMessagingTimeout(element, messagingTimeout)
            guard let identifier = WindowIdentity.identifier(of: element) else { return nil }
            let subrole = stringAttribute(element, kAXSubroleAttribute) ?? ""
            guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { return nil }
            let frame = frameOf(element)
            guard frame.width >= minimumSide, frame.height >= minimumSide else { return nil }
            return SwitchableWindow(
                windowID: identifier,
                processIdentifier: application.processIdentifier,
                element: element,
                title: stringAttribute(element, kAXTitleAttribute) ?? "",
                applicationName: name,
                icon: application.icon,
                state: boolAttribute(element, kAXMinimizedAttribute) ? .minimized : .visible
            )
        }
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func boolAttribute(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }

    private static func frameOf(_ element: AXUIElement) -> CGRect {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return .zero }
        var position = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }
}
