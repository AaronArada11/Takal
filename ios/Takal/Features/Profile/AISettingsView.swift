import SwiftUI

public struct AISettingsView: View {
    @Environment(AppContainer.self) private var container

    @State private var apiKey: String = ""
    @State private var modelName: String = GeminiLLMClient.defaultModel
    @State private var showKey: Bool = false
    @State private var statusMessage: String?
    @State private var statusIsError: Bool = false
    @State private var isTesting: Bool = false
    @State private var hasLoaded: Bool = false

    private let suggestedModels = [
        "gemini-3.5-flash-lite",
        "gemini-3.6-flash",
        "gemini-3.8-flash"
    ]

    public init() {}

    public var body: some View {
        Form {
            Section {
                HStack {
                    Label("Status", systemImage: container.geminiClient.isConfigured ? "sparkles" : "bolt.slash")
                    Spacer()
                    TagPill(
                        container.geminiClient.isConfigured ? "Gemini Active" : "Offline Fallback",
                        tone: container.geminiClient.isConfigured ? .primary : .secondary
                    )
                }
            } header: {
                Text("On-Device Gemini AI")
            } footer: {
                Text("Used directly from your iPhone for TikTok/caption recipe extraction and meal-plan preference ranking—works even when your laptop is off. All calorie, protein, and budget math stays 100% deterministic.")
            }

            Section("API Key (Stored in iOS Keychain)") {
                HStack {
                    if showKey {
                        TextField("AIza...", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                    } else {
                        SecureField("AIza...", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                    }

                    Button {
                        showKey.toggle()
                    } label: {
                        Image(systemName: showKey ? "eye.slash" : "eye")
                            .foregroundStyle(TakalColors.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showKey ? "Hide API key" : "Show API key")
                }
                .accessibilityIdentifier("aiSettings.apiKeyField")

                TextField("Model ID", text: $modelName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())
                    .accessibilityIdentifier("aiSettings.modelField")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedModels, id: \.self) { preset in
                            Button(preset) {
                                modelName = preset
                            }
                            .font(.caption.monospaced())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(modelName == preset ? TakalColors.accentPrimary.opacity(0.16) : TakalColors.surface)
                            )
                            .foregroundStyle(modelName == preset ? TakalColors.accentPrimary : TakalColors.inkSecondary)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                Button("Save Configuration", systemImage: "checkmark.circle.fill") {
                    saveConfiguration()
                }
                .foregroundStyle(TakalColors.accentPrimary)
                .accessibilityIdentifier("aiSettings.saveButton")

                Button {
                    Task {
                        await runConnectionTest()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                            Text("Testing Gemini…")
                        } else {
                            Label("Test Connection", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                }
                .disabled(isTesting || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .foregroundStyle(TakalColors.accentPrimary)
                .accessibilityIdentifier("aiSettings.testButton")

                if container.geminiClient.isConfigured {
                    Button("Remove API Key", systemImage: "trash", role: .destructive) {
                        container.geminiClient.clearAPIKey()
                        apiKey = ""
                        statusIsError = false
                        statusMessage = "API key removed. Takal will use offline deterministic mode."
                    }
                }
            }

            if let statusMessage {
                Section("Connection Status") {
                    Label {
                        Text(statusMessage)
                            .font(.subheadline)
                            .foregroundStyle(statusIsError ? TakalColors.statusWarning : TakalColors.inkPrimary)
                    } icon: {
                        Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                            .foregroundStyle(statusIsError ? TakalColors.statusWarning : TakalColors.accentPrimary)
                    }
                }
            }

            Section("Privacy & Security") {
                Text("Your Gemini API key is stored locally in this iPhone's Keychain (ThisDeviceOnly) and is never sent anywhere except Google's Gemini API. No personal profile PII is included in prompts.")
                    .font(.caption)
                    .foregroundStyle(TakalColors.inkSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(TakalColors.canvas.ignoresSafeArea())
        .navigationTitle("Gemini AI")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            apiKey = container.geminiClient.loadStoredAPIKey() ?? ""
            modelName = container.geminiClient.currentModel
        }
    }

    private func saveConfiguration() {
        do {
            try container.geminiClient.saveConfiguration(apiKey: apiKey, model: modelName)
            modelName = container.geminiClient.currentModel
            statusIsError = false
            statusMessage = container.geminiClient.isConfigured
                ? "Saved to Keychain (\(modelName))."
                : "API key cleared. Offline fallback active."
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
    }

    private func runConnectionTest() async {
        saveConfiguration()
        guard !statusIsError else { return }
        isTesting = true
        defer { isTesting = false }

        do {
            let confirmation = try await container.geminiClient.testConnection()
            statusIsError = false
            statusMessage = confirmation
        } catch {
            statusIsError = true
            statusMessage = error.localizedDescription
        }
    }
}
