import SwiftUI

private struct ChatLine: Identifiable {
    let id = UUID()
    let role: String
    let text: String
}

struct ChatReply: Decodable {
    struct Change: Decodable, Identifiable {
        let id: String
        let on: Bool
        let brightness: Int?
        var label: String { brightness.map { "On · \($0)%" } ?? (on ? "On" : "Off") }
        func allowed(_ device: Device?) -> Bool {
            guard let device, device.available, device.supportsPower,
                  ["light","switch"].contains(device.kind),
                  id.range(of: #"^(light|switch)\.[a-z0-9_]+$"#, options:.regularExpression) != nil else { return false }
            guard let brightness else { return true }
            return on && device.kind == "light" && device.capabilities?.contains("brightness") == true
                && (1...100).contains(brightness)
        }
    }
    let answer: String
    let actions: [Change]
}

struct ChatView: View {
    let store: Household
    @Environment(\.dismiss) private var dismiss
    @State private var messages: [ChatLine] = []
    @State private var draft = ""
    @State private var plan: [ChatReply.Change] = []
    @State private var busy = false
    @State private var generation: Task<Void,Never>?
    @State private var preview = ""
    @State private var issue: String?
    @State private var expires = Date.distantPast

    private var prompt: String { draft.trimmingCharacters(in:.whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Text(store.demo ? "Connect a gateway in Settings to use chat." :
                        "Your message, recent chat and device states go to OpenAI. Review changes before applying.")
                        .font(.footnote).foregroundStyle(Color.quiet)
                    if messages.isEmpty && !store.demo {
                        ForEach(["Which room is warmer?", "Dim the living room to 30% and turn off the desk lamp."],id:\.self) { example in
                            Button(example) { draft = example }.multilineTextAlignment(.leading).panel()
                        }
                    }
                    ForEach(messages) { line in
                        let mine = line.role == "user"
                        Text(line.text).textSelection(.enabled)
                            .padding(mine ? 14 : 0)
                            .background(mine ? Color.mint : Color.clear,in:RoundedRectangle(cornerRadius:18))
                            .frame(maxWidth:.infinity,alignment:mine ? .trailing : .leading)
                    }
                    if !preview.isEmpty {
                        Text(preview).frame(maxWidth:.infinity,alignment:.leading)
                            .accessibilityLabel("Generating response")
                    }
                    if !plan.isEmpty { review }
                    if busy && preview.isEmpty { ProgressView() }
                    if let issue { Text(issue).foregroundStyle(.red).font(.footnote) }
                    Color.clear.frame(height:1).id("chat-bottom")
                }.padding(20)
            }
            .defaultScrollAnchor(messages.isEmpty ? .top : .bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of:preview) { _,_ in proxy.scrollTo("chat-bottom",anchor:.bottom) }
            .onChange(of:messages.last?.id) { _,_ in proxy.scrollTo("chat-bottom",anchor:.bottom) }
            .onChange(of:plan.isEmpty) { _,_ in proxy.scrollTo("chat-bottom",anchor:.bottom) }
            }
            .background(Color.paper)
            .navigationTitle("Ask Casita").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.disabled(busy) }
            .safeAreaInset(edge:.bottom) {
                if plan.isEmpty && !store.demo {
                    HStack {
                        TextField("Ask about your home",text:$draft,axis:.vertical).lineLimit(1...5).disabled(busy)
                            .onChange(of:draft) { _,value in
                                if value.utf16.count > 1200 { draft = String(decoding:value.utf16.prefix(1200),as:UTF16.self) }
                            }
                        if let generation {
                            Button { generation.cancel() } label: {
                                Image(systemName:"stop.circle.fill").font(.title).frame(width:44,height:44)
                            }.accessibilityLabel("Stop response")
                        } else {
                            Button { send() } label: {
                                Image(systemName:"arrow.up.circle.fill").font(.title).frame(width:44,height:44)
                            }.accessibilityLabel("Send").disabled(prompt.isEmpty || busy)
                        }
                    }.padding(.leading,16).padding(.trailing,4).padding(.vertical,4)
                        .background(.white,in:RoundedRectangle(cornerRadius:26)).padding()
                }
            }
        }.tint(.pine).interactiveDismissDisabled(busy)
            .onDisappear { generation?.cancel() }
    }

    private var review: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Review changes").font(.headline)
            ForEach(plan) { change in
                let d = store.device(change.id)
                VStack(alignment:.leading) {
                    LabeledContent(d?.title ?? change.id,value:change.label)
                    Text(change.id).font(.caption).foregroundStyle(Color.quiet)
                }
            }
            HStack {
                Button("Cancel") {
                    plan = []
                    append("Changes canceled.")
                }
                Spacer()
                Button("Apply changes") { apply() }.buttonStyle(.borderedProminent)
            }.disabled(busy)
        }.panel()
    }

    private func append(_ text: String, role: String = "assistant") {
        messages.append(ChatLine(role:role,text:text))
        if messages.count > 40 { messages.removeFirst() }
    }

    private func send() {
        guard !busy, let api = store.api, !prompt.isEmpty, plan.isEmpty else { return }
        let history = messages.suffix(6).map { ["role":$0.role,"text":$0.text] }
        let question = prompt
        let session = store.session
        append(question,role:"user")
        draft = ""
        issue = nil
        preview = ""
        busy = true
        generation = Task { @MainActor in
            defer { busy = false; generation = nil; preview = "" }
            do {
                let reply = try await api.chat(message:question,history:history) { answer in
                    if session == store.session && !Task.isCancelled { preview = answer }
                }
                try Task.checkCancellation()
                guard session == store.session else { throw CancellationError() }
                let actions = reply.actions
                guard !reply.answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                      reply.answer.utf16.count <= 1200,
                      actions.count <= 8, Set(actions.map(\.id)).count == actions.count,
                      actions.allSatisfy({ $0.allowed(store.device($0.id)) }) else {
                    throw APIError("Invalid reply or device capabilities changed. Ask again.")
                }
                append(reply.answer)
                plan = actions
                expires = Date().addingTimeInterval(120)
            } catch {
                // A partial answer must never enter history or become a plan.
                if messages.last?.role == "user" { messages.removeLast() }
                if draft.isEmpty { draft = question }
                issue = Task.isCancelled || error is CancellationError ? "Response stopped." : error.localizedDescription
            }
        }
    }

    private func apply() {
        guard !busy, let api = store.api, !plan.isEmpty else { return }
        let changes = plan
        let session = store.session
        plan = []
        busy = true
        Task { @MainActor in
            defer { busy = false }
            var accepted = 0
            for change in changes {
                guard session == store.session, Date() < expires,
                      change.allowed(store.device(change.id)), !store.busy.contains(change.id) else { break }
                var body: [String:Any] = ["on":change.on]
                if let brightness = change.brightness { body["brightness"] = brightness }
                do {
                    _ = try await api.send(api.request("devices/\(change.id)/control",method:"POST",body:body))
                    accepted += 1
                } catch { break }
            }
            append(accepted == changes.count ? "Gateway accepted all \(accepted) changes." :
                "Stopped. \(accepted) of \(changes.count) confirmed. Check device states before retrying.")
            await store.refresh()
        }
    }
}
