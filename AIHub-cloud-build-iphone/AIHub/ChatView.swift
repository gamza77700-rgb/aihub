import SwiftUI

struct ChatMessage: Identifiable {
    let id = UUID()
    let role: String
    let content: String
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "sparkles").foregroundStyle(.purple)
                    Text("AI Hub").font(.title2.bold())
                    Spacer()
                    Button { showingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.title3)
                    }
                }
                .padding()

                HStack {
                    Text("Модель").foregroundStyle(.secondary)
                    Spacer()
                    Picker("Модель", selection: $model) {
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: model) { _, value in UserDefaults.standard.set(value, forKey: "model") }
                }
                .padding(.horizontal)

                Divider().padding(.top, 8)

                if messages.isEmpty {
                    Spacer()
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 42)).foregroundStyle(.purple.opacity(0.7))
                    Text("Спроси что-нибудь").font(.title3.bold()).padding(.top, 8)
                    Text("Выбери модель и начни диалог").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 14) {
                                ForEach(messages) { message in
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(message.role == "user" ? "Вы" : "AI")
                                            .font(.caption.bold()).foregroundStyle(.secondary)
                                        Text(message.content)
                                            .textSelection(.enabled)
                                            .padding(12)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(message.role == "user" ? Color.purple.opacity(0.14) : Color(uiColor: .secondarySystemBackground))
                                            .clipShape(RoundedRectangle(cornerRadius: 14))
                                    }
                                    .id(message.id)
                                }
                                if isSending { ProgressView().padding() }
                            }.padding()
                        }
                        .onChange(of: messages.count) { _, _ in
                            if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                if let errorText {
                    Text(errorText).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }

                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Напиши сообщение…", text: $prompt, axis: .vertical)
                        .lineLimit(1...5)
                        .padding(11)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(Color.purple)
                            .clipShape(Circle())
                    }
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }
                .padding()
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showingSettings) {
                SettingsView(apiKey: $apiKey, baseURL: $baseURL, model: $model, models: $models)
            }
        }
        .task { await loadModels() }
    }

    private func send() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        prompt = ""
        messages.append(ChatMessage(role: "user", content: text))
        errorText = nil
        isSending = true
        Task {
            do {
                let answer = try await APIClient.chat(baseURL: baseURL, apiKey: apiKey, model: model, messages: messages)
                messages.append(ChatMessage(role: "assistant", content: answer))
            } catch {
                errorText = error.localizedDescription
            }
            isSending = false
        }
    }

    private func loadModels() async {
        do {
            let fetched = try await APIClient.models(baseURL: baseURL, apiKey: apiKey)
            if !fetched.isEmpty {
                models = fetched
                if !models.contains(model) { model = models[0] }
            }
        } catch {
            // Keep the default model; model can also be entered manually in Settings.
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var apiKey: String
    @Binding var baseURL: String
    @Binding var model: String
    @Binding var models: [String]

    var body: some View {
        NavigationStack {
            Form {
                Section("Подключение") {
                    TextField("API URL", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    SecureField("API-ключ", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Например: https://api.openai.com/v1 или адрес OpenRouter.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Модель") {
                    TextField("Название модели", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Загрузить список моделей") {
                        Task {
                            do {
                                models = try await APIClient.models(baseURL: baseURL, apiKey: apiKey)
                                if !models.contains(model), let first = models.first { model = first }
                            } catch {
                                // The chat screen will display request errors.
                            }
                        }
                    }
                }
                Section {
                    Text("Ключ хранится локально на устройстве. Не вставляй ключи в общедоступные сборки приложения.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Настройки")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        UserDefaults.standard.set(apiKey, forKey: "apiKey")
                        UserDefaults.standard.set(baseURL, forKey: "baseURL")
                        UserDefaults.standard.set(model, forKey: "model")
                        dismiss()
                    }
                }
            }
        }
    }
}
