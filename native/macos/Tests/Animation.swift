import AppKit

extension Preview {
    // Some SVG decoders accept a file while ignoring its clip paths. Catch
    // three complete birds layered on top of one another, even at rest.
    func checkMark() throws {
        let pixels = try Bird.images.map { image -> Double in
            guard let data = image.tiffRepresentation,
                  let raster = NSBitmapImageRep(data:data) else { throw Failure(expected:"logo raster") }
            var ink = 0.0
            for y in 0..<raster.pixelsHigh {
                for x in 0..<raster.pixelsWide {
                    ink += Double(raster.colorAt(x:x, y:y)?.alphaComponent ?? 0)
                }
            }
            return ink
        }
        let total = pixels.dropFirst().reduce(0.0, +)
        guard pixels.count == 4, pixels[0] > 0,
              pixels.dropFirst().allSatisfy({ $0 > 0 && $0 < pixels[0] }),
              abs(total / pixels[0] - 1) < 0.10 else {
            throw Failure(expected:"separate body, tail and wing, got \(pixels)")
        }
        for sequence in [Bird.wing, Bird.tail, Bird.body] {
            for (progress, angle) in sequence {
                guard abs(Bird.angle(progress, sequence).degrees - angle) < 0.001 else {
                    throw Failure(expected:"logo keyframe at \(progress)")
                }
            }
        }
        print("PASS bird silhouette, three masks and keyframes")
    }
}
