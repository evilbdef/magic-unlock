import SwiftUI
import AVFoundation

struct ContentView: View {
    @EnvironmentObject var lockMonitor: LockMonitor
    @EnvironmentObject var cameraManager: CameraManager
    
    @State private var password: String = UnlockService.shared.getPassword() ?? ""
    @State private var showPassword = false
    
    var body: some View {
        VStack(spacing: 20) {
            headerView
            
            HStack(alignment: .top, spacing: 20) {
                VStack {
                    ZStack {
                        CameraPreview(cameraManager: cameraManager)
                            .frame(width: 400, height: 300)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(cameraManager.isRecording ? Color.red : Color.blue, lineWidth: 2)
                            )
                        
                        if cameraManager.isRecording {
                            recordingOverlay
                        }
                    }
                    
                    controlsView
                }
                
                settingsView
            }
            
            statusView
        }
        .padding()
        .frame(width: 750, height: 600)
        .onAppear {
            print("ContentView 已加载，启动摄像头...")
            cameraManager.startCamera()
        }
    }
    
    var settingsView: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("设置")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 5) {
                Text("系统密码")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                HStack {
                    if showPassword {
                        TextField("输入密码", text: $password)
                            .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField("输入密码", text: $password)
                            .textFieldStyle(.roundedBorder)
                    }
                    
                    Button(action: { showPassword.toggle() }) {
                        Image(systemName: showPassword ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.plain)
                }
            }
            
            VStack(alignment: .leading, spacing: 5) {
                Text("录制时长: \(Int(cameraManager.recordingDuration)) 秒")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Slider(value: $cameraManager.recordingDuration, in: 1...10, step: 1)
            }
            
            VStack(alignment: .leading, spacing: 5) {
                Text("解锁阈值: \(Int(cameraManager.unlockThreshold * 100))%")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Slider(value: $cameraManager.unlockThreshold, in: 0.1...0.9, step: 0.05)
            }
            
            VStack(spacing: 10) {
                Button(action: {
                    UnlockService.shared.savePassword(password)
                    // 隐藏窗口到菜单栏（使用 orderOut 而不是 close）
                    if let window = NSApp.windows.first(where: { $0.isVisible }) {
                        window.orderOut(nil)
                        // 手动触发一次状态更新以关闭摄像头
                        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
                    }
                }) {
                    Text("保存并隐藏")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            
            Text("提示：保存后应用将进入后台，仅在锁屏时自动开启摄像头。")
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            Spacer()
        }
        .padding()
        .frame(width: 250)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(12)
    }
    
    var headerView: some View {
        VStack {
            Text("Magic Unlock")
                .font(.largeTitle)
                .bold()
            Text("使用手势解锁你的 Mac")
                .foregroundColor(.secondary)
        }
    }
    
    var recordingOverlay: some View {
        VStack {
            Spacer()
            HStack {
                Circle()
                    .fill(Color.red)
                    .frame(width: 10, height: 10)
                Text("正在录制 (\(Int(cameraManager.recordingDuration))秒)...")
                    .foregroundColor(.white)
                    .bold()
            }
            .padding()
            .background(Color.black.opacity(0.6))
            .cornerRadius(20)
            .padding(.bottom, 20)
        }
    }
    
    var controlsView: some View {
        HStack(spacing: 20) {
            Button(action: {
                cameraManager.startRecording()
            }) {
                Label("录制手势", systemImage: "record.circle")
            }
            .disabled(cameraManager.isRecording)
            .buttonStyle(.borderedProminent)
            
            Button(action: {
                cameraManager.clearRecordings()
            }) {
                Label("清除录制", systemImage: "trash")
            }
            .disabled(cameraManager.isRecording || cameraManager.getRecordedSequencesCount() == 0)
            .buttonStyle(.bordered)
        }
    }
    
    var statusView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack {
                Text("系统状态:")
                Text(lockMonitor.isLocked ? "已锁屏" : "未锁屏")
                    .foregroundColor(lockMonitor.isLocked ? .red : .green)
                    .bold()
            }
            
            HStack {
                Text("已录制次数:")
                Text("\(cameraManager.getRecordedSequencesCount())")
                    .bold()
            }
            
            HStack {
                Text("当前匹配度:")
                ProgressView(value: cameraManager.currentSimilarity, total: 1.0)
                    .frame(width: 200)
                Text("\(Int(cameraManager.currentSimilarity * 100))%")
                    .bold()
            }
            
            Text("匹配度达到 \(Int(cameraManager.unlockThreshold * 100))% 即可自动解锁")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct CameraPreview: NSViewRepresentable {
    @ObservedObject var cameraManager: CameraManager
    
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let previewLayer = AVCaptureVideoPreviewLayer()
        previewLayer.videoGravity = .resizeAspectFill
        view.layer = previewLayer
        view.wantsLayer = true
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        if let layer = nsView.layer as? AVCaptureVideoPreviewLayer {
            if layer.session != cameraManager.captureSession {
                layer.session = cameraManager.captureSession
            }
        }
    }
}
