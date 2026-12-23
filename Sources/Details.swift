import SwiftUI
import Charts

struct ConnectionView: View {
    let store: Household
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showNerd") private var showNerd = false
    @AppStorage("gatewayURL") private var previousAddress = "https://casa.adrianlatorre.com"
    @State private var address = ""
    @State private var token = ""
    @State private var busy = false
    @State private var issue: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("On this iPhone") {
                    Toggle(isOn:$showNerd) { Label("Nerd",systemImage:"eyeglasses") }
                    Text("Gateway diagnostics").font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    TextField("Gateway URL",text:$address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField("Access token",text:$token).textInputAutocapitalization(.never)
                    if let issue { Text(issue).foregroundStyle(.red) }
                    Button(busy ? "Connecting…" : "Connect") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                try await store.connect(address,token)
                                previousAddress = store.savedAddress ?? address
                                token = ""
                                dismiss()
                            }
                            catch { issue = error.localizedDescription }
                        }
                    }.disabled(busy || store.connecting || token.isEmpty)
                    if !store.demo || store.hasSavedConnection {
                        Button("Forget gateway and return to demo",role:.destructive) {
                            do { try store.disconnect(); token = ""; dismiss() }
                            catch { issue = error.localizedDescription }
                        }.disabled(busy || store.connecting)
                    }
                } header: { Text("Gateway") } footer: {
                    Text("Use HTTPS for remote access. Your token is saved in this iPhone's Keychain and never synced to another device.")
                }
            }
            .navigationTitle("Settings").toolbar { Button("Done") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
        }.tint(.pine)
            .onAppear { address = store.savedAddress ?? previousAddress }
    }
}
struct DeviceSheet: View {
    let store: Household
    let id: String
    @State private var level = 50.0
    @State private var editMetadata = false
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            if let d = store.device(id) {
                ScrollView {
                    VStack(spacing:22) {
                        HStack {
                            Image(systemName:d.symbol).font(.title).padding(18).background(Color.mint,in:Circle())
                            Spacer()
                            Button {
                                Task { await store.update(d,["favorite":d.favorite != true],preferences:true) }
                            } label: {
                                Image(systemName:d.favorite == true ? "star.fill":"star").font(.title2).frame(width:44,height:44)
                            }.accessibilityLabel(d.favorite == true ? "Remove favorite":"Add favorite")
                        }
                        HStack {
                            VStack(alignment:.leading,spacing:6) {
                                Text(d.title).font(.title.bold())
                                Text(store.room(d.roomId) + " · " + d.detail).foregroundStyle(Color.quiet)
                            }
                            Spacer()
                            if d.supportsPower {
                                Toggle("Power",isOn:Binding(get:{ d.on == true },set:{ on in Task { await store.update(d,["on":on]) } }))
                                    .labelsHidden().fixedSize().disabled(!d.available)
                            }
                        }
                        if d.available && d.on == true {
                            if d.capabilities?.contains("brightness") == true {
                                VStack {
                                    HStack { Text("Brightness"); Spacer(); Text("\(Int(level))%") }
                                    Slider(value:$level,in:1...100,step:1) { changing in
                                        editing = changing
                                        if !changing { Task { await store.update(d,["on":true,"brightness":Int(level)]) } }
                                    }
                                }.panel().onChange(of:d.brightness,initial:true) { _,value in
                                    if !editing { level = Double(max(1,value ?? 50)) }
                                }
                            }
                            if d.capabilities?.contains("color") == true {
                                HStack {
                                    ForEach(["#ffd6a3","#ffadad","#b8edc2","#a9d7fc","#cfb7ff"],id:\.self) { hex in
                                        let rgb = Int(hex.dropFirst(),radix:16) ?? 0
                                        Button {
                                            Task { await store.update(d,["type":"color","hex":hex]) }
                                        } label: {
                                            Circle().fill(Color(red:Double(rgb >> 16)/255,green:Double(rgb >> 8 & 255)/255,blue:Double(rgb & 255)/255))
                                                .frame(width:40,height:40).overlay { if d.color == hex { Image(systemName:"checkmark") } }
                                        }.accessibilityLabel("Color " + hex)
                                    }
                                }
                            }
                            if d.capabilities?.contains("playback") == true {
                                Button(d.playing == true ? "Pause":"Play") {
                                    Task { await store.update(d,["type":"playback","playing":d.playing != true]) }
                                }.buttonStyle(.borderedProminent)
                            }
                        }
                        if d.kind == "climate" && d.available && d.capabilities?.contains("climate") == true {
                            ClimateControls(store:store,device:d)
                        }
                        Button { editMetadata = true } label: {
                            Label("Edit name and room",systemImage:"pencil").frame(maxWidth:.infinity)
                        }.buttonStyle(.bordered)
                        if let error = store.error { Text(error).font(.footnote).foregroundStyle(.red) }
                    }.padding(24).disabled(store.busy.contains(id))
                }.background(Color.paper).toolbar { Button("Done") { dismiss() } }
            }
        }.tint(.pine)
            .sheet(isPresented:$editMetadata) {
                NavigationStack {
                    if let device = store.device(id) {
                        DeviceMetadataEditor(store:store,device:device)
                    }
                }.tint(.pine).id(store.session)
            }
    }
}
struct TrendsView: View {
    let store: Household
    @Binding var sensorID: String?
    @State private var hours = 24
    @State private var readings: [Reading] = []
    @State private var issue: String?
    @State private var loading = false
    private var sensors: [Device] { store.home.devices.filter { ["temperature","humidity"].contains($0.kind) } }
    private var current: Device? { sensors.first { $0.id == sensorID } ?? sensors.first }
    var body: some View {
        if let d = current {
            VStack(alignment:.leading,spacing:20) {
                Menu {
                    ForEach(sensors) { item in
                        Button(store.room(item.roomId) + " · " + item.title) { sensorID = item.id }
                    }
                } label: {
                    HStack { Text(store.room(d.roomId) + " · " + d.kind.capitalized); Spacer(); Image(systemName:"chevron.down") }.panel()
                }
                Picker("Period",selection:$hours) { Text("24 hours").tag(24); Text("7 days").tag(168) }.pickerStyle(.segmented)
                VStack(alignment:.leading,spacing:16) {
                    Text(d.detail).font(.system(size:45,weight:.medium)).tracking(-1.6)
                    if loading { ProgressView().frame(maxWidth:.infinity,minHeight:200) }
                    else if readings.isEmpty { Text(issue ?? "No readings for this period.").foregroundStyle(Color.quiet).frame(minHeight:175) }
                    else {
                        Chart(readings) { point in
                            LineMark(x:.value("Time",point.date),y:.value("Reading",point.value))
                                .foregroundStyle(Color.pine).lineStyle(StrokeStyle(lineWidth:2.5))
                        }.chartYScale(domain:.automatic(includesZero:false)).frame(height:205)
                        HStack {
                            Text("Low " + formatted(readings.map(\.value).min()))
                            Spacer()
                            Text("High " + formatted(readings.map(\.value).max()))
                        }.font(.subheadline).foregroundStyle(Color.quiet)
                    }
                }.panel()
                ForEach(store.temperatures) { sensor in
                    Button { sensorID = sensor.id } label: {
                        HStack {
                            Text(store.room(sensor.roomId)); Spacer(); Text(sensor.detail)
                            Image(systemName:"chevron.right").font(.caption)
                        }.panel()
                    }
                }
            }.task(id:"\(d.id)-\(hours)-\(store.session)") {
                loading = true; issue = nil; readings = []
                do {
                    let values = try await store.history(d,hours:hours)
                    guard !Task.isCancelled else { return }
                    readings = values.filter { $0.unit == d.unit }
                } catch { if !Task.isCancelled { issue = error.localizedDescription } }
                if !Task.isCancelled { loading = false }
            }
        } else { ContentUnavailableView("No sensors",systemImage:"thermometer.medium") }
    }
    func formatted(_ value:Double?) -> String { (value ?? 0).formatted(.number.precision(.fractionLength(1))) + (current?.unit ?? "") }
}

struct ClimateControls: View {
    let store: Household
    let device: Device
    @State private var temperature = 23.0
    @State private var mode = "cool"
    @State private var fan = "auto"
    var body: some View {
        VStack(spacing:16) {
            Stepper("Target \(temperature.formatted())°C",value:$temperature,in:16...30)
            HStack {
                Picker("Mode",selection:$mode) {
                    ForEach(["cool","dry","fan"],id:\.self) { Text($0.capitalized).tag($0) }
                }
                Spacer()
                Picker("Fan",selection:$fan) {
                    ForEach(["auto","low","medium","high"],id:\.self) { Text($0.capitalized).tag($0) }
                }
            }
            Button("Apply changes") {
                Task { await store.update(device,["type":"climate","targetC":temperature,"mode":mode,"fan":fan]) }
            }.buttonStyle(.borderedProminent)
        }.panel().onAppear {
            temperature = device.targetC ?? 23
            mode = device.mode ?? "cool"
            fan = device.fan ?? "auto"
        }
    }
}
