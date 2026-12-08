import Foundation

enum APIClient {
    struct ModelsResponse: Decodable {
        struct Item: Decodable { let id: String }
        let data: [Item]
    }

    struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    static func models(baseURL: String, apiKey: String) async throws -> [String] {
        let url = try endpoint(baseURL, path: "models")
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        return try JSONDecoder().decode(ModelsResponse.self, from: data).data.map(\.id).sorted()
    }

    static func chat(baseURL: String, apiKey: String, model: String, messages: [ChatMessage]) async throws -> String {
        let url = try endpoint(baseURL, path: "chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] }
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        return decoded.choices.first?.message.content ?? "Модель вернула пустой ответ."
    }

    private static func endpoint(_ base: String, path: String) throws -> URL {
        let trimmed = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + "/" + path) else {
            throw NSError(domain: "AIHub", code: 1, userInfo: [NSLocalizedDescriptionKey: "Неверный API URL"])
        }
        return url
    }

    private static func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8) ?? "Нет подробностей"
            throw NSError(domain: "AIHub", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "API ошибка \(http.statusCode): \(detail)"])
        }
    }
}
