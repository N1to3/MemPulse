import Foundation
import Carbon

@MainActor
public final class GlobalHotKeyManager {
    public static let shared = GlobalHotKeyManager()

    public var onTogglePanel: (() -> Void)?
    public var onSmartClean: (() -> Void)?

    private var eventHandlerRef: EventHandlerRef?
    private var toggleHotKeyRef: EventHotKeyRef?
    private var cleanHotKeyRef: EventHotKeyRef?
    private var isRegistered = false

    private static let signature: OSType = 0x4D504C53 // 'MPLS'
    private static let toggleID: UInt32 = 1
    private static let cleanID: UInt32 = 2

    private init() {}

    public func setEnabled(_ enabled: Bool) {
        // Avoid registering global system hotkeys inside unit test runners
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return
        }
        if enabled {
            registerIfNeeded()
        } else {
            unregister()
        }
    }

    private func registerIfNeeded() {
        guard !isRegistered else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr, hotKeyID.signature == GlobalHotKeyManager.signature else {
                    return OSStatus(eventNotHandledErr)
                }

                let id = hotKeyID.id
                Task { @MainActor in
                    if id == GlobalHotKeyManager.toggleID {
                        GlobalHotKeyManager.shared.onTogglePanel?()
                    } else if id == GlobalHotKeyManager.cleanID {
                        GlobalHotKeyManager.shared.onSmartClean?()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        guard status == noErr else { return }

        let modifiers = UInt32(cmdKey | optionKey)

        // Option + Command + M (kVK_ANSI_M = 0x2E = 46)
        let toggleKeyID = EventHotKeyID(signature: Self.signature, id: Self.toggleID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_M),
            modifiers,
            toggleKeyID,
            GetApplicationEventTarget(),
            0,
            &toggleHotKeyRef
        )

        // Option + Command + K (kVK_ANSI_K = 0x28 = 40)
        let cleanKeyID = EventHotKeyID(signature: Self.signature, id: Self.cleanID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_K),
            modifiers,
            cleanKeyID,
            GetApplicationEventTarget(),
            0,
            &cleanHotKeyRef
        )

        isRegistered = true
    }

    public func unregister() {
        if let ref = toggleHotKeyRef {
            UnregisterEventHotKey(ref)
            toggleHotKeyRef = nil
        }
        if let ref = cleanHotKeyRef {
            UnregisterEventHotKey(ref)
            cleanHotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        isRegistered = false
    }
}
