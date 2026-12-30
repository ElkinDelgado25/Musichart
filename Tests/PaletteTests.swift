import XCTest
@testable import MusichartCore

final class PaletteTests: XCTestCase {
    private func image(_ colors: [(UInt8, UInt8, UInt8, Int)]) -> [UInt8] {
        colors.flatMap { r, g, b, count in Array(repeating: [r, g, b, 255], count: count).flatMap { $0 } }
    }

    func testPicksDominantColorWithReadableContrast() throws {
        let yellow = try XCTUnwrap(Palette.accent(pixels: image([(250, 220, 40, 300), (20, 20, 20, 200), (30, 60, 200, 60)])))
        XCTAssertGreaterThan(yellow.red, yellow.blue)
        XCTAssertGreaterThanOrEqual(yellow.contrastWithWhite, 4.5)
        let blue = try XCTUnwrap(Palette.accent(pixels: image([(30, 60, 200, 400), (255, 255, 255, 400)])))
        XCTAssertGreaterThan(blue.blue, blue.red)
    }

    func testGrayCoversHaveNoAccent() {
        XCTAssertNil(Palette.accent(pixels: image([(128, 128, 128, 500), (250, 250, 250, 76)])))
        XCTAssertNil(Palette.accent(pixels: []))
    }
}
