// Read-only subset of KWWKComputerUseCore (EYHN, MIT), revision
// 5201e300ceb58f2aaf501b20477aff5a912efb9a. See KWWK-LICENSE.txt.
// Only window identity and accessibility data are needed for dictation.
#if !APPSTORE
    import ApplicationServices
    import CoreGraphics
    import Darwin
    import Foundation

    enum AXWindowIDResolver {
        private typealias AXUIElementGetWindowFn =
            @convention(c) (
                AXUIElement,
                UnsafeMutablePointer<CGWindowID>
            ) -> AXError

        private static let getWindowForAXElement: AXUIElementGetWindowFn? = {
            _ = dlopen(
                "/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices",
                RTLD_LAZY
            )
            guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow") else {
                return nil
            }
            return unsafeBitCast(symbol, to: AXUIElementGetWindowFn.self)
        }()

        static func cgWindowID(forAXWindow element: AXUIElement) -> CGWindowID? {
            guard let getWindowForAXElement else { return nil }
            var windowID: CGWindowID = 0
            guard getWindowForAXElement(element, &windowID) == .success, windowID != 0 else {
                return nil
            }
            return windowID
        }
    }

    func cuRawAttribute(_ element: AXUIElement, name: String) -> Any? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard error == .success else {
            return nil
        }
        return value
    }

    func cuAttribute<T>(_ element: AXUIElement, name: String) -> T? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard error == .success else {
            return nil
        }
        return value as? T
    }

    func cuBoolAttribute(_ element: AXUIElement, name: String) -> Bool? {
        cuAttribute(element, name: name) as Bool?
    }

    func cuTitle(_ element: AXUIElement) -> String {
        cuAttribute(element, name: kAXTitleAttribute as String) as String? ?? ""
    }

    func cuElements(from value: Any?) -> [AXUIElement] {
        guard let value else { return [] }
        if let element = cuAXElement(from: value) {
            return [element]
        }
        if CFGetTypeID(value as CFTypeRef) == CFArrayGetTypeID(),
            let children = value as? [AXUIElement]
        {
            return children
        }
        return []
    }

    func cuAXValue(from value: Any) -> AXValue? {
        guard CFGetTypeID(value as CFTypeRef) == AXValueGetTypeID() else {
            return nil
        }
        // CoreFoundation casts between CF object types are not meaningfully conditional in Swift.
        // The CFTypeID guard above is the runtime type check that makes this bridge safe.
        return (value as! AXValue)
    }

    func cuAXElement(from value: Any) -> AXUIElement? {
        guard CFGetTypeID(value as CFTypeRef) == AXUIElementGetTypeID() else {
            return nil
        }
        // CoreFoundation casts between CF object types are not meaningfully conditional in Swift.
        // The CFTypeID guard above is the runtime type check that makes this bridge safe.
        return (value as! AXUIElement)
    }

    func mergeAXWindowCandidates(
        listedWindows: [AXUIElement],
        focusedWindow: AXUIElement?,
        mainWindow: AXUIElement?
    ) -> [AXUIElement] {
        var merged: [AXUIElement] = []

        for candidate in listedWindows + [focusedWindow, mainWindow].compactMap(\.self) {
            if merged.contains(where: { CFEqual($0, candidate) }) {
                continue
            }
            merged.append(candidate)
        }

        return merged
    }

#endif
