import Foundation

struct ChatAttachment: Identifiable {
    let id = UUID()
    let name: String
    let mimeType: String
    let data: Data
    let extractedText: String?

    var isImage: Bool { mimeType.hasPrefix("image/") }
    var isVideo: Bool { mimeType.hasPrefix("video/") }
}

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
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        return try JSONDecoder().decode(ModelsResponse.self, from: data).data.map(\.id).sorted()
    }

    static func chat(baseURL: String, apiKey: String, model: String, messages: [ChatMessage]) async throws -> String {
        let url = try endpoint(baseURL, path: "chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 180

        let payload: [[String: Any]] = messages.map { message in
            if message.role == "user", !message.attachments.isEmpty {
                var parts: [[String: Any]] = [["type": "text", "text": message.content]]
                for attachment in message.attachments {
                    if attachment.isImage {
                        let encoded = attachment.data.base64EncodedString()
                        parts.append(["type": "image_url", "image_url": ["url": "data:\(attachment.mimeType);base64,\(encoded)"]])
                    } else if let extracted = attachment.extractedText, !extracted.isEmpty {
                        parts.append(["type": "text", "text": "Содержимое файла \(attachment.name):\n\(extracted)"])
                    } else if attachment.isVideo {
                        parts.append(["type": "text", "text": "Пользователь приложил видео \(attachment.name) (\(attachment.data.count) байт). Этот API не передаёт видеопоток модели; попроси кадры или описание, если нужно проанализировать видео."])
                    } else {
                        parts.append(["type": "text", "text": "Прикреплён файл: \(attachment.name), тип \(attachment.mimeType), размер \(attachment.data.count) байт. Текстовое содержимое не удалось извлечь."])
                    }
                }
                return ["role": message.role, "content": parts]
            }
            return ["role": message.role, "content": message.content]
        }
        let body: [String: Any] = ["model": model, "messages": payload]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        return decoded.choices.first?.message.content ?? "Модель вернула пустой ответ."
    }

    private static func endpoint(_ base: String, path: String) throws -> URL {
        let trimmed = base.trimmingCharacters(in: CharacterSet(charactersIn: "/ \n\t"))
        guard let url = URL(string: trimmed + "/" + path), url.scheme == "https" || url.scheme == "http" else {
            throw NSError(domain: "AIHub", code: 1, userInfo: [NSLocalizedDescriptionKey: "Неверный API URL"])
        }
        return url
    }
    private static func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8) ?? "Нет подробностей"
            throw NSError(domain: "AIHub", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "API ошибка \(http.statusCode): \(detail)"])
        }
    }
}
