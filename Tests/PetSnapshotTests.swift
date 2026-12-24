import XCTest
@testable import Casita

final class PetSnapshotTests: XCTestCase {
    func testDemoDurationAndProgress() {
        XCTAssertEqual(PetSnapshot.duration(62), "1h 2m")
        XCTAssertEqual(PetSnapshot.duration(nil), "—")
        XCTAssertEqual(PetSnapshot.demo.activityProgress ?? 0, 0.8, accuracy: 0.001)
        XCTAssertEqual(PetSnapshot.demo.collarLightOn, false)
    }
    func testMissingValuesAndUnknownStateDecode() throws {
        let data = Data(#"{"name":"Wifi","source":"tractive","status":"unavailable","location":"unknown","charging":null,"collarLightOn":null,"liveTrackingOn":null,"powerSaving":null}"#.utf8)
        let result = try JSONDecoder().decode(PetSnapshot.self, from:data)
        XCTAssertNil(result.activityProgress)
        XCTAssertNil(result.collarLightOn)
        XCTAssertNil(result.liveTrackingOn)
        XCTAssertNil(result.batteryPercent)
    }
}
