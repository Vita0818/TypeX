import AppKit
import Carbon.HIToolbox

extension Shortcut {
    static let choices: [Shortcut] = [
        Shortcut(),
        Shortcut(code: 47, flags: 2048, symbol: "."),
        Shortcut(code: 47, flags: 256 + 512, symbol: "."),
        Shortcut(code: 2, flags: 4096 + 2048, symbol: "D"),
        Shortcut(code: 49, flags: 4096 + 2048, symbol: "空格"),
    ]
}

// Carbon reserves only the selected combination. No global keystroke monitor.
@MainActor
final class HotKey {
    private var key: EventHotKeyRef?
    private var escape: EventHotKeyRef?
    private var listener: EventHandlerRef?
    private var pressed = false
    private static weak var instance: HotKey?
    static let signature: OSType = 0x5459_5831
    var didToggle: (() -> Void)?
    var didCancel: (() -> Void)?

    init() {
        Self.instance = self
        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard
                    GetEventParameter(
                        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr
                else { return OSStatus(eventNotHandledErr) }
                let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                let signature = id.signature
                let number = id.id
                return MainActor.assumeIsolated {
                    guard signature == HotKey.signature, let handler = HotKey.instance else {
                        return OSStatus(eventNotHandledErr)
                    }
                    if number == 2 {
                        if down { handler.didCancel?() }
                    } else if down && !handler.pressed {
                        handler.pressed = true
                        handler.didToggle?()
                    } else if !down {
                        handler.pressed = false
                    }
                    return noErr
                }
            }, 2, &specs, nil, &listener)
    }
    func register(_ choice: Shortcut) -> Bool {
        unbind()
        guard listener != nil else { return false }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        return RegisterEventHotKey(choice.code, choice.flags, id, GetApplicationEventTarget(), 0, &key) == noErr
    }
    func escapeEnabled(_ enabled: Bool) {
        if enabled && escape == nil {
            let id = EventHotKeyID(signature: Self.signature, id: 2)
            RegisterEventHotKey(UInt32(kVK_Escape), 0, id, GetApplicationEventTarget(), 0, &escape)
        } else if !enabled, let ref = escape {
            UnregisterEventHotKey(ref)
            escape = nil
        }
    }
    func unbind() {
        if let ref = key {
            UnregisterEventHotKey(ref)
            key = nil
        }
        pressed = false
    }
    func close() {
        escapeEnabled(false)
        unbind()
        if let listener {
            RemoveEventHandler(listener)
            self.listener = nil
        }
    }
}
