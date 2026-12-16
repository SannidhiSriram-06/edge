import Foundation

/// Searching the web for a message. Only the message's text leaves the Mac, and only with search on.
enum WebSearch {
    struct Response: Decodable {
        struct Result: Decodable { let title: String; let url: String; let content: String }
        let results: [Result]
    }
    static let fileName = "Web search results.txt"

    static func search(_ question: String) async throws -> Upload {
        guard let key = TavilyKey.value else { throw ServiceError(message: "Add your Tavily API key in Settings → Chat to search the web.") }
        var request = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")
        // Tavily takes short queries; a pasted document would be refused.
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": String(question.prefix(400)), "max_results": 5, "search_depth": "basic"])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 401, 403: throw ServiceError(message: "Tavily refused the API key. Check it in Settings → Chat.")
        case 429, 432, 433: throw ServiceError(message: "Tavily's search limit is used up for this key.")
        default: throw ServiceError(message: "Tavily couldn't search just now (\(status)).")
        }
        let results = try JSONDecoder().decode(Response.self, from: data).results
        guard !results.isEmpty else { throw ServiceError(message: "The web search found nothing. Turn search off to send anyway.") }
        let body = results.enumerated().map { "[\($0 + 1)] \($1.title)\n\($1.url)\n\($1.content.prefix(2000))" }.joined(separator: "\n\n")
        let text = "Web search results for this message, fetched just now. Answer from them where relevant and cite them as [1], [2].\n\n\(body)\n"
        return Upload(name: fileName, text: text)
    }
}
