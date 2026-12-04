@testable import Fislik
import UIKit
import XCTest

final class CapturedShotTests: XCTestCase {
    private func photo(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // Red marker in the top-left quarter to check orientation.
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        }
    }

    private func color(_ image: UIImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: -x, y: -(cg.height - 1 - y), width: cg.width, height: cg.height))
        return (px[0], px[1], px[2])
    }

    func testFullFrameKeepsSizeAndOrientation() {
        let out = CapturedShot.render(photo(width: 400, height: 600), corners: CapturedShot.fullFrame, quarterTurns: 0)
        XCTAssertEqual(out.size, CGSize(width: 400, height: 600))
        XCTAssertGreaterThan(color(out, x: 10, y: 10).r, 200)
        XCTAssertLessThan(color(out, x: 10, y: 10).g, 60)
        XCTAssertGreaterThan(color(out, x: 390, y: 590).g, 200)
    }

    func testCropToTopLeftQuarterIsRed() {
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0, y: 0.5)]
        let out = CapturedShot.render(photo(width: 400, height: 600), corners: corners, quarterTurns: 0)
        XCTAssertEqual(out.size.width, 200, accuracy: 2)
        XCTAssertEqual(out.size.height, 300, accuracy: 2)
        XCTAssertLessThan(color(out, x: 100, y: 150).g, 60)
    }

    func testQuarterTurnRotatesClockwise() {
        let out = CapturedShot.render(photo(width: 400, height: 600), corners: nil, quarterTurns: 1)
        XCTAssertEqual(out.size, CGSize(width: 600, height: 400))
        // Clockwise: the top-left marker moves to the top-right.
        XCTAssertLessThan(color(out, x: 590, y: 10).g, 60)
        XCTAssertGreaterThan(color(out, x: 10, y: 10).g, 200)
    }

    func testUprightDownscales() {
        let out = CapturedShot.upright(photo(width: 3000, height: 4000))!
        XCTAssertEqual(max(out.size.width, out.size.height), CapturedShot.maxDimension, accuracy: 1)
    }
}
