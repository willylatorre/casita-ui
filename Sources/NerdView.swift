import SwiftUI
import Charts

struct GatewayStats: Decodable {
    struct Runtime: Decodable {
        let rssBytes, uptimeSeconds: Double
        let eventLoopP95Ms, eventLoopMaxMs: Double?
    }
    struct Storage: Decodable { let lastWriteMs, lastQueryMs: Double? }
    let gatewayId, deviceService: String
    let runtime: Runtime?
    let history: Storage
}

struct NerdView: View {
    let store: Household
    @AppStorage("coffeeLog.v1") private var log = Data()
    @State private var stats: GatewayStats?
    @State private var issue: String?
    @State private var undo = false
    private var entries: [Date] { (try? JSONDecoder().decode([Date].self,from:log)) ?? [] }
    private var days: [Date] {
        let calendar = Calendar.current
        return (-6...0).compactMap { calendar.date(byAdding:.day,value:$0,to:calendar.startOfDay(for:Date())) }
    }
    private func save(_ dates:[Date]) {
        if let data = try? JSONEncoder().encode(dates) { log = data }
    }
    var body: some View {
        let calendar = Calendar.current
        let dates = entries
        let counts = Dictionary(grouping:dates,by:{ calendar.startOfDay(for:$0) }).mapValues { $0.count }
        let today = counts[calendar.startOfDay(for:Date())] ?? 0
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Label("Nespresso",systemImage:"cup.and.saucer").font(.title2.weight(.medium))
                Spacer()
                if !dates.isEmpty {
                    Button("Undo last") { undo = true }.foregroundStyle(Color.pine).font(.subheadline)
                }
            }
            HStack(alignment:.bottom) {
                VStack(alignment:.leading) {
                    Text("\(today)").font(.system(size:54,weight:.medium))
                    Text("Today").foregroundStyle(Color.quiet)
                }
                Spacer()
                VStack(alignment:.trailing) {
                    Text("\(days.reduce(0) { $0 + (counts[$1] ?? 0) })").font(.title)
                    Text("Last 7 days").foregroundStyle(Color.quiet)
                }
            }
            Chart(days,id:\.self) { day in
                BarMark(x:.value("Day",day,unit:.day),y:.value("Coffees",counts[day] ?? 0),width:.ratio(0.56))
                    .foregroundStyle(calendar.isDateInToday(day) ? Color.pine : Color.mint).cornerRadius(5)
            }.chartYScale(domain:0...max(3,days.map { counts[$0] ?? 0 }.max() ?? 0))
                .chartXAxis { AxisMarks(values:.stride(by:.day)) { AxisValueLabel(format:.dateTime.weekday(.narrow)) } }
                .frame(height:140)
            Button { save(dates + [Date()]) } label: {
                Label("Log a coffee",systemImage:"plus").font(.headline).frame(maxWidth:.infinity).padding(.vertical,15)
                    .background(Color.mint,in:Capsule()).foregroundStyle(Color.pine)
            }
            if let last = dates.last {
                Text("Last coffee \(last.formatted(date:.abbreviated,time:.shortened))").font(.footnote)
            }
            Text("Manual log · Only on this iPhone").font(.footnote).foregroundStyle(Color.quiet)
        }.panel().confirmationDialog("Remove the last logged coffee?",isPresented:$undo,titleVisibility:.visible) {
            Button("Remove last coffee",role:.destructive) { save(Array(entries.dropLast())) }
        }
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("Gateway",systemImage:"server.rack").font(.title3.weight(.medium))
                Spacer()
                if !store.demo { Button { Task { await reload() } } label: { Image(systemName:"arrow.clockwise").frame(width:44,height:44) }.accessibilityLabel("Refresh diagnostics") }
            }
            if store.demo { Text("Connect a gateway in Settings to see live diagnostics.").foregroundStyle(Color.quiet) }
            else if let stats {
                LabeledContent(stats.gatewayId,value:stats.deviceService.capitalized)
                if let runtime = stats.runtime {
                    LabeledContent("Memory",value:"\(Int(runtime.rssBytes/1048576)) MiB")
                    LabeledContent("Uptime",value:Duration.seconds(runtime.uptimeSeconds).formatted(.time(pattern:.hourMinuteSecond)))
                    metric("Event loop · p95",runtime.eventLoopP95Ms)
                }
                metric("SQLite · last read",stats.history.lastQueryMs)
                metric("SQLite · last write",stats.history.lastWriteMs)
            }
            if let issue { Text(issue).foregroundStyle(.red) }
        }.panel().task(id:store.session) { await reload() }
    }
    private func metric(_ label:String,_ number:Double?) -> some View {
        LabeledContent(label,value:number.map { $0.formatted(.number.precision(.fractionLength(2))) + " ms" } ?? "—")
    }
    private func reload() async {
        guard let api = store.api else { return }
        do { stats = try await api.get("status"); issue = nil }
        catch { issue = error.localizedDescription }
    }
}
