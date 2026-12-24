import SwiftUI
import PhotosUI
import UIKit
import ImageIO

struct PetSnapshot: Decodable {
    let name, source, status: String
    let batteryPercent, activityMinutes, goalMinutes, daySleepMinutes, nightSleepMinutes, restMinutes: Double?
    let location: String
    let charging: Bool?
    var collarLightOn, liveTrackingOn: Bool?
    let powerSaving: Bool?

    static let demo = PetSnapshot(name:"Wifi",source:"simulator",status:"ready",batteryPercent:82,
        activityMinutes:48,goalMinutes:60,daySleepMinutes:200,nightSleepMinutes:480,restMinutes:92,
        location:"home",charging:false,collarLightOn:false,liveTrackingOn:false,powerSaving:true)

    static func duration(_ minutes: Double?) -> String {
        guard let minutes, minutes.isFinite, (0...1440).contains(minutes) else { return "—" }
        let rounded = Int(minutes.rounded())
        return rounded >= 60 ? "\(rounded / 60)h \(rounded % 60)m" : "\(rounded)m"
    }
    var activityProgress: Double? {
        guard let activityMinutes, let goalMinutes, goalMinutes > 0, activityMinutes.isFinite, goalMinutes.isFinite else { return nil }
        return min(1, max(0, activityMinutes / goalMinutes))
    }
}

struct WifiView: View {
    let store: Household
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var snapshot: PetSnapshot?
    @State private var demo = PetSnapshot.demo
    @State private var loading = false
    @State private var command: String?
    @State private var issue: String?
    @State private var notice: String?
    @State private var photo: UIImage?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoIssue: String?

    private var pet: PetSnapshot? { store.demo ? demo : snapshot }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            profile
            if let issue {
                Label(issue,systemImage:"exclamationmark.circle").font(.footnote).foregroundStyle(.red)
            }
            if let pet {
                if pet.status == "not_configured" {
                    ContentUnavailableView("Tractive not connected",systemImage:"pawprint",
                        description:Text("Connect the collar through Home Assistant to see Wifi’s live data."))
                } else if pet.status == "unavailable" {
                    ContentUnavailableView("Collar unavailable",systemImage:"antenna.radiowaves.left.and.right.slash",
                        description:Text("Check the tracker and gateway, then refresh."))
                } else {
                    activity(pet)
                    metrics(pet)
                    controls(pet)
                }
            } else if loading {
                ProgressView("Loading Wifi…").frame(maxWidth:.infinity)
            } else {
                ContentUnavailableView("No tracker data",systemImage:"pawprint",
                    description:Text("Refresh to connect to the gateway."))
            }
        }
        .task(id:store.session) {
            snapshot = nil
            await reload()
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(20)) } catch { break }
                await reload()
            }
        }
        .task { photo = WifiPhoto.load() }
        .task(id:selectedPhoto) {
            guard let item = selectedPhoto else { return }
            do {
                guard let data = try await item.loadTransferable(type:Data.self), !Task.isCancelled else { return }
                let image = try WifiPhoto.save(data)
                if !Task.isCancelled { photo = image; photoIssue = nil }
            } catch {
                if !Task.isCancelled { photoIssue = "Could not save photo." }
            }
        }
    }

    private var profile: some View {
        VStack(alignment:.leading,spacing:13) {
            PhotosPicker(selection:$selectedPhoto,matching:.images) {
                ZStack(alignment:.bottomTrailing) {
                    GeometryReader { geo in
                        if let photo {
                            Image(uiImage:photo).resizable().scaledToFill()
                                .frame(width:geo.size.width,height:geo.size.height).clipped()
                        } else {
                            ZStack {
                                Color.mint
                                Image(systemName:"pawprint.fill").font(.system(size:66,weight:.light))
                                    .foregroundStyle(Color.pine.opacity(0.72))
                            }
                        }
                    }
                    Image(systemName:"camera").font(.subheadline.weight(.medium)).padding(12)
                        .background(.regularMaterial,in:Circle()).padding(12)
                }.frame(height:184).clipShape(RoundedRectangle(cornerRadius:18))
            }.accessibilityLabel("Choose Wifi’s profile photo")
            if photo != nil {
                Button("Remove profile photo") {
                    do { try WifiPhoto.remove(); photo = nil; selectedPhoto = nil; photoIssue = nil }
                    catch { photoIssue = "Could not remove photo." }
                }.font(.caption).foregroundStyle(Color.quiet)
            }
            if let photoIssue { Text(photoIssue).font(.footnote).foregroundStyle(.red) }
            HStack(alignment:.center) {
                VStack(alignment:.leading,spacing:4) {
                    Text("Wifi").font(.system(size:32,weight:.medium)).tracking(-0.8)
                    Text(pet?.source == "simulator" || store.demo ? "Demo data · Tractive" : "Tractive GPS").font(.footnote).foregroundStyle(Color.quiet)
                }
                Spacer()
                if let pet {
                    let atHome = pet.location == "home"
                    Label(atHome ? "At home" : pet.location == "away" ? "Away" : "Location unknown",
                          systemImage:atHome ? "house.fill" : "location")
                        .font(.caption.weight(.medium)).foregroundStyle(Color.pine)
                        .padding(10).background(Color.mint,in:Capsule())
                }
                Button { Task { await reload() } } label: {
                    Image(systemName:"arrow.clockwise").frame(width:44,height:44)
                }.disabled(loading || store.demo || command != nil).accessibilityLabel("Refresh Wifi")
            }
        }
    }

    private func activity(_ pet: PetSnapshot) -> some View {
        VStack(alignment:.leading,spacing:13) {
            Label("Activity today",systemImage:"figure.walk").font(.subheadline).foregroundStyle(Color.quiet)
            HStack(alignment:.firstTextBaseline) {
                Text(PetSnapshot.duration(pet.activityMinutes)).font(.system(size:44,weight:.light)).tracking(-1.5)
                Spacer()
                if let goal = pet.goalMinutes { Text("of \(PetSnapshot.duration(goal)) goal").font(.footnote).foregroundStyle(Color.quiet) }
            }
            if let progress = pet.activityProgress {
                ProgressView(value:progress).tint(.pine).accessibilityLabel("Daily activity goal progress")
                    .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
            }
        }.panel(Color.mint)
    }
    private func metrics(_ pet: PetSnapshot) -> some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:typeSize.isAccessibilitySize ? 1 : 2),spacing:12) {
            metric("Tracker battery",pet.batteryPercent.map { $0.formatted(.number.precision(.fractionLength(0))) + "%" } ?? "—",
                   "battery.75percent",pet.charging == true ? "Charging" : nil)
            metric("Night sleep",PetSnapshot.duration(pet.nightSleepMinutes),"moon.zzz",nil)
            metric("Day sleep",PetSnapshot.duration(pet.daySleepMinutes),"sun.max",nil)
            metric("Rest today",PetSnapshot.duration(pet.restMinutes),"bed.double",nil)
        }
    }
    private func metric(_ label:String,_ value:String,_ symbol:String,_ note:String?) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Image(systemName:symbol).font(.title3).foregroundStyle(Color.pine)
            Text(value).font(.system(size:29,weight:.medium)).minimumScaleFactor(0.65).lineLimit(1)
            Text(label).font(.subheadline).foregroundStyle(Color.quiet)
            if let note { Text(note).font(.caption).foregroundStyle(Color.pine) }
        }.frame(maxWidth:.infinity,alignment:.leading).panel()
    }

    private func controls(_ pet: PetSnapshot) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Collar controls").font(.title2.weight(.medium))
            controlRow("Collar light",symbol:"flashlight.on.fill",state:pet.collarLightOn,path:"light")
            Divider()
            controlRow("Live tracking",symbol:"location.fill",state:pet.liveTrackingOn,path:"tracking")
            if pet.powerSaving == true {
                Label("Power-saving zone · collar controls may be unavailable",systemImage:"bolt.slash")
                    .font(.footnote).foregroundStyle(Color.quiet)
            }
            if let notice { Text(notice).font(.footnote).foregroundStyle(Color.quiet) }
        }.panel()
    }
    private func controlRow(_ label:String,symbol:String,state:Bool?,path:String) -> some View {
        HStack {
            Label(label,systemImage:symbol).foregroundStyle(Color.ink)
            Spacer()
            if let state {
                Toggle(label,isOn:Binding(get:{ state },set:{ on in Task { await set(path,on:on) } }))
                    .labelsHidden().tint(.pine).disabled(command != nil).fixedSize()
            } else {
                Text("Unavailable").font(.footnote).foregroundStyle(Color.quiet)
            }
        }.frame(minHeight:44)
    }

    @MainActor private func reload() async {
        guard !loading, !store.demo, let api = store.api else { return }
        let session = store.session
        loading = true
        defer { loading = false }
        do {
            let fetched: PetSnapshot = try await api.get("pet")
            guard !Task.isCancelled, session == store.session else { return }
            snapshot = fetched
            issue = nil
        } catch {
            guard !Task.isCancelled, session == store.session else { return }
            snapshot = nil
            issue = "Could not load Wifi’s tracker. Check your gateway."
        }
    }
    @MainActor private func set(_ path:String,on:Bool) async {
        guard command == nil else { return }
        if store.demo {
            if path == "light" { demo.collarLightOn = on } else { demo.liveTrackingOn = on }
            return
        }
        guard let api = store.api else { return }
        let session = store.session
        command = path; notice = nil
        defer { command = nil }
        do {
            _ = try await api.send(api.request("pet/\(path)",method:"POST",body:["on":on]))
            guard session == store.session else { return }
            notice = "Command accepted. Waiting for collar state."
            await reload()
            if (path == "light" ? snapshot?.collarLightOn : snapshot?.liveTrackingOn) == on {
                notice = nil
            }
        } catch {
            if session == store.session { notice = "Could not change collar state. Try refreshing." }
        }
    }
}

enum WifiPhoto {
    private static var url: URL {
        URL.applicationSupportDirectory.appending(path:"Casita",directoryHint:.isDirectory).appending(path:"wifi-profile.jpg")
    }
    static func load() -> UIImage? {
        guard let data = try? Data(contentsOf:url) else { return nil }
        return UIImage(data:data)
    }
    static func remove() throws {
        if FileManager.default.fileExists(atPath:url.path) { try FileManager.default.removeItem(at:url) }
    }
    static func save(_ data: Data) throws -> UIImage {
        let options: [String:Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String:true,
            kCGImageSourceCreateThumbnailWithTransform as String:true,
            kCGImageSourceThumbnailMaxPixelSize as String:1000
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
        let image = UIImage(cgImage:thumbnail)
        guard let jpeg = image.jpegData(compressionQuality:0.84) else { throw CocoaError(.fileWriteUnknown) }
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try jpeg.write(to:url,options:[.atomic,.completeFileProtection])
        var file = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
        return image
    }
}
