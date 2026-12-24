import SwiftUI

extension Color {
    static let paper = Color(red:0.969,green:0.973,blue:0.965)
    static let ink = Color(red:0.104,green:0.145,blue:0.121)
    static let pine = Color(red:0.146,green:0.370,blue:0.270)
    static let mint = Color(red:0.853,green:0.937,blue:0.863)
    static let quiet = Color(red:0.358,green:0.404,blue:0.371)
}
extension View {
    func panel(_ color: Color = .white) -> some View {
        padding(18).background(color, in: RoundedRectangle(cornerRadius:20,style:.continuous))
    }
}
enum SectionTab: String, CaseIterable {
    case home = "Home", rooms = "Rooms", trends = "Trends", routines = "Routines", wifi = "Wifi", nerd = "Nerd"
    var symbol: String {
        switch self {
        case .home: return "house"
        case .rooms: return "square.grid.2x2"
        case .trends: return "chart.xyaxis.line"
        case .routines: return "bolt"
        case .wifi: return "pawprint"
        case .nerd: return "eyeglasses"
        }
    }
}
struct HomeView: View {
    @AppStorage("showNerd") private var showNerd = false
    @State private var store = Household()
    @Environment(\.scenePhase) private var phase
    @State private var tab = SectionTab(rawValue: ProcessInfo.processInfo.environment["CASITA_PREVIEW_TAB"] ?? "") ?? .home
    @State private var roomID: String?
    @State private var detail: Device?
    @State private var chat = false
    @State private var settings = false
    @State private var manageHome = ProcessInfo.processInfo.environment["CASITA_PREVIEW_TAB"] == "Manage"
    @State private var favoriteOnly = false
    @State private var sensorID: String?
    @State private var newRule = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var devices: [Device] {
        let hasClimate = !sensors.isEmpty
        let visible = store.home.devices.filter { d in
            (!favoriteOnly || d.favorite == true) && (roomID == nil || d.roomId == roomID) &&
            (!["temperature","humidity","battery"].contains(d.kind) || favoriteOnly || roomID != nil || !hasClimate)
        }
        return visible.filter { $0.favorite == true } + visible.filter { $0.favorite != true }
    }
    private var sensors: [Device] {
        store.temperatures.filter { roomID == nil || $0.roomId == roomID }
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                header
                if store.connecting { ProgressView("Connecting to gateway…").font(.footnote) }
                if let error = store.error {
                    Button { Task { if store.demo { await store.restoreSavedConnection() } else { await store.refresh() } } } label: {
                        Label(error,systemImage:"arrow.clockwise").font(.footnote).foregroundStyle(.red)
                    }
                }
                switch tab {
                case .nerd: NerdView(store:store)
                case .home: dashboard
                case .rooms: rooms
                case .trends: TrendsView(store:store, sensorID:$sensorID)
                case .routines: RoutinesView(store:store, adding:$newRule)
                case .wifi: WifiView(store:store).id(store.session)
                }
            }
            .padding(.horizontal,20).padding(.top,14).padding(.bottom,20)
        }
        .id(tab)
        .refreshable { await store.refresh(); if tab == .routines { await store.loadRules() } }
        .safeAreaInset(edge:.bottom) { dock }
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink).tint(.pine).buttonStyle(.plain)
        .preferredColorScheme(.light)
        .sheet(item:$detail) { device in
            DeviceSheet(store:store,id:device.id)
                .presentationDetents([.medium,.large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented:$chat) { ChatView(store:store).id(store.session) }
        .sheet(isPresented:$settings) { ConnectionView(store:store) }
        .sheet(isPresented:$manageHome) { ManageHomeView(store:store).id(store.session) }
        .task(id:phase == .active) {
            if phase == .active { await store.restoreSavedConnection() }
        }
        .task(id:"\(store.session)-\(phase == .active)") {
            if phase == .active { await store.listen() }
        }
        .onChange(of:showNerd) { _,enabled in if !enabled && tab == .nerd { tab = .home } }
        .onChange(of:store.session) { _,_ in
            roomID = nil; sensorID = nil; favoriteOnly = false; tab = .home
        }
    }
    private var header: some View {
        HStack(spacing:10) {
            Text(tab == .home ? "Casita" : tab.rawValue)
                .font(.system(size:35,weight:.regular)).tracking(-1.4)
            Spacer()
            Button { chat = true } label: {
                Image(systemName:"bubble.left").font(.system(size:19, weight:.regular))
                    .frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel("Ask Casita")
            if tab == .routines && store.canAutomate {
                Button { newRule = true } label: { Image(systemName:"plus").frame(width:46,height:46).background(Color.mint,in:Circle()) }
                    .accessibilityLabel("Add routine")
            } else {
                Button { settings = true } label: {
                    HStack(spacing:7) {
                        Circle().fill(store.error == nil ? Color.pine : Color.orange).frame(width:6,height:6)
                        Text(store.demo ? "Demo" : store.mode == "home-assistant" ? "Home" : "Simulator").font(.subheadline)
                        Image(systemName:"slider.horizontal.3").font(.body).padding(.leading,10).foregroundStyle(Color.ink)
                    }.foregroundStyle(Color.quiet).frame(minHeight:44)
                }.accessibilityLabel("Gateway settings")
            }
        }
    }
    @ViewBuilder private var dashboard: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:23) {
                roomButton(nil,"All rooms")
                ForEach(store.home.rooms) { room in roomButton(room.id,room.name) }
            }
        }.scrollClipDisabled()
        if !sensors.isEmpty {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:16,alignment:.leading),
                                    count:typeSize.isAccessibilitySize || sensors.count == 1 ? 1:2),spacing:22) {
                ForEach(sensors) { sensor in
                    ClimateCard(sensor:sensor,room:store.room(sensor.roomId),
                                humidity:store.home.devices.first { $0.kind == "humidity" && $0.roomId == sensor.roomId }) {
                        sensorID = sensor.id
                        tab = .trends
                    }
                }
            }.padding(.vertical,8)
            Divider()
        }
        HStack {
            Text(favoriteOnly ? "Favorites" : "Devices").font(.title2.weight(.medium)).tracking(-0.5)
            Spacer()
            Button { favoriteOnly.toggle() } label: {
                Label(favoriteOnly ? "Show all" : "Favorites",systemImage:favoriteOnly ? "square.grid.2x2":"star")
                    .font(.subheadline).foregroundStyle(Color.pine).frame(minHeight:44)
            }
        }.padding(.top,-10).padding(.bottom,-10)
        if devices.isEmpty {
            ContentUnavailableView(favoriteOnly ? "No favorites here" : "No devices here",systemImage:"square.grid.2x2",
                                   description:Text(favoriteOnly ? "Tap the star in a device’s details to save it." : "Select another room."))
        } else {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:typeSize.isAccessibilitySize ? 1:2),spacing:12) {
                ForEach(devices) { d in
                    DeviceTile(store:store,device:d) { detail = d }
                }
            }
        }
    }
    private func roomButton(_ id:String?,_ title:String) -> some View {
        Button { roomID = id } label: {
            Text(title).font(.subheadline.weight(.medium)).frame(minHeight:44)
                .foregroundStyle(roomID == id ? Color.ink : Color.quiet)
                .overlay(alignment:.bottom) {
                    if roomID == id { Capsule().fill(Color.pine).frame(height:2) }
                }
        }.accessibilityAddTraits(roomID == id ? .isSelected : [])
    }
    private var rooms: some View {
        VStack(spacing:12) {
            Button { manageHome = true } label: {
                HStack {
                    Label("Manage home",systemImage:"slider.horizontal.3")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption)
                }.foregroundStyle(Color.pine).panel()
            }.disabled(store.connecting)
            ForEach(store.home.rooms) { room in
                let items = store.home.devices.filter { $0.roomId == room.id }
                Button { roomID = room.id; favoriteOnly = false; tab = .home } label: {
                    HStack(spacing:16) {
                        Image(systemName:roomIcon(room.id)).font(.title2).foregroundStyle(Color.pine)
                            .frame(width:52,height:52).background(Color.mint.opacity(0.6),in:Circle())
                        VStack(alignment:.leading,spacing:5) {
                            Text(room.name).font(.title3.weight(.medium))
                            Text("\(items.count) devices").font(.footnote).foregroundStyle(Color.quiet)
                        }
                        Spacer()
                        if let t = items.first(where:{$0.kind == "temperature"}) { Text(t.detail).font(.headline) }
                        Image(systemName:"chevron.right").font(.caption)
                    }.panel()
                }
            }
            if store.home.rooms.isEmpty { ContentUnavailableView("No rooms assigned",systemImage:"square.grid.2x2") }
        }
    }
    private func roomIcon(_ id:String) -> String {
        ["living":"sofa","bedroom":"bed.double","office":"desktopcomputer","entry":"door.left.hand.closed","laundry":"washer"][id] ?? "square.grid.2x2"
    }
    private var dock: some View {
        HStack(spacing:2) {
            ForEach(SectionTab.allCases.filter { $0 != .nerd || showNerd },id:\.self) { item in
                Button { tab = item } label: {
                    VStack(spacing:5) {
                        Image(systemName:item.symbol).font(.system(size:20,weight:.medium))
                        Text(item.rawValue).font(.caption2.weight(.medium)).minimumScaleFactor(0.75).lineLimit(1)
                    }.frame(maxWidth:.infinity).padding(.vertical,10)
                        .foregroundStyle(tab == item ? Color.pine : Color.quiet)
                        .background(tab == item ? Color.mint : Color.clear,in:Capsule())
                        .contentShape(Rectangle())
                }.accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }.padding(5).background(.regularMaterial,in:Capsule())
            .overlay { Capsule().stroke(.white.opacity(0.8),lineWidth:1) }
            .shadow(color:.black.opacity(0.09),radius:14,y:5)
            .padding(.horizontal,18).padding(.vertical,6)
    }
}
struct DeviceTile: View {
    let store: Household
    let device: Device
    let open: () -> Void
    private var active: Bool { device.available && device.on == true }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:device.symbol).font(.system(size:22,weight:.light))
                    .foregroundStyle(active ? Color.pine : Color.ink)
                    .frame(width:44,height:44,alignment:.leading).contentShape(Rectangle()).onTapGesture(perform:open)
                Spacer()
                if device.supportsPower {
                    Toggle(device.title,isOn:Binding(get:{active},set:{ on in Task { await store.update(device,["on":on]) } }))
                        .labelsHidden().tint(.pine).disabled(!device.available || store.busy.contains(device.id))
                        .fixedSize().frame(minWidth:54,minHeight:44)
                } else { Image(systemName:"arrow.up.right").font(.footnote).foregroundStyle(Color.quiet).onTapGesture(perform:open) }
            }
            VStack(alignment:.leading,spacing:5) {
                Text(device.title).font(.body.weight(.medium)).lineLimit(2)
                Text(device.detail).font(.subheadline).foregroundStyle(active ? Color.pine : Color.quiet)
            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle()).onTapGesture(perform:open)
        }
        .panel(active ? Color.mint : .white)
        .background { Button(action:open) { Color.clear.contentShape(Rectangle()) }.accessibilityLabel("Details for " + device.title) }
    }
}
struct ClimateCard: View {
    let sensor: Device
    let room: String
    let humidity: Device?
    let open: () -> Void
    var body: some View {
        Button(action:open) {
            VStack(alignment:.leading,spacing:7) {
                HStack(spacing:6) {
                    Text(room).font(.subheadline)
                    Image(systemName:"arrow.up.right").font(.caption2)
                }.foregroundStyle(Color.quiet)
                Text(sensor.detail).font(.system(size:48,weight:.light)).tracking(-2)
                    .minimumScaleFactor(0.5).lineLimit(1)
                if let humidity {
                    Label(humidity.detail + " humidity",systemImage:"drop")
                        .font(.footnote).foregroundStyle(Color.pine)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
        }.accessibilityHint("Show temperature trends")
    }
}

