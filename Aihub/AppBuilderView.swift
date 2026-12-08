import SwiftUI

struct AppBuilderView: View {
    @State private var owner = UserDefaults.standard.string(forKey: "ghOwner") ?? ""
    @State private var repository = UserDefaults.standard.string(forKey: "ghRepo") ?? ""
    @State private var token = UserDefaults.standard.string(forKey: "ghToken") ?? ""
    @State private var platform = "android"
    @State private var target = "apk"
    @State private var architecture = "arm64-v8a"
    @State private var scheme = "AIHub"
    @State private var projectPath = "."
    @State private var status = "Укажи GitHub-репозиторий с исходным проектом и запусти облачную сборку."
    @State private var isRunning = false

    private var targets: [String] {
        platform == "android" ? ["apk", "aab", "so"] : ["ipa", "framework", "xcframework"]
    }
    private var architectures: [String] {
        platform == "android" ? ["arm64-v8a", "armeabi-v7a", "x86", "x86_64", "all"] : ["device", "simulator", "all"]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("GitHub — облачная сборка") {
                    TextField("Владелец / Organization", text: $owner).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Имя репозитория", text: $repository).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("GitHub Personal Access Token", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Токен хранится локально на устройстве. Для запуска workflow нужен доступ Actions: write к репозиторию.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Параметры сборки") {
                    Picker("Платформа", selection: $platform) {
                        Text("Android").tag("android")
                        Text("iOS").tag("ios")
                    }.onChange(of: platform) { _, value in target = value == "android" ? "apk" : "ipa"; architecture = value == "android" ? "arm64-v8a" : "device" }
                    Picker("Формат", selection: $target) { ForEach(targets, id: \.self) { Text($0.uppercased()).tag($0) } }
                    Picker("Архитектура", selection: $architecture) { ForEach(architectures, id: \.self) { Text($0).tag($0) } }
                    TextField("Путь к проекту в репозитории", text: $projectPath).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if platform == "ios" { TextField("Xcode Scheme", text: $scheme).textInputAutocapitalization(.never).autocorrectionDisabled() }
                }
                Section {
                    Button { Task { await launchBuild() } } label: {
                        HStack { Spacer(); if isRunning { ProgressView() } else { Image(systemName: "hammer.fill") }; Text("Запустить облачную сборку"); Spacer() }
                    }.disabled(isRunning || owner.isEmpty || repository.isEmpty || token.isEmpty)
                    Text(status).font(.footnote).textSelection(.enabled)
                    if let url = URL(string: "https://github.com/\(owner)/\(repository)/actions") {
                        Link("Открыть логи и готовые файлы в GitHub Actions", destination: url)
                    }
                } footer: {
                    Text("В репозитории должен находиться Android Gradle-проект, CMake-проект для .so или Xcode-проект для iOS. ИИ может подготовить исходный код в чате; этот модуль запускает сборку уже сохранённого в GitHub проекта.")
                }
            }
            .navigationTitle("App Builder")
            .onDisappear { saveSettings() }
        }
    }

    private func saveSettings() {
        UserDefaults.standard.set(owner, forKey: "ghOwner")
        UserDefaults.standard.set(repository, forKey: "ghRepo")
        UserDefaults.standard.set(token, forKey: "ghToken")
    }

    @MainActor private func launchBuild() async {
        isRunning = true
        status = "Отправляю запрос GitHub Actions…"
        saveSettings()
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repository)/actions/workflows/app-builder.yml/dispatches") else {
            status = "Неверный адрес репозитория."; isRunning = false; return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["ref": "main", "inputs": ["platform": platform, "artifact": target, "architecture": architecture, "project_path": projectPath, "scheme": scheme]]
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode == 204 {
                status = "Сборка поставлена в очередь! Открой GitHub Actions по ссылке выше, чтобы следить за логами и скачать Artifact."
            } else {
                status = "GitHub вернул HTTP \(http.statusCode). Проверь токен, права Actions: write, имя workflow app-builder.yml и ветку main."
            }
        } catch { status = "Не удалось запустить сборку: \(error.localizedDescription)" }
        isRunning = false
    }
}
