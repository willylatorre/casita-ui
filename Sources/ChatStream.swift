import Foundation

enum ChatStreamEvent {
    case preview(String)
    case result(ChatReply)
    case failure(String)
}

// A complete SSE event ends with an empty line. Do not decode or expose
// a partial result even if its JSON happens to parse before that boundary.
struct ChatStreamParser {
    private var event = ""
    private var data = ""
    private var hasData = false

    mutating func consume(_ raw: String) throws -> ChatStreamEvent? {
        let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
        guard line.utf8.count <= 32_768 else { throw APIError("Chat event is too large.") }
        if line.isEmpty {
            defer { event = ""; data = ""; hasData = false }
            guard hasData else { return nil }
            let bytes = Data(data.utf8)
            switch event {
            case "preview":
                struct Preview: Decodable { let answer: String }
                let answer = try JSONDecoder().decode(Preview.self,from:bytes).answer
                guard answer.utf16.count <= 1200 else { throw APIError("Chat preview is too large.") }
                return .preview(answer)
            case "result":
                return .result(try JSONDecoder().decode(ChatReply.self,from:bytes))
            case "error":
                struct Failure: Decodable { let error: String }
                return .failure(try JSONDecoder().decode(Failure.self,from:bytes).error)
            default: return nil
            }
        }
        if line.hasPrefix(":") { return nil }
        let parts = line.split(separator:":",maxSplits:1,omittingEmptySubsequences:false)
        guard let field = parts.first else { return nil }
        var value = parts.count == 2 ? String(parts[1]) : ""
        if value.hasPrefix(" ") { value.removeFirst() }
        switch field {
        case "event": event = value
        case "data":
            if hasData { data += "\n" }
            data += value
            hasData = true
            guard data.utf8.count <= 32_768 else { throw APIError("Chat event is too large.") }
        default: break
        }
        return nil
    }
}

extension CasitaAPI {
    @MainActor
    func chat(message: String, history: [[String:String]], onPreview: (String) -> Void) async throws -> ChatReply {
        let payload: [String:Any] = ["message":message,"history":history]
        var streaming = request("chat/stream",method:"POST",body:payload)
        streaming.setValue("text/event-stream",forHTTPHeaderField:"Accept")
        streaming.timeoutInterval = 40
        let (bytes,response) = try await URLSession.shared.bytes(for:streaming)
        guard let http = response as? HTTPURLResponse else { throw APIError("Invalid chat response.") }
        // Only an absent route triggers compatibility fallback. Never retry an
        // interrupted generation or an error that may already have incurred a charge.
        if http.statusCode == 404 || http.statusCode == 405 {
            try Task.checkCancellation()
            var fallback = request("chat",method:"POST",body:payload)
            fallback.timeoutInterval = 30
            return try JSONDecoder().decode(ChatReply.self,from:await send(fallback))
        }
        guard http.statusCode == 200 else {
            if http.statusCode == 503 { throw APIError("Chat is disabled on this gateway.") }
            if http.statusCode == 429 { throw APIError("Try again in a minute.") }
            throw APIError("Chat returned HTTP \(http.statusCode).")
        }
        guard http.value(forHTTPHeaderField:"Content-Type")?.lowercased().hasPrefix("text/event-stream") == true else {
            throw APIError("Unexpected chat response format.")
        }
        var parser = ChatStreamParser()
        // Parse raw LF boundaries so empty SSE separator lines are preserved,
        // including when the network splits UTF-8 or CRLF across chunks.
        var buffer: [UInt8] = []
        buffer.reserveCapacity(1024)
        for try await byte in bytes {
            if byte != 10 {
                buffer.append(byte)
                guard buffer.count <= 32_768 else { throw APIError("Chat event is too large.") }
                continue
            }
            try Task.checkCancellation()
            let line = String(decoding:buffer,as:UTF8.self)
            buffer.removeAll(keepingCapacity:true)
            guard let event = try parser.consume(line) else { continue }
            switch event {
            case .preview(let answer): onPreview(answer)
            case .result(let reply): return reply
            case .failure(let error): throw APIError(error)
            }
        }
        throw APIError("Chat stream ended before a complete reply. Try again.")
    }
}
