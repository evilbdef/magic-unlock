import Foundation
import Combine

class LockMonitor: ObservableObject {
    @Published var isLocked: Bool = false
    
    var onLockStateChanged: ((Bool) -> Void)?
    
    init() {
        setupNotifications()
    }
    
    private func setupNotifications() {
        let center = DistributedNotificationCenter.default()
        
        let lockNotifications = [
            "com.apple.screenIsLocked",
            "com.apple.lockcomplete",
            "com.apple.system.loginwindow.lock"
        ]
        
        let unlockNotifications = [
            "com.apple.screenIsUnlocked",
            "com.apple.system.loginwindow.unlock"
        ]
        
        for notification in lockNotifications {
            center.addObserver(forName: NSNotification.Name(notification),
                              object: nil,
                              queue: .main) { [weak self] _ in
                self?.isLocked = true
                UserDefaults.standard.set(true, forKey: "com.magicunlock.isLocked")
                self?.onLockStateChanged?(true)
                print("Screen Locked: \(notification)")
            }
        }
        
        for notification in unlockNotifications {
            center.addObserver(forName: NSNotification.Name(notification),
                              object: nil,
                              queue: .main) { [weak self] _ in
                self?.isLocked = false
                UserDefaults.standard.set(false, forKey: "com.magicunlock.isLocked")
                self?.onLockStateChanged?(false)
                print("Screen Unlocked: \(notification)")
            }
        }
    }
}
