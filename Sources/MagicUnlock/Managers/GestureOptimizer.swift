import Foundation
import Vision

class GestureOptimizer {
    static let shared = GestureOptimizer()
    
    private init() {}
    
    /// Merges multiple recorded sequences into an optimized one.
    func optimize(sequences: [[ [VNHumanHandPoseObservation.JointName: CGPoint] ]]) -> [ [VNHumanHandPoseObservation.JointName: CGPoint] ] {
        guard !sequences.isEmpty else { return [] }
        if sequences.count == 1 { return sequences[0] }
        
        // Simple optimization: Average the frames
        // In a real scenario, we would use DTW to align sequences first.
        
        let minLength = sequences.map { $0.count }.min() ?? 0
        var optimizedSequence: [[VNHumanHandPoseObservation.JointName: CGPoint]] = []
        
        for i in 0..<minLength {
            var mergedFrame: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
            let jointNames: [VNHumanHandPoseObservation.JointName] = [.wrist, .thumbTip, .indexTip, .middleTip, .ringTip, .littleTip]
            
            for name in jointNames {
                var sumX = 0.0
                var sumY = 0.0
                var count = 0
                
                for sequence in sequences {
                    if let point = sequence[i][name] {
                        sumX += point.x
                        sumY += point.y
                        count += 1
                    }
                }
                
                if count > 0 {
                    mergedFrame[name] = CGPoint(x: sumX / Double(count), y: sumY / Double(count))
                }
            }
            optimizedSequence.append(mergedFrame)
        }
        
        return optimizedSequence
    }
}
