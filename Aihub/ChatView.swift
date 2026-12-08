import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import PDFKit
import QuickLook
import UIKit

struct ChatMessage: Identifiable {
    let id = UUID()
    let role: String
    let content: String
    var attachments: [ChatAttachment] = []
}

struct UpdateManifest: Decodable {
    let version: String
    let downloadURL: URL
    let notes: String?
    enum CodingKeys: String, CodingKey { case version, downloadURL = "download_url", notes }
}

struct ChatView: View {
    @State private var messages: [ChatMessage] = []
    @State private var prompt = ""
    @State private var apiKey = UserDefaults.standard.string(forKey: "apiKey") ?? ""
    @State private var baseURL = UserDefaults.standard.string(forKey: "baseURL") ?? "https://api.openai.com/v1"
    @State private var model = UserDefaults.standard.string(forKey: "model") ?? "gpt-4o-mini"
    @State private var models: [String] = ["gpt-4o-mini"]
    @State private var showingSettings = false
    @State private var isSending = false
    @State private var errorText: String?
    @State private var attachments: [ChatAttachment] = []
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showingFilePicker = false
    @State private var previewURL: URL?
    @State private var updateStatus: String?
    @State private var updateURL: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.purple)
                    Text("AI Hub").font(.title2.bold())
                    Spacer()
                    Button { showingSettings = true } label: { Image(systemName: "slider.horizontal.3").font(.title3) }
                }.padding()

                HStack {
                    Text("Модель").foregroundStyle(.secondary)
                    Spacer()
                    Picker("Модель", selection: $model) {
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.menu)
                    .onChange(of: model) { _, value in UserDefaults.standard.set(value, forKey: "model") }
                }.padding(.horizontal)
                Divider().padding(.top, 8)

                if messages.isEmpty {
                    Spacer()
                    Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 42)).foregroundStyle(.purple.opacity(0.7))
                    Text("Спроси что-нибудь").font(.title3.bold()).padding(.top, 8)
                    Text("Можно прикреплять фото и документы").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 14) {
                                ForEach(messages) { message in
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(message.role == "user" ? "Вы" : "AI").font(.caption.bold()).foregroundStyle(.secondary)
                                        if !message.content.isEmpty {
                                            Text(message.content).textSelection(.enabled).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                                .background(message.role == "user" ? Color.purple.opacity(0.14) : Color(uiColor: .secondarySystemBackground))
                                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                        }
                                        if !message.attachments.isEmpty {
                                            ForEach(message.attachments) { item in
                                                HStack(spacing: 10) {
                                                    if item.isImage, let image = UIImage(data: item.data) {
                                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                                                    } else {
                                                        Image(systemName: item.isVideo ? "video" : "doc.fill").font(.title2).frame(width: 64, height: 64).background(Color.secondary.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 8))
                                                    }
                                                    VStack(alignment: .leading) {
                                                        Text(item.name).lineLimit(2)
                                                        Text(item.isVideo ? "Видео — приложено" : item.isImage ? "Изображение" : "Файл").font(.caption).foregroundStyle(.secondary)
                                                    }
                                                    Spacer()
                                                }.padding(8).background(Color(uiColor: .secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 12))
                                            }
                                        }
                                        if message.role == "assistant" {
                                            HStack {
                                                Button { saveTextFile(message.content) } label: { Label("Сохранить как файл", systemImage: "square.and.arrow.down") }.font(.caption)
                                                Button { UIPasteboard.general.string = message.content } label: { Image(systemName: "doc.on.doc") }.font(.caption)
                                            }
                                        }
                                    }.id(message.id)
                                }
                                if isSending { ProgressView().padding() }
                            }.padding()
                        }.onChange(of: messages.count) { _, _ in if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }

                if let errorText { Text(errorText).font(.caption).foregroundStyle(.red).padding(.horizontal) }
                if !attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(attachments) { item in
                                HStack(spacing: 5) {
                                    Image(systemName: item.isImage ? "photo" : item.isVideo ? "video" : "doc")
                                    Text(item.name).lineLimit(1).frame(maxWidth: 130)
                                    Button { attachments.removeAll { $0.id == item.id } } label: { Image(systemName: "xmark.circle.fill") }
                                }.font(.caption).padding(8).background(Color.purple.opacity(0.12)).clipShape(Capsule())
                            }
                        }.padding(.horizontal)
                    }
                }

                HStack(alignment: .bottom, spacing: 9) {
                    Menu {
                        PhotosPicker(selection: $photoItems, maxSelectionCount: 8, matching: .images) { Label("Фото", systemImage: "photo") }
                        Button { showingFilePicker = true } label: { Label("Файл или видео", systemImage: "paperclip") }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 27)).foregroundStyle(.purple)
                    }
                    TextField("Напиши сообщение…", text: $prompt, axis: .vertical).lineLimit(1...5).padding(11)
                        .background(Color(uiColor: .secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 18))
                    Button(action: send) {
                        Image(systemName: "arrow.up").font(.headline.bold()).foregroundStyle(.white).frame(width: 42, height: 42).background(Color.purple).clipShape(Circle())
                    }.disabled((prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty) || isSending)
                }.padding()
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) {
                SettingsView(apiKey: $apiKey, baseURL: $baseURL, model: $model, models: $models, updateStatus: $updateStatus, updateURL: $updateURL)
            }
            .fileImporter(isPresented: $showingFilePicker, allowedContentTypes: [.item], allowsMultipleSelection: true, onCompletion: importFiles)
            .onChange(of: photoItems) { _, items in Task { await importPhotos(items) } }
            .quickLookPreview($previewURL)
        }.task { await loadModels() }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                let mime = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
                attachments.append(ChatAttachment(name: "Фото-\(attachments.count + 1).jpg", mimeType: mime, data: data, extractedText: nil))
            }
        }
        photoItems = []
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        do {
            for url in try result.get() {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                var extracted: String? = nil
                if mime == "application/pdf", let pdf = PDFDocument(data: data) {
                    extracted = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
                } else if mime.hasPrefix("text/"), let text = String(data: data, encoding: .utf8) {
                    extracted = text
                }
                attachments.append(ChatAttachment(name: url.lastPathComponent, mimeType: mime, data: data, extractedText: extracted))
            }
        } catch { errorText = error.localizedDescription }
    }

    private func send() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !attachments.isEmpty else { return }
        prompt = ""
        let outgoing = attachments
        attachments = []
        messages.append(ChatMessage(role: "user", content: text.isEmpty ? "Посмотри, пожалуйста, вложения." : text, attachments: outgoing))
        errorText = nil
        isSending = true
        Task {
            do { let answer = try await APIClient.chat(baseURL: baseURL, apiKey: apiKey, model: model, messages: messages); messages.append(ChatMessage(role: "assistant", content: answer)) }
            catch { errorText = error.localizedDescription }
            isSending = false
        }
    }

    private func loadModels() async {
        do { let fetched = try await APIClient.models(baseURL: baseURL, apiKey: apiKey); if !fetched.isEmpty { models = fetched; if !models.contains(model) { model = models[0] } } }
        catch { }
    }

    private func saveTextFile(_ text: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AIHub-ответ-\(Int(Date().timeIntervalSince1970)).md")
        do { try text.data(using: .utf8)?.write(to: url); previewURL = url }
        catch { errorText = "Не удалось создать файл: \(error.localizedDescription)" }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String
    @Binding var models: [String]
    @Binding var updateStatus: String?
    @Binding var updateURL: URL?
    @State private var updateFeed = UserDefaults.standard.string(forKey: "updateFeed") ?? ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Подключение") {
                    TextField("API URL", text: $baseURL).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    SecureField("API-ключ", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Совместимый API должен поддерживать chat/completions. Анализ изображений зависит от модели и провайдера.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Модель") {
                    TextField("Название модели", text: $model).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Загрузить список моделей") { Task { do { models = try await APIClient.models(baseURL: baseURL, apiKey: apiKey); if let first = models.first, !models.contains(model) { model = first } } catch { updateStatus = error.localizedDescription } } }
                }
                Section("Обновления приложения") {
                    TextField("URL JSON-файла обновлений", text: $updateFeed).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    Button("Проверить обновления") { Task { await checkUpdate() } }
                    if let updateStatus { Text(updateStatus).font(.caption) }
                    if let updateURL { Link("Открыть страницу обновления", destination: updateURL) }
                    Text("Лента должна быть JSON: version, download_url, notes. iOS не разрешает приложению тихо устанавливать IPA: обновление открывается по ссылке и требует подписи/подтверждения.").font(.caption).foregroundStyle(.secondary)
                }
                Section { Text("Ключ API и адреса хранятся локально. Не публикуй сборку с личным ключом.").font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle("Настройки")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") {
                UserDefaults.standard.set(apiKey, forKey: "apiKey"); UserDefaults.standard.set(baseURL, forKey: "baseURL"); UserDefaults.standard.set(model, forKey: "model"); UserDefaults.standard.set(updateFeed, forKey: "updateFeed"); dismiss()
            } } }
        }
    }

    private func checkUpdate() async {
        guard let url = URL(string: updateFeed), url.scheme == "https" else { updateStatus = "Укажи HTTPS-ссылку на JSON-файл обновлений."; return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            updateURL = manifest.downloadURL
            if manifest.version.compare(current, options: .numeric) == .orderedDescending {
                updateStatus = "Доступна версия \(manifest.version). \(manifest.notes ?? "")"
            } else { updateStatus = "Установлена последняя версия (\(current))."; updateURL = nil }
        } catch { updateStatus = "Не удалось проверить обновление: \(error.localizedDescription)" }
    }
}
