import SwiftUI

struct HomeView: View {
    @AppStorage("gatewayURL") private var gatewayURL = "http://casita.local:3000"
    @State private var token = ""
    @State private var devices: [Device] = []
    @State private var busy = false
    @State private var error: String?
    @State private var settings = false

    private func api() throws -> CasitaAPI {
        guard let url = URL(string: gatewayURL), let host = url.host,
              url.scheme == "https" || (url.scheme == "http" && host.hasSuffix(".local")),
              url.user == nil, url.password == nil else { throw APIError.invalidURL }
        return CasitaAPI(baseURL: url, token: token)
    }
    @MainActor private func refresh() async {
        guard !busy, !token.isEmpty else { return }
        busy = true
        defer { busy = false }
        do { devices = try await api().devices(); error = nil }
        catch { self.error = error.localizedDescription }
    }
    @MainActor private func toggle(_ device: Device) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let client = try api()
            try await client.control(device, on: !device.on)
            devices = try await client.devices()
            error = nil
        } catch { self.error = error.localizedDescription }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Your home").font(.largeTitle.bold())
                    Text("Lights").font(.title2.bold())
                    if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                    if devices.isEmpty {
                        ContentUnavailableView("No lights loaded", systemImage: "lightbulb",
                                               description: Text("Connect to your Casita gateway in Settings."))
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(devices) { device in
                            Button { Task { await toggle(device) } } label: {
                                VStack(alignment: .leading, spacing: 14) {
                                    Image(systemName: device.on ? "lightbulb.fill" : "lightbulb").font(.title)
                                    Text(device.name).font(.headline)
                                    Text(!device.available ? "Unavailable" : device.on ? "On" : "Off").font(.caption)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(18)
                                .background(device.on ? Color.yellow.opacity(0.25) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
                            }
                            .buttonStyle(.plain)
                            .disabled(busy || !device.available)
                        }
                    }
                    if busy { ProgressView().frame(maxWidth: .infinity) }
                }.padding()
            }
            .navigationTitle("casita")
            .toolbar {
                Button("Settings", systemImage: "gearshape") { settings = true }
            }
            .refreshable { await refresh() }
            .sheet(isPresented: $settings) {
                NavigationStack {
                    Form {
                        TextField("Gateway URL", text: $gatewayURL).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        SecureField("Access token", text: $token).textInputAutocapitalization(.never)
                        Text("The token is kept in memory for this prototype. Use HTTPS for remote access.").font(.footnote)
                        Button("Connect") { settings = false; Task { await refresh() } }
                    }.navigationTitle("Connection")
                }
            }
        }
    }
}
