import SwiftUI

@main
struct MagicUnlockApp: App {
    @StateObject private var lockMonitor = LockMonitor()
    @StateObject private var cameraManager = CameraManager()
    
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(lockMonitor)
                .environmentObject(cameraManager)
                .onAppear {
                    setupCameraLogic()
                }
        }
        .windowStyle(.hiddenTitleBar)
    }
    
    private func setupCameraLogic() {
        // 初始状态
        updateCameraState()
        
        // 监听锁屏状态变化
        lockMonitor.onLockStateChanged = { _ in
            updateCameraState()
        }
        
        // 监听窗口显示隐藏（通过 AppDelegate 辅助）
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            updateCameraState()
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
            updateCameraState()
        }
    }
    
    private func updateCameraState() {
        // 检查是否有任何可见窗口
        let hasVisibleWindows = NSApp.windows.contains { $0.isVisible }
        
        if lockMonitor.isLocked || hasVisibleWindows {
            print("开启摄像头: 锁屏=\(lockMonitor.isLocked), 窗口可见=\(hasVisibleWindows)")
            cameraManager.startCamera()
        } else {
            print("关闭摄像头: 系统未锁屏且无可见窗口")
            cameraManager.stopCamera()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        
        if let window = NSApp.windows.first {
            window.makeKeyAndOrderFront(nil)
        }
    }
    
    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "hand.raised.fill", accessibilityDescription: "Magic Unlock")
            button.action = #selector(menuBarClicked)
            button.target = self
        }
        
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "打开设置", action: #selector(showSettings), keyEquivalent: "s"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(terminate), keyEquivalent: "q"))
        statusItem?.menu = menu
    }
    
    @objc func menuBarClicked() {
        // 如果需要点击图标直接打开
        showSettings()
    }
    
    @objc func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        
        // 尝试找到主窗口并显示
        if let window = NSApp.windows.first(where: { $0.canBecomeKey }) {
            window.makeKeyAndOrderFront(nil)
            // 触发摄像头开启逻辑
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        }
    }
    
    @objc func terminate() {
        NSApplication.shared.terminate(nil)
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 点击关闭按钮不退出应用，而是隐藏到菜单栏
        return false
    }
}
