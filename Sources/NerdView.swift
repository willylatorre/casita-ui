import SwiftUI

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
    @State private var stats: GatewayStats?
    @State private var issue: String?
    var body: some View {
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
