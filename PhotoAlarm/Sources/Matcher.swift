import UIKit
import Vision

/// Compares a morning photo with the setup photos, on the phone itself (no internet).
enum Matcher {
    static func featurePrint(_ image: UIImage) throws -> VNFeaturePrintObservation {
        guard let cg = image.cgImage else { throw NSError(domain: "Matcher", code: 1) }
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation(image.imageOrientation))
        try handler.perform([request])
        guard let observation = request.results?.first else { throw NSError(domain: "Matcher", code: 2) }
        return observation
    }

    static func archive(_ o: VNFeaturePrintObservation) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: o, requiringSecureCoding: true)
    }

    static func unarchive(_ d: Data) -> VNFeaturePrintObservation? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: d)
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Double {
        var d: Float = 0
        try? a.computeDistance(&d, to: b)
        return Double(d)
    }

    /// How different may a morning photo be? A bit more than the setup photos differ from each other.
    static func calibrate(_ prints: [VNFeaturePrintObservation]) -> Double {
        var widest = 0.0
        for i in 0..<prints.count {
            for j in (i + 1)..<prints.count {
                widest = max(widest, distance(prints[i], prints[j]))
            }
        }
        return min(max(widest * 1.3, 0.45), 1.0)
    }

    /// Distance from the photo to the closest setup photo (smaller = more alike).
    static func bestDistance(_ image: UIImage, to object: TargetObject) -> Double? {
        guard let fp = try? featurePrint(image) else { return nil }
        let refs = object.prints.compactMap(unarchive)
        return refs.map { distance(fp, $0) }.min()
    }

    /// True when Apple's animal detector finds a cat.
    static func hasCat(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let request = VNRecognizeAnimalsRequest()
        try? VNImageRequestHandler(cgImage: cg, orientation: orientation(image.imageOrientation)).perform([request])
        return (request.results ?? []).contains { obs in
            obs.labels.contains { $0.identifier == VNAnimalIdentifier.cat.rawValue && $0.confidence > 0.5 }
        }
    }

    static func thumbnail(_ image: UIImage) -> Data? {
        let side: CGFloat = 240
        let scale = side / max(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.jpegData(compressionQuality: 0.7)
    }

    static func orientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
