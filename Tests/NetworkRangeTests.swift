import XCTest
@testable import MusichartCore

final class NetworkRangeTests: XCTestCase {
    func testOnlyTheRequestedBytesCanExtendTheFile() {
        XCTAssertEqual(Network.rangeTotal("bytes 4-7/8", start: 4, count: 4, expecting: 8), 8)
        XCTAssertNil(Network.rangeTotal("bytes 0-3/8", start: 4, count: 4, expecting: 8))
        XCTAssertNil(Network.rangeTotal("bytes 4-7/9", start: 4, count: 4, expecting: 8))
        XCTAssertNil(Network.rangeTotal("bytes 4-7/8", start: 4, count: 3, expecting: 8))
        XCTAssertNil(Network.rangeTotal("bytes 4-8/8", start: 4, count: 5, expecting: 8))
    }
}
