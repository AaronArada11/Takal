import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct SharePayload: Codable {
    let id: String
    let rawText: String
    let sourceURL: String?
    let createdAt: Date
}

@MainActor
public final class ShareViewController: UIViewController {
    private static let appGroupID = "group.com.takal.shared"
    private static let pendingPayloadKey = "takal.pending_recipe_import_payload"

    private var extractedText: String = ""
    private var extractedURL: String?

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.systemBackground

        Task {
            await extractSharedContent()
            presentHostView()
        }
    }

    private func presentHostView() {
        let swiftUIView = ShareExtensionSheetView(
            previewText: extractedURL ?? (extractedText.isEmpty ? "Ready to import into Takal" : extractedText),
            onSaveAndOpen: { [weak self] in
                self?.saveAndOpenMainApp()
            },
            onCancel: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            }
        )

        let hosting = UIHostingController(rootView: swiftUIView)
        addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
    }

    private func extractSharedContent() async {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return }

        for item in items {
            if let attributed = item.attributedContentText?.string, !attributed.isEmpty {
                extractedText = attributed
            }
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = await loadURL(from: provider) {
                        extractedURL = url.absoluteString
                        if extractedText.isEmpty {
                            extractedText = url.absoluteString
                        } else if !extractedText.contains(url.absoluteString) {
                            extractedText += "\n\(url.absoluteString)"
                        }
                    }
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let text = await loadText(from: provider), !text.isEmpty {
                        if extractedText.isEmpty {
                            extractedText = text
                        } else if !extractedText.contains(text) {
                            extractedText = "\(text)\n\(extractedText)"
                        }
                    }
                }
            }
        }
    }

    private func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let nsurl = item as? NSURL, let url = nsurl as URL? {
                    continuation.resume(returning: url)
                } else if let data = item as? Data, let str = String(data: data, encoding: .utf8), let url = URL(string: str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    continuation.resume(returning: url)
                } else if let str = item as? String, let url = URL(string: str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                if let str = item as? String {
                    continuation.resume(returning: str)
                } else if let data = item as? Data, let str = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: str)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func saveAndOpenMainApp() {
        let finalText = extractedText.isEmpty ? (extractedURL ?? "") : extractedText
        let payload = SharePayload(
            id: UUID().uuidString,
            rawText: finalText,
            sourceURL: extractedURL,
            createdAt: .now
        )

        if let data = try? JSONEncoder().encode(payload) {
            let defaults = UserDefaults(suiteName: Self.appGroupID) ?? .standard
            defaults.set(data, forKey: Self.pendingPayloadKey)
        }

        var components = URLComponents()
        components.scheme = "takal"
        components.host = "import"
        if !finalText.isEmpty {
            let bounded = String(finalText.prefix(4000))
            components.queryItems = [URLQueryItem(name: "text", value: bounded)]
        }

        guard let deepLink = components.url else {
            extensionContext?.completeRequest(returningItems: nil)
            return
        }

        openContainingApp(url: deepLink) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func openContainingApp(url: URL, completion: @escaping @MainActor () -> Void) {
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:]) { _ in
                    Task { @MainActor in
                        completion()
                    }
                }
                return
            }
            responder = current.next
        }
        completion()
    }
}

private struct ShareExtensionSheetView: View {
    let previewText: String
    let onSaveAndOpen: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Label("Save Recipe to Takal", systemImage: "leaf.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color(red: 0.192, green: 0.361, blue: 0.271))

                Text(previewText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(5)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )

                Spacer()

                Button("Import in Takal", action: onSaveAndOpen)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(.white)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.192, green: 0.361, blue: 0.271))
                    )
            }
            .padding(20)
            .navigationTitle("Takal Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
    }
}
