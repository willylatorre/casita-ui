import XCTest
@testable import Casita

final class HomeMetadataTests: XCTestCase {
    @MainActor
    func testRoomCreationRenameAndDeviceAssignment() async throws {
        let store = Household()
        let id = "light.living_room"
        let original = try XCTUnwrap(store.device(id))
        try await store.saveRoom(id: "kitchen", name: "  Kitchen  ")
        XCTAssertEqual(store.room("kitchen"), "Kitchen")
        try await store.saveRoom(id: "kitchen", name: "Dining room")
        XCTAssertEqual(store.home.rooms.filter { $0.id == "kitchen" }.count, 1)
        XCTAssertEqual(store.room("kitchen"), "Dining room")
        try await store.saveDevicePreferences(id: id, name: "  Pendant  ", roomID: "kitchen")
        let edited = try XCTUnwrap(store.device(id))
        XCTAssertEqual(edited.title, "Pendant")
        XCTAssertEqual(edited.roomId, "kitchen")
        XCTAssertEqual(edited.on, original.on)
        XCTAssertEqual(edited.brightness, original.brightness)
        XCTAssertEqual(edited.favorite, original.favorite)
        try await store.saveDevicePreferences(id: id, name: "", roomID: nil)
        let reset = try XCTUnwrap(store.device(id))
        XCTAssertEqual(reset.title, original.name)
        XCTAssertNil(reset.roomId)
    }

    @MainActor
    func testInvalidMetadataDoesNotMutateDemoCatalog() async throws {
        let store = Household()
        let count = store.home.rooms.count
        let original = store.device("light.living_room")
        do {
            try await store.saveRoom(id: "new", name: " ")
            XCTFail("Empty room name should fail")
        } catch {}
        do {
            try await store.saveRoom(id: "ROOM", name: "Invalid ID")
            XCTFail("Invalid room identifier should fail")
        } catch {}
        do {
            try await store.saveDevicePreferences(id: "light.living_room", name: "New", roomID: "missing")
            XCTFail("Unknown room should fail")
        } catch {}
        do {
            try await store.saveDevicePreferences(id: "light.living_room", name: String(repeating: "x", count: 81), roomID: nil)
            XCTFail("Oversized display name should fail")
        } catch {}
        XCTAssertEqual(store.home.rooms.count, count)
        XCTAssertEqual(store.device("light.living_room"), original)
        XCTAssertFalse(store.metadataBusy)
    }
}
