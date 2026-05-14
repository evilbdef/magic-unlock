import AVFoundation
import Vision
import Combine
import SwiftUI

struct CodablePoint: Codable {
    let x: Double
    let y: Double
    
    init(_ point: CGPoint) {
        self.x = point.x
        self.y = point.y
    }
    
    var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }
}

class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var isCameraRunning = false
    @Published var detectedHandPose: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
    
    var captureSession: AVCaptureSession?
    private let videoOutput = AVCaptureVideoDataOutput()
    private let visionQueue = DispatchQueue(label: "com.magicunlock.visionQueue")
    
    // For Recording
    @Published var isRecording = false
    @Published var recordingDuration: Double = 3.0 {
        didSet {
            UserDefaults.standard.set(recordingDuration, forKey: "com.magicunlock.recordingDuration")
        }
    }
    @Published var unlockThreshold: Double = 0.5 {
        didSet {
            UserDefaults.standard.set(unlockThreshold, forKey: "com.magicunlock.unlockThreshold")
        }
    }
    private var recordedSequences: [[ [VNHumanHandPoseObservation.JointName: CGPoint] ]] = []
    private var optimizedSequence: [[VNHumanHandPoseObservation.JointName: CGPoint]] = []
    private var currentRecordingSequence: [[VNHumanHandPoseObservation.JointName: CGPoint]] = []
    private var recordingTimer: Timer?
    
    @Published var currentSimilarity: Double = 0.0
    private var liveSequence: [[VNHumanHandPoseObservation.JointName: CGPoint]] = []
    private let maxLiveSequenceFrames = 60 // Roughly 2 seconds of gesture for faster comparison
    private var isComparing = false // Flag to prevent concurrent comparisons
    
    override init() {
        super.init()
        loadSettings()
        checkCameraPermission()
    }
    
    private func loadSettings() {
        // Load recording duration
        if let savedDuration = UserDefaults.standard.object(forKey: "com.magicunlock.recordingDuration") as? Double {
            self.recordingDuration = savedDuration
        }
        
        // Load unlock threshold
        if let savedThreshold = UserDefaults.standard.object(forKey: "com.magicunlock.unlockThreshold") as? Double {
            self.unlockThreshold = savedThreshold
        }
        
        // Load optimized sequence
        if let data = UserDefaults.standard.data(forKey: "com.magicunlock.optimizedSequence") {
            do {
                let decoded = try JSONDecoder().decode([[String: CodablePoint]].self, from: data)
                self.optimizedSequence = decoded.map { frame in
                    var newFrame: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
                    for (key, point) in frame {
                        let jointName = VNHumanHandPoseObservation.JointName(rawValue: VNRecognizedPointKey(rawValue: key))
                        newFrame[jointName] = point.cgPoint
                    }
                    return newFrame
                }
                print("已加载保存的手势数据")
            } catch {
                print("加载手势数据失败: \(error)")
            }
        }
    }
    
    private func saveOptimizedSequence() {
        let serializable = optimizedSequence.map { frame in
            var newFrame: [String: CodablePoint] = [:]
            for (joint, point) in frame {
                newFrame[joint.rawValue.rawValue] = CodablePoint(point)
            }
            return newFrame
        }
        
        do {
            let data = try JSONEncoder().encode(serializable)
            UserDefaults.standard.set(data, forKey: "com.magicunlock.optimizedSequence")
            print("手势数据已保存")
        } catch {
            print("保存手势数据失败: \(error)")
        }
    }
    
    func checkCameraPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    DispatchQueue.main.async {
                        self.setupCamera()
                    }
                }
            }
        default:
            print("Camera access denied")
        }
    }
    
    private func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession?.sessionPreset = .vga640x480
        
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device) else {
            return
        }
        
        if captureSession?.canAddInput(input) == true {
            captureSession?.addInput(input)
        }
        
        videoOutput.setSampleBufferDelegate(self, queue: visionQueue)
        if captureSession?.canAddOutput(videoOutput) == true {
            captureSession?.addOutput(videoOutput)
        }
    }
    
    func startCamera() {
        guard !isCameraRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            self.captureSession?.startRunning()
            DispatchQueue.main.async {
                self.isCameraRunning = true
            }
        }
    }
    
    func stopCamera() {
        guard isCameraRunning else { return }
        captureSession?.stopRunning()
        isCameraRunning = false
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else {
                return
            }
            
            let joints = try observation.recognizedPoints(.all)
            var pose: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
            
            // Map all available joints for fine-grained recognition
            for (name, point) in joints {
                if point.confidence > 0.1 { // Lower confidence threshold to capture more detail
                    pose[name] = CGPoint(x: point.location.x, y: point.location.y)
                }
            }
            
            DispatchQueue.main.async {
                self.detectedHandPose = pose
                
                if self.isRecording {
                    self.currentRecordingSequence.append(pose)
                } else {
                    // Update live sequence for comparison
                    self.liveSequence.append(pose)
                    if self.liveSequence.count > self.maxLiveSequenceFrames {
                        self.liveSequence.removeFirst()
                    }
                    
                    // Compare if we have recorded sequences and not already comparing
                    if !self.optimizedSequence.isEmpty && !self.isComparing {
                        self.isComparing = true
                        
                        let currentLive = self.liveSequence
                        let template = self.optimizedSequence
                        
                        DispatchQueue.global(qos: .userInteractive).async {
                            let similarity = GestureManager.shared.compare(
                                sequence: currentLive,
                                recordedSequences: [template]
                            )
                            
                            DispatchQueue.main.async {
                                self.currentSimilarity = similarity
                                 self.isComparing = false
                                 
                                 if similarity >= self.unlockThreshold {
                                     // 仅在系统锁屏时触发解锁逻辑
                                     if self.isSystemLocked() {
                                         self.triggerUnlock()
                                     } else {
                                         // 设置界面仅显示匹配度，不执行解锁
                                         print("匹配度达标: \(Int(similarity * 100))%，系统未锁屏，跳过解锁动作。")
                                     }
                                 }
                            }
                        }
                    }
                }
            }
            
        } catch {
            print("Vision error: \(error)")
        }
    }

    private func isSystemLocked() -> Bool {
        // 通过查询窗口层级或特定系统状态来辅助判断
        // 这里的逻辑与 LockMonitor 同步
        return UserDefaults.standard.bool(forKey: "com.magicunlock.isLocked")
    }

    private func triggerUnlock() {
        // Debounce or prevent multiple triggers
        guard isCameraRunning else { return }
        print("Gesture matched! Similarity: \(currentSimilarity)")
        
        UnlockService.shared.attemptUnlock { success in
            if success {
                print("System Unlocked Successfully")
                // Maybe stop camera or show success UI
            }
        }
    }
    
    // MARK: - Recording Logic
    
    func startRecording() {
        isRecording = true
        currentRecordingSequence = []
        
        // Use custom recording duration
        recordingTimer = Timer.scheduledTimer(withTimeInterval: recordingDuration, repeats: false) { _ in
            self.stopRecording()
        }
    }
    
    func stopRecording() {
        isRecording = false
        recordingTimer?.invalidate()
        recordingTimer = nil
        
        if !currentRecordingSequence.isEmpty {
            let sequenceToProcess = currentRecordingSequence
            recordedSequences.append(sequenceToProcess)
            
            // Move optimization to background thread to prevent UI hang
            DispatchQueue.global(qos: .userInitiated).async {
                let optimized = GestureOptimizer.shared.optimize(sequences: self.recordedSequences)
                DispatchQueue.main.async {
                    self.optimizedSequence = optimized
                    self.saveOptimizedSequence() // 保存到本地
                    print("Recording finished. Total recordings: \(self.recordedSequences.count), Frames: \(sequenceToProcess.count)")
                }
            }
        }
    }
    
    func getRecordedSequencesCount() -> Int {
        return recordedSequences.count
    }
    
    func clearRecordings() {
        recordedSequences = []
        optimizedSequence = []
        currentSimilarity = 0.0
        UserDefaults.standard.removeObject(forKey: "com.magicunlock.optimizedSequence")
    }
    
    // TODO: Implement comparison algorithm
}
