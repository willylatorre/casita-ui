import SwiftUI

struct ManageHomeView: View {
    let store: Household
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var devices: [Device] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.home.devices.filter {
            term.isEmpty || $0.title.localizedCaseInsensitiveContains(term)
                || store.room($0.roomId).localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.home.rooms) { room in
                        NavigationLink {
                            RoomEditor(store: store, room: room)
                        } label: {
                            LabeledContent(room.name, value: "\(store.home.devices.filter { $0.roomId == room.id }.count)")
                        }
                    }
                    NavigationLink {
                        RoomEditor(store: store)
                    } label: {
                        Label("Add room", systemImage: "plus")
                            .foregroundStyle(Color.pine)
                    }.disabled(store.home.rooms.count >= 64)
                } header: { Text("Rooms") } footer: {
                    Text(store.demo ? "Demo changes last until you leave the demo." :
                         "Room names and device assignments are shared across the household.")
                }

                Section("Devices") {
                    ForEach(devices) { device in
                        NavigationLink {
                            DeviceMetadataEditor(store: store, device: device)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: device.symbol)
                                    .frame(width: 34).foregroundStyle(Color.pine)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(device.title).font(.body)
                                    Text(store.room(device.roomId)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if devices.isEmpty { Text("No matching devices").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Manage home")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Find a device")
            .toolbar { Button("Done") { dismiss() } }
            .refreshable { await store.refresh() }
        }.tint(.pine)
    }
}

struct RoomEditor: View {
    let store: Household
    let room: Room?
    @Environment(\.dismiss) private var dismiss
    @State private var id: String
    @State private var name: String
    @State private var saving = false
    @State private var issue: String?

    init(store: Household, room: Room? = nil) {
        self.store = store
        self.room = room
        _name = State(initialValue: room?.name ?? "")
        // Stable across retry, independent of the editable title.
        _id = State(initialValue: room?.id ?? "room_" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(24)))
    }

    var body: some View {
        Form {
            Section("Room name") {
                TextField("e.g. Kitchen", text: $name)
                    .textInputAutocapitalization(.words)
            }
            if let issue { Text(issue).font(.footnote).foregroundStyle(.red) }
        }
        .navigationTitle(room == nil ? "Add room" : "Edit room")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(saving)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(saving ? "Saving…" : "Save") {
                    saving = true
                    issue = nil
                    Task { @MainActor in
                        defer { saving = false }
                        do { try await store.saveRoom(id: id, name: name); dismiss() }
                        catch { issue = error.localizedDescription }
                    }
                }.disabled(saving || store.metadataBusy || store.connecting
                           || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.utf16.count > 80)
            }
        }
        .navigationBarBackButtonHidden(saving)
        .interactiveDismissDisabled(saving)
    }
}

struct DeviceMetadataEditor: View {
    let store: Household
    let device: Device
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var roomID: String?
    @State private var saving = false
    @State private var issue: String?

    init(store: Household, device: Device) {
        self.store = store
        self.device = device
        _name = State(initialValue: device.title == device.name ? "" : device.title)
        _roomID = State(initialValue: device.roomId)
    }

    var body: some View {
        Form {
            Section {
                TextField(device.name, text: $name)
                    .textInputAutocapitalization(.words)
                if !name.isEmpty {
                    Button("Use original name") { name = "" }
                }
            } header: { Text("Display name") } footer: {
                Text("Leave empty to use the original device name.")
            }
            Section("Room") {
                Picker("Room", selection: $roomID) {
                    Text("Unassigned").tag(Optional<String>.none)
                    ForEach(store.home.rooms) { room in
                        Text(room.name).tag(Optional(room.id))
                    }
                }
            }
            if let issue { Text(issue).font(.footnote).foregroundStyle(.red) }
        }
        .navigationTitle("Edit device")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(saving)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(saving ? "Saving…" : "Save") {
                    saving = true
                    issue = nil
                    Task { @MainActor in
                        defer { saving = false }
                        do { try await store.saveDevicePreferences(id: device.id, name: name, roomID: roomID); dismiss() }
                        catch { issue = error.localizedDescription }
                    }
                }.disabled(saving || store.metadataBusy || store.connecting || name.utf16.count > 80)
            }
        }
        .navigationBarBackButtonHidden(saving)
        .interactiveDismissDisabled(saving)
    }
}
