import Foundation
import CoreGraphics

class UnlockService {
    static let shared = UnlockService()
    
    private let passwordKey = "com.magicunlock.systemPassword"
    
    private init() {}
    
    func savePassword(_ pass: String) {
        UserDefaults.standard.set(pass, forKey: passwordKey)
    }
    
    func getPassword() -> String? {
        return UserDefaults.standard.string(forKey: passwordKey)
    }
    
    func attemptUnlock(completion: @escaping (Bool) -> Void) {
        guard let password = getPassword(), !password.isEmpty else {
            print("No password saved. Cannot unlock.")
            completion(false)
            return
        }
        
        print("Attempting to unlock system by typing password...")
        
        // 1. Wake up the screen first
        let wakeProcess = Process()
        wakeProcess.launchPath = "/usr/bin/caffeinate"
        wakeProcess.arguments = ["-u", "-t", "1"]
        try? wakeProcess.run()
        
        // 2. Wait a bit for the login screen to be ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.simulateTyping(text: password)
            self.simulateReturnKey()
            completion(true)
        }
    }
    
    private func simulateTyping(text: String) {
        let source = CGEventSource(stateID: .combinedSessionState)
        
        for char in text {
            // This is a simplified version. For a robust implementation, 
            // you'd need to map characters to keycodes.
            // Using CGEvent(keyboardEventSource:virtualKey:keyDown:) with ASCII keycodes
            // or postKeyboardEvent (deprecated but sometimes easier for simple ASCII).
            
            // For now, let's use the post methods or events
            if let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
                // Use the convenience method to set the string
                var utf16Chars = Array(String(char).utf16)
                event.keyboardSetUnicodeString(stringLength: utf16Chars.count, unicodeString: &utf16Chars)
                event.post(tap: .cghidEventTap)
            }
            
            if let eventUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                var utf16Chars = Array(String(char).utf16)
                eventUp.keyboardSetUnicodeString(stringLength: utf16Chars.count, unicodeString: &utf16Chars)
                eventUp.post(tap: .cghidEventTap)
            }
            
            Thread.sleep(forTimeInterval: 0.05) // Small delay between keys
        }
    }
    
    private func simulateReturnKey() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let returnKey: CGKeyCode = 0x24 // Virtual keycode for Return
        
        if let eventDown = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: true) {
            eventDown.post(tap: .cghidEventTap)
        }
        
        if let eventUp = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: false) {
            eventUp.post(tap: .cghidEventTap)
        }
    }
}
