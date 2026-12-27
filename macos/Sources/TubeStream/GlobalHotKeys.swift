import Cocoa
import Carbon

@MainActor
final class GlobalHotKeys {
    static let shared = GlobalHotKeys()

    var onTogglePlayPause: (() -> Void)?
    var onNextTrack: (() -> Void)?
    var onPreviousTrack: (() -> Void)?
    var onToggleWindow: (() -> Void)?

    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var eventHandlerRef: EventHandlerRef?

    private enum HotKeyID: UInt32 {
        case playPause = 1
        case nextTrack = 2
        case prevTrack = 3
        case toggleWindow = 4
    }

    func registerAll() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, _ in
            var hkID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            guard status == noErr else { return noErr }
            let idVal = hkID.id
            MainActor.assumeIsolated {
                GlobalHotKeys.shared.handleHotKey(id: idVal)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        let ctrlOpt = UInt32(controlKey | optionKey)
        register(keyCode: UInt32(kVK_Space), modifiers: ctrlOpt, id: .playPause)
        register(keyCode: UInt32(kVK_RightArrow), modifiers: ctrlOpt, id: .nextTrack)
        register(keyCode: UInt32(kVK_LeftArrow), modifiers: ctrlOpt, id: .prevTrack)
        register(keyCode: UInt32(kVK_ANSI_T), modifiers: ctrlOpt, id: .toggleWindow)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref = ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: HotKeyID) {
        let signature: OSType = 0x5453544D // 'TSTM'
        let hotKeyID = EventHotKeyID(signature: signature, id: id.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            hotKeyRefs.append(ref)
        }
    }

    private func handleHotKey(id: UInt32) {
        guard let hk = HotKeyID(rawValue: id) else { return }
        switch hk {
        case .playPause: onTogglePlayPause?()
        case .nextTrack: onNextTrack?()
        case .prevTrack: onPreviousTrack?()
        case .toggleWindow: onToggleWindow?()
        }
    }
}
