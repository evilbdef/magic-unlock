import Foundation
import Vision

class GestureManager {
    static let shared = GestureManager()
    
    private init() {}
    
    /// Compares a live sequence of hand poses against recorded sequences using Dynamic Time Warping (DTW).
    func compare(sequence: [[VNHumanHandPoseObservation.JointName: CGPoint]], 
                 recordedSequences: [[ [VNHumanHandPoseObservation.JointName: CGPoint] ]]) -> Double {
        
        guard !sequence.isEmpty, !recordedSequences.isEmpty else { return 0.0 }
        
        // Normalize the live sequence first
        let normalizedLive = sequence.map { normalize($0) }
        
        var maxSimilarity = 0.0
        
        for recorded in recordedSequences {
            let normalizedRecorded = recorded.map { normalize($0) }
            let similarity = calculateDTWSimilarity(s1: normalizedLive, s2: normalizedRecorded)
            if similarity > maxSimilarity {
                maxSimilarity = similarity
            }
        }
        
        return maxSimilarity
    }
    
    /// DTW implementation to find the best alignment between two sequences
    private func calculateDTWSimilarity(s1: [[VNHumanHandPoseObservation.JointName: CGPoint]], 
                                      s2: [[VNHumanHandPoseObservation.JointName: CGPoint]]) -> Double {
        let n = s1.count
        let m = s2.count
        
        guard n > 0 && m > 0 else { return 0.0 }
        
        // DTW matrix initialization
        var dtw = Array(repeating: Array(repeating: Double.infinity, count: m + 1), count: n + 1)
        dtw[0][0] = 0
        
        for i in 1...n {
            for j in 1...m {
                let cost = frameDistance(s1[i-1], s2[j-1])
                dtw[i][j] = cost + min(dtw[i-1][j], dtw[i][j-1], dtw[i-1][j-1])
            }
        }
        
        // Final cost normalized by path length
        let finalCost = dtw[n][m] / Double(n + m)
        
        // Convert cost to similarity (0.0 to 1.0)
        // Heuristic: cost of 0.05 is roughly 90% similarity
        return max(0, 1.0 - (finalCost * 10.0))
    }
    
    private func frameDistance(_ f1: [VNHumanHandPoseObservation.JointName: CGPoint], 
                             _ f2: [VNHumanHandPoseObservation.JointName: CGPoint]) -> Double {
        var totalDistance = 0.0
        var count = 0
        
        // Use more joints for fine-grained recognition
        let jointGroups: [[VNHumanHandPoseObservation.JointName]] = [
            [.wrist],
            [.thumbTip, .thumbIP, .thumbMP, .thumbCMC],
            [.indexTip, .indexDIP, .indexPIP, .indexMCP],
            [.middleTip, .middleDIP, .middlePIP, .middleMCP],
            [.ringTip, .ringDIP, .ringPIP, .ringMCP],
            [.littleTip, .littleDIP, .littlePIP, .littleMCP]
        ]
        
        for group in jointGroups {
            for name in group {
                if let p1 = f1[name], let p2 = f2[name] {
                    totalDistance += hypot(p1.x - p2.x, p1.y - p2.y)
                    count += 1
                }
            }
        }
        
        return count > 0 ? totalDistance / Double(count) : 1.0
    }
    
    /// Normalizes a pose relative to the wrist and scales it
    func normalize(_ pose: [VNHumanHandPoseObservation.JointName: CGPoint]) -> [VNHumanHandPoseObservation.JointName: CGPoint] {
        guard let wrist = pose[.wrist] else { return pose }
        
        // Calculate scale based on index finger length to make it distance-invariant
        var scale = 1.0
        if let indexMCP = pose[.indexMCP], let indexTip = pose[.indexTip] {
            let len = hypot(indexTip.x - indexMCP.x, indexTip.y - indexMCP.y)
            if len > 0.01 {
                scale = 0.2 / len // Standardize hand size
            }
        }
        
        var normalized: [VNHumanHandPoseObservation.JointName: CGPoint] = [:]
        for (name, point) in pose {
            normalized[name] = CGPoint(x: (point.x - wrist.x) * scale, y: (point.y - wrist.y) * scale)
        }
        return normalized
    }
}
