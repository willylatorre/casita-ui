import SwiftUI

extension Color {
    static let paper = Color(red:0.961,green:0.969,blue:0.953)
    static let ink = Color(red:0.104,green:0.145,blue:0.121)
    static let pine = Color(red:0.146,green:0.370,blue:0.270)
    static let mint = Color(red:0.80,green:0.923,blue:0.824)
    static let quiet = Color(red:0.358,green:0.404,blue:0.371)
}
extension View {
    func panel(_ color: Color = .white) -> some View {
        padding(18).background(color, in: RoundedRectangle(cornerRadius:26,style:.continuous))
    }
}
enum SectionTab: String, CaseIterable {
    case home = "Home", rooms = "Rooms", trends = "Trends", routines = "Routines", nerd = "Nerd"
    var symbol: String {
        switch self {
        case .home: return "house"
        case .rooms: return "square.grid.2x2"
        case .trends: return "chart.xyaxis.line"
        case .routines: return "bolt"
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
    @State private var settings = false
    @State private var favoriteOnly = false
    @State private var sensorID: String?
    @State private var newRule = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var devices: [Device] {
        let hasClimate = sensor != nil
        let visible = store.home.devices.filter { d in
            (!favoriteOnly || d.favorite == true) && (roomID == nil || d.roomId == roomID) &&
            (!["temperature","humidity","battery"].contains(d.kind) || favoriteOnly || roomID != nil || !hasClimate)
        }
        return visible.filter { $0.favorite == true } + visible.filter { $0.favorite != true }
    }
    private var sensor: Device? {
        store.temperatures.first { $0.roomId == roomID } ?? (roomID == nil ? store.temperatures.first : nil)
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                header
                if let error = store.error {
                    Button { Task { await store.refresh() } } label: {
                        Label(error,systemImage:"arrow.clockwise").font(.footnote).foregroundStyle(.red)
                    }
                }
                switch tab {
                case .nerd: NerdView(store:store)
                case .home: dashboard
                case .rooms: rooms
                case .trends: TrendsView(store:store, sensorID:$sensorID)
                case .routines: RoutinesView(store:store, adding:$newRule)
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
        .sheet(isPresented:$settings) { ConnectionView(store:store) }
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
            if tab == .home {
                ZStack {
                    RoundedRectangle(cornerRadius:13).fill(Color.mint.gradient)
                    Image(systemName:"house.fill").font(.system(size:19)).foregroundStyle(Color.pine)
                }.frame(width:39,height:39).accessibilityHidden(true)
            }
            Text(tab == .home ? "Casita" : tab.rawValue)
                .font(.system(size:34,weight:.medium)).tracking(-1.4)
            Spacer()
            if tab == .routines && store.canAutomate {
                Button { newRule = true } label: { Image(systemName:"plus").frame(width:46,height:46).background(Color.mint,in:Circle()) }
                    .accessibilityLabel("Add routine")
            } else {
                Button { settings = true } label: {
                    HStack(spacing:7) {
                        Circle().fill(store.error == nil ? Color.pine : Color.orange).frame(width:6,height:6)
                        Text(store.demo ? "Demo" : store.mode == "home-assistant" ? "Home" : "Simulator").font(.subheadline)
                        Image(systemName:"slider.horizontal.3").font(.body)
                    }.padding(.horizontal,15).frame(minHeight:44).background(.white,in:Capsule())
                }.accessibilityLabel("Gateway settings")
            }
        }
    }
    @ViewBuilder private var dashboard: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:8) {
                roomButton(nil,"All rooms")
                ForEach(store.home.rooms) { room in roomButton(room.id,room.name) }
            }
        }.scrollClipDisabled()
        if let sensor {
            ClimateCard(sensor:sensor,room:store.room(sensor.roomId),
                        humidity:store.home.devices.first { $0.kind == "humidity" && $0.roomId == sensor.roomId }) {
                sensorID = sensor.id; tab = .trends
            }
        }
        HStack {
            Text(favoriteOnly ? "Favorites" : "Devices").font(.title2.weight(.medium)).tracking(-0.5)
            Spacer()
            Button { favoriteOnly.toggle() } label: {
                Label(favoriteOnly ? "Show all" : "Favorites",systemImage:favoriteOnly ? "square.grid.2x2":"star")
                    .font(.subheadline).foregroundStyle(Color.pine).frame(minHeight:44)
            }
        }.padding(.bottom,-10)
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
            Text(title).font(.subheadline.weight(.medium)).padding(.horizontal,17).frame(minHeight:44)
                .foregroundStyle(roomID == id ? Color.pine : Color.quiet)
                .background(roomID == id ? Color.mint : Color.white,in:Capsule())
        }.accessibilityAddTraits(roomID == id ? .isSelected : [])
    }
    private var rooms: some View {
        VStack(spacing:12) {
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
                }.accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }.padding(6).background(.white,in:Capsule())
            .shadow(color:.black.opacity(0.07),radius:14,y:4).padding(.horizontal,20).padding(.vertical,6)
    }
}
struct DeviceTile: View {
    let store: Household
    let device: Device
    let open: () -> Void
    private var active: Bool { device.available && device.on == true }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Image(systemName:device.symbol).font(.system(size:24,weight:.regular))
                    .foregroundStyle(active ? Color.pine : Color.ink)
                    .frame(width:44,height:44).background(active ? Color.white.opacity(0.77) : Color.paper,in:Circle()).onTapGesture(perform:open)
                Spacer()
                if device.supportsPower {
                    Toggle(device.title,isOn:Binding(get:{active},set:{ on in Task { await store.update(device,["on":on]) } }))
                        .labelsHidden().tint(.pine).disabled(!device.available || store.busy.contains(device.id))
                        .fixedSize()
                } else { Image(systemName:"arrow.up.right").font(.footnote).foregroundStyle(Color.quiet).onTapGesture(perform:open) }
            }
            VStack(alignment:.leading,spacing:5) {
                Text(device.title).font(.headline.weight(.medium)).lineLimit(2)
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
            VStack(spacing:0) {
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text("Indoor climate").font(.headline.weight(.medium))
                        Text(room).font(.subheadline).foregroundStyle(Color.quiet)
                    }
                    Spacer()
                    Image(systemName:"arrow.up.right").frame(width:38,height:38).background(Color.paper,in:Circle())
                }
                ZStack(alignment:.bottom) {
                    TemperatureArc(value:sensor.available ? sensor.value:nil, fahrenheit:sensor.unit == "°F")
                        .aspectRatio(2,contentMode:.fit)
                    VStack(spacing:4) {
                        Text(sensor.detail).font(.system(size:48,weight:.medium)).tracking(-2)
                            .minimumScaleFactor(0.6).lineLimit(1).monospacedDigit()
                        if let humidity {
                            Label(humidity.detail + " humidity",systemImage:"drop").font(.subheadline).foregroundStyle(Color.quiet)
                        }
                    }.padding(.bottom,2)
                }.padding(.top,18)
            }.padding(21).padding(.bottom,6)
                .background(LinearGradient(colors:[.white,Color(red:0.944,green:0.985,blue:0.943)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:30))
        }
    }
}
struct TemperatureArc: View {
    let value: Double?
    let fahrenheit: Bool
    var body: some View {
        Canvas { context,size in
            let radius = min(size.width/2,size.height)-4
            let origin = CGPoint(x:size.width/2,y:size.height)
            let celsius = fahrenheit ? ((value ?? 32)-32)*5/9 : (value ?? 0)
            let progress = max(0,min(1,(celsius-10)/20))
            for index in 0...100 {
                let fraction = Double(index)/100
                let angle = Double.pi * (1+fraction)
                func point(_ r:CGFloat) -> CGPoint {
                    CGPoint(x:origin.x+CGFloat(cos(angle))*r,y:origin.y+CGFloat(sin(angle))*r)
                }
                var line = Path()
                line.move(to:point(radius - (index.isMultiple(of:10) ? 29:21)))
                line.addLine(to:point(radius))
                let active = value != nil && fraction <= progress
                let hue = active ? Color.pine.opacity(0.36+0.64*fraction) : Color.ink.opacity(0.13)
                context.stroke(line,with:.color(hue),style:StrokeStyle(lineWidth:2.1,lineCap:.round))
            }
            if value != nil {
                let angle = Double.pi * (1+progress)
                let p = CGPoint(x:origin.x + CGFloat(cos(angle))*(radius-11),y:origin.y + CGFloat(sin(angle))*(radius-11))
                context.fill(Path(ellipseIn:CGRect(x:p.x-9,y:p.y-9,width:18,height:18)),with:.color(.white))
                context.fill(Path(ellipseIn:CGRect(x:p.x-6,y:p.y-6,width:12,height:12)),with:.color(.pine))
            }
        }.accessibilityHidden(true)
    }
}
