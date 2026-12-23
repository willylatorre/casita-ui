import SwiftUI

extension Catalog {
    static var demo: Catalog {
        let rooms = [Room(id:"living",name:"Living room"), Room(id:"bedroom",name:"Bedroom"),
                     Room(id:"office",name:"Office"), Room(id:"entry",name:"Entry"), Room(id:"laundry",name:"Laundry")]
        var devices = [
            Device(id:"light.living_room", name:"Floor lamp", kind:"light", available:true, on:true, brightness:65, roomId:"living", favorite:true, capabilities:["power","brightness","color"],color:"#ffd6a3"),
            Device(id:"media_player.lg_tv", name:"LG TV", kind:"media", available:true, on:false, roomId:"living", favorite:true, capabilities:["power","playback"],playing:false),
            Device(id:"media_player.apple_tv", name:"Apple TV", kind:"media", available:true, on:false, roomId:"living", capabilities:["power","playback"],playing:false),
            Device(id:"camera.petcube", name:"Petcube", kind:"camera", available:true, roomId:"living"),
            Device(id:"light.bedroom", name:"Bedside lamp",kind:"light",available:true,on:false,brightness:40,roomId:"bedroom",capabilities:["power","brightness","color"]),
            Device(id:"climate.midea_ac", name:"Midea AC",kind:"climate",available:false,on:false,roomId:"bedroom",capabilities:["power","climate"],targetC:23,mode:"cool",fan:"auto"),
            Device(id:"switch.desk_lamp",name:"Desk lamp",kind:"switch",available:true,on:true,roomId:"office",capabilities:["power"]),
            Device(id:"event.blink_doorbell",name:"Front door",kind:"doorbell",available:true,roomId:"entry",motion:false),
            Device(id:"sensor.samsung_laundry",name:"Washer",kind:"laundry",available:true,roomId:"laundry",status:"running",remainingMinutes:35)
        ]
        for room in ["living","bedroom"] {
            let prefix = room == "living" ? "living_room" : room
            for kind in ["temperature","humidity","battery"] {
                let first = room == "living"
                let value: Double = kind == "temperature" ? (first ? 21.4 : 20.2) : kind == "humidity" ? (first ? 43 : 47) : (first ? 96 : 91)
                devices.append(Device(id:"sensor.\(prefix)_\(kind)", name:kind.capitalized,kind:kind,available:true,value:value,unit:kind == "temperature" ? "°C" : "%",roomId:room))
            }
        }
        return Catalog(rooms:rooms,devices:devices)
    }
}

@MainActor @Observable final class Household {
    var home = Catalog.demo
    var mode = "demo"
    var error: String?
    var busy = Set<String>()
    var rules: [Rule] = []
    var session = UUID()
    private(set) var api: CasitaAPI?
    private var revision = 0
    private let vault = CredentialVault()
    private(set) var connecting = false
    private(set) var metadataBusy = false
    private(set) var savedAddress: String?
    private(set) var hasSavedConnection = false
    var demo: Bool { api == nil }
    var canAutomate: Bool { demo || mode == "simulator" }
    var temperatures: [Device] { home.devices.filter { $0.kind == "temperature" } }
    func device(_ id: String) -> Device? { home.devices.first { $0.id == id } }
    func room(_ id: String?) -> String { home.rooms.first { $0.id == id }?.name ?? "Unassigned" }
    func connect(_ address: String, _ token: String) async throws {
        guard !connecting else { throw APIError("Connection in progress.") }
        connecting = true
        defer { connecting = false }
        let credentials = GatewayCredentials(address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                                             token: token.trimmingCharacters(in: .whitespacesAndNewlines))
        try await open(credentials, remember: true)
    }
    private func open(_ credentials: GatewayCredentials, remember: Bool) async throws {
        let client = try CasitaAPI(credentials.address, token: credentials.token)
        let (catalog, gatewayMode) = try await client.catalog()
        try Task.checkCancellation()
        if remember { try vault.save(credentials) }
        hasSavedConnection = true
        savedAddress = credentials.address
        session = UUID()
        api = client
        mode = gatewayMode
        home = catalog
        rules = []
        busy = []
        error = nil
    }
    func restoreSavedConnection() async {
        guard api == nil, !connecting else { return }
        connecting = true
        defer { connecting = false }
        do {
            // Allow clearing an unreadable item from Settings as well.
            hasSavedConnection = true
            guard let saved = try vault.load() else {
                hasSavedConnection = false
                return
            }
            savedAddress = saved.address
            try await open(saved, remember: false)
        } catch {
            if !Task.isCancelled {
                self.error = "Could not reconnect to your saved gateway. Tap to retry or check Settings."
            }
        }
    }
    func disconnect() throws {
        guard !connecting else { throw APIError("Connection in progress.") }
        try vault.remove()
        savedAddress = nil
        hasSavedConnection = false
        session = UUID()
        api = nil
        home = .demo
        mode = "demo"
        error = nil
        rules = []
        busy = []
    }
    func refresh() async {
        guard let api else { return }
        let key = session
        revision += 1
        let current = revision
        do {
            let catalog: Catalog = try await api.get("home")
            guard session == key, current == revision else { return }
            home = catalog
            error = nil
        } catch { if key == session && !Task.isCancelled { self.error = error.localizedDescription } }
    }
    // The stream carries state only. Preserve room, name and favorite metadata
    // until a registry change or an explicit catalog refresh.
    private func applySnapshot(_ line: String) async {
        struct Snapshot: Decodable { let devices: [Device] }
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(line.dropFirst(5).utf8)),
              snapshot.devices.count == home.devices.count else { await refresh(); return }
        var states: [String:Device] = [:]
        for device in snapshot.devices { states[device.id] = device }
        var merged = home.devices
        for index in merged.indices {
            let old = merged[index]
            guard var next = states[old.id], next.kind == old.kind else { await refresh(); return }
            next.favorite = old.favorite
            next.displayName = old.displayName
            next.roomId = old.roomId
            next.simulated = old.simulated
            next.capabilities = old.capabilities
            merged[index] = next
        }
        if merged != home.devices { home.devices = merged }
        error = nil
    }
    func listen() async {
        guard let api else { return }
        let key = session
        var delay = 1
        while !Task.isCancelled && key == session {
            do {
                var req = api.request("events")
                req.timeoutInterval = 45
                let (bytes, response) = try await URLSession.shared.bytes(for:req)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw APIError("Event stream unavailable.") }
                var event = ""
                for try await line in bytes.lines {
                    guard !Task.isCancelled, key == session else { return }
                    if line.hasPrefix("event:") { event = String(line.dropFirst(6)).trimmingCharacters(in:.whitespaces) }
                    if line.hasPrefix("data:") {
                        if event == "gateway_error" { error = "Gateway offline. Showing the last update." }
                        if event == "devices" { delay = 1; await applySnapshot(line) }
                    }
                }
            } catch { if key == session && !Task.isCancelled { self.error = "Connection interrupted. Retrying…" } }
            try? await Task.sleep(for:.seconds(delay))
            delay = min(30,delay * 2)
        }
    }
    private func checkedName(_ name: String, allowEmpty: Bool) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (allowEmpty || !trimmed.isEmpty), trimmed.utf16.count <= 80 else {
            throw APIError(allowEmpty ? "Use at most 80 characters." : "Enter a room name of 1–80 characters.")
        }
        return trimmed
    }

    func saveRoom(id: String, name: String) async throws {
        guard !connecting, !metadataBusy else { throw APIError("Another update is in progress.") }
        let name = try checkedName(name, allowEmpty: false)
        guard id.range(of: #"^[a-z][a-z0-9_-]{0,31}$"#, options: .regularExpression) != nil else {
            throw APIError("Invalid room identifier.")
        }
        guard home.rooms.contains(where: { $0.id == id }) || home.rooms.count < 64 else {
            throw APIError("The household has reached its room limit.")
        }
        let key = session
        metadataBusy = true
        defer { metadataBusy = false }
        if let api {
            _ = try await api.send(api.request("rooms/\(id)", method: "PUT", body: ["name": name]))
        }
        guard key == session else { throw APIError("The gateway changed while saving.") }
        let room = Room(id: id, name: name)
        if let index = home.rooms.firstIndex(where: { $0.id == id }) {
            home.rooms[index] = room
        } else {
            home.rooms.append(room)
        }
        // An older catalog request must not overwrite a successful metadata change.
        revision += 1
        await refresh()
    }

    func saveDevicePreferences(id: String, name: String, roomID: String?) async throws {
        guard !connecting, !metadataBusy, !busy.contains(id) else {
            throw APIError("Another update is in progress.")
        }
        let name = try checkedName(name, allowEmpty: true)
        guard device(id) != nil else { throw APIError("Device no longer exists.") }
        if let roomID, !home.rooms.contains(where: { $0.id == roomID }) {
            throw APIError("Room no longer exists.")
        }
        let key = session
        metadataBusy = true
        busy.insert(id)
        defer {
            metadataBusy = false
            if key == session { busy.remove(id) }
        }
        if let api {
            let body: [String: Any] = [
                "name": name.isEmpty ? NSNull() as Any : name,
                "roomId": roomID.map { $0 as Any } ?? NSNull()
            ]
            _ = try await api.send(api.request("devices/\(id)/preferences", method: "PATCH", body: body))
        }
        guard key == session else { throw APIError("The gateway changed while saving.") }
        // Merge only metadata into the current device, preserving incoming SSE state.
        if let index = home.devices.firstIndex(where: { $0.id == id }) {
            home.devices[index].displayName = name.isEmpty ? nil : name
            home.devices[index].roomId = roomID
        }
        revision += 1
        await refresh()
    }

    func update(_ d: Device, _ body: [String:Any], preferences: Bool = false) async {
        guard !busy.contains(d.id) else { return }
        let key = session
        busy.insert(d.id)
        defer { if key == session { busy.remove(d.id) } }
        if let api {
            let standard = body["on"] != nil && ["light","switch"].contains(d.kind)
            let path = preferences ? "preferences" : standard ? "control" : "action"
            var payload = body
            if path == "action", body["on"] != nil { payload["type"] = "power" }
            do {
                _ = try await api.send(api.request("devices/\(d.id)/\(path)",method:preferences ? "PATCH" : "POST",body:payload))
                if key == session { await refresh() }
            } catch { if key == session { self.error = error.localizedDescription } }
        } else if let i = home.devices.firstIndex(where: { $0.id == d.id }) {
            var item = home.devices[i]
            if let on = body["on"] as? Bool { item.on = on; if !on { item.playing = false } }
            if let b = body["brightness"] as? Int { item.brightness = b }
            if let favorite = body["favorite"] as? Bool { item.favorite = favorite }
            if let playing = body["playing"] as? Bool { item.playing = playing }
            if let target = body["targetC"] as? Double {
                item.targetC = target; item.mode = body["mode"] as? String; item.fan = body["fan"] as? String
            }
            if let color = body["hex"] as? String { item.color = color }
            home.devices[i] = item
        }
    }
    func history(_ d: Device, hours: Int) async throws -> [Reading] {
        if let api {
            struct Result: Decodable { var readings: [Reading] }
            let result: Result = try await api.get("history/\(d.id)",query:[.init(name:"hours",value:String(hours)),.init(name:"bucket",value:hours == 24 ? "5m":"1h")])
            return result.readings
        }
        let end = Date().timeIntervalSince1970
        let count = hours == 24 ? 96 : 168
        return (0...count).map { i in
            let x = Double(i-count)
            let wave = sin(x * 0.12) + 0.24 * sin(x * 0.45)
            let value = (d.value ?? 0) + wave * (d.kind == "temperature" ? 0.9 : 4)
            return Reading(at:(end + x * Double(hours) * 3600 / Double(count)) * 1000,value:value,unit:d.unit)
        }
    }
    func loadRules() async {
        guard let api, canAutomate else { return }
        struct Result: Decodable { let automations: [Rule] }
        let key = session
        do {
            let result: Result = try await api.get("automations")
            if key == session { rules = result.automations }
        } catch { if key == session { self.error = error.localizedDescription } }
    }
    func save(_ rule: Rule, delete: Bool = false) async throws {
        let key = session
        if let api {
            var request = api.request("automations/\(rule.id)",method:delete ? "DELETE":"PUT")
            if !delete {
                var body = try JSONSerialization.jsonObject(with:JSONEncoder().encode(rule)) as? [String:Any]
                body?.removeValue(forKey:"id")
                request.httpBody = try JSONSerialization.data(withJSONObject:body ?? [:])
                request.setValue("application/json",forHTTPHeaderField:"Content-Type")
            }
            _ = try await api.send(request)
        }
        guard key == session else { return }
        rules.removeAll { $0.id == rule.id }
        if !delete { rules.append(rule) }
    }
}
