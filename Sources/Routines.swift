import SwiftUI

struct RoutinesView: View {
    let store: Household
    @Binding var adding: Bool
    @State private var editing: Rule?
    var body: some View {
        if store.canAutomate {
            Text(store.demo ? "Demo routines are previews. Connect the simulator to run them." : "Simulator routines reset when the gateway restarts.")
                .font(.subheadline).foregroundStyle(Color.quiet)
            if store.rules.isEmpty {
                Button { adding = true } label: {
                    HStack { Image(systemName:"plus.circle"); Text("Create a routine"); Spacer() }.panel(.mint)
                }
            }
            ForEach(store.rules) { rule in
                Button { editing = rule } label: {
                    HStack(spacing:16) {
                        Image(systemName:rule.trigger.type == "schedule" ? "clock":"thermometer.medium")
                            .font(.title2).padding(14).background(rule.enabled ? Color.mint : Color.paper,in:Circle())
                        VStack(alignment:.leading,spacing:6) {
                            Text(rule.name).font(.headline)
                            Text(summary(rule)).font(.footnote).foregroundStyle(Color.quiet)
                            Text((store.device(rule.targetId)?.title ?? rule.targetId) + (rule.action.on ? " on":" off")).font(.footnote)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption)
                    }.panel()
                }
            }
            Color.clear.frame(height:1).task { await store.loadRules() }
                .sheet(isPresented:$adding) { RuleEditor(store:store,original:nil) }
                .sheet(item:$editing) { RuleEditor(store:store,original:$0) }
        } else { ContentUnavailableView("Routines need simulator mode",systemImage:"bolt") }
    }
    func summary(_ rule:Rule) -> String {
        if !rule.enabled { return "Disabled" }
        let t = rule.trigger
        if t.type == "schedule" { return String(format:"Daily at %02d:%02d UTC",t.hour ?? 0,t.minute ?? 0) }
        return "Above \((t.aboveC ?? 0).formatted())°C"
    }
}
struct RuleEditor: View {
    let store: Household
    let original: Rule?
    @State private var name = ""
    @State private var enabled = true
    @State private var timed = true
    @State private var time = Date()
    @State private var sensor = ""
    @State private var threshold = 24.0
    @State private var target = ""
    @State private var turnOn = true
    @State private var issue: String?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss
    private var utc: Calendar {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(secondsFromGMT:0)!
        return c
    }
    private var targets: [Device] { store.home.devices.filter { $0.supportsPower } }
    private var sensors: [Device] { store.temperatures.filter { $0.unit == "°C" } }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Routine name",text:$name)
                Toggle("Enabled",isOn:$enabled)
                Section("When") {
                    Picker("Trigger",selection:$timed) { Text("Time").tag(true); Text("Temperature").tag(false) }.pickerStyle(.segmented)
                    if timed {
                        DatePicker("Daily · UTC",selection:$time,displayedComponents:.hourAndMinute).environment(\.timeZone,utc.timeZone)
                    } else {
                        Picker("Sensor",selection:$sensor) { ForEach(sensors) { d in Text(store.room(d.roomId)).tag(d.id) } }
                        Stepper("Above \(threshold.formatted())°C",value:$threshold,in:-40...60,step:0.5)
                    }
                }
                Section("Then") {
                    Picker("Device",selection:$target) { ForEach(targets) { d in Text(d.title).tag(d.id) } }
                    Picker("Power",selection:$turnOn) { Text("Turn on").tag(true); Text("Turn off").tag(false) }
                }
                if let issue { Text(issue).foregroundStyle(.red) }
                if original != nil { Button("Delete routine",role:.destructive) { submit(true) } }
            }.disabled(saving).navigationTitle(original == nil ? "New routine":"Edit routine")
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) { Button("Save") { submit(false) }
                        .disabled(saving || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || target.isEmpty || (!timed && sensor.isEmpty)) }
                }
                .onAppear {
                    target = original?.targetId ?? targets.first?.id ?? ""
                    sensor = original?.trigger.sensorId ?? sensors.first?.id ?? ""
                    guard let r = original else { return }
                    name = r.name; enabled = r.enabled; turnOn = r.action.on
                    timed = r.trigger.type == "schedule"; threshold = r.trigger.aboveC ?? 24
                    time = utc.date(bySettingHour:r.trigger.hour ?? 0,minute:r.trigger.minute ?? 0,second:0,of:Date()) ?? Date()
                }
        }.tint(.pine)
    }
    func submit(_ delete:Bool) {
        let trigger = timed ? Rule.Trigger(type:"schedule",hour:utc.component(.hour,from:time),minute:utc.component(.minute,from:time)) : Rule.Trigger(type:"temperature",sensorId:sensor,aboveC:threshold)
        let rule = Rule(id:original?.id ?? "r" + UUID().uuidString.lowercased().prefix(24),name:name,enabled:enabled,trigger:trigger,targetId:target,action:.init(on:turnOn))
        saving = true
        Task {
            do { try await store.save(rule,delete:delete); dismiss() }
            catch { issue = error.localizedDescription }
            saving = false
        }
    }
}
