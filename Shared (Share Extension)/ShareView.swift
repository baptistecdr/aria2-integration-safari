import Aria2IntegrationCore
import Aria2IntegrationShare
import SwiftUI

@MainActor
final class ShareModel: ObservableObject {
    enum State: Equatable {
        case loading
        case unsupported
        case noServers
        case ready
        case sending
        case sent
        case failed(String)
    }

    @Published private(set) var state: State = .loading
    /// The downloads left to send.
    @Published private(set) var payloads: [SharedPayload] = []
    @Published private(set) var sentCount = 0
    @Published var selectedServerID: String?
    let servers: [Aria2Server]

    private let extensionItems: [NSExtensionItem]
    private let onFinish: () -> Void

    init(extensionItems: [NSExtensionItem], onFinish: @escaping () -> Void) {
        self.extensionItems = extensionItems
        self.onFinish = onFinish
        servers = OptionsStore.servers()
        let lastServerID = OptionsStore.lastServerID()
        selectedServerID = (servers.first { $0.id == lastServerID } ?? servers.first)?.id
    }

    func load() async {
        guard !servers.isEmpty else {
            state = .noServers
            return
        }
        payloads = await SharedPayload.load(from: extensionItems)
        state = payloads.isEmpty ? .unsupported : .ready
    }

    /// Only from `.ready` or `.failed`, so a double tap queued before `.sending` is published adds nothing twice.
    var canSend: Bool {
        switch state {
        case .ready, .failed: !payloads.isEmpty && servers.contains { $0.id == selectedServerID }
        default: false
        }
    }

    func send() async {
        guard canSend, let server = servers.first(where: { $0.id == selectedServerID }) else { return }
        state = .sending
        let (remaining, error) = await server.add(payloads)
        if remaining.count < payloads.count {
            OptionsStore.save(lastServerID: server.id)
        }
        sentCount += payloads.count - remaining.count
        payloads = remaining
        if let error {
            state = .failed(error.localizedDescription)
            return
        }
        state = .sent
        try? await Task.sleep(nanoseconds: 800_000_000)
        onFinish()
    }

    func cancel() {
        onFinish()
    }
}

struct ShareView: View {
    @ObservedObject var model: ShareModel

    var body: some View {
        #if os(iOS)
        NavigationStack {
            content
                .navigationTitle("Aria2 Integration")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { cancelButton }
                    ToolbarItem(placement: .confirmationAction) { sendButton }
                }
        }
        .task { await model.load() }
        #else
        // A macOS share sheet has no toolbar: show the title and the buttons in the view itself.
        VStack(spacing: 0) {
            Text("Aria2 Integration")
                .font(.headline)
                .padding(.top, 12)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Spacer()
                cancelButton.keyboardShortcut(.cancelAction)
                sendButton.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(minWidth: 420, minHeight: 320)
        .task { await model.load() }
        #endif
    }

    private var cancelButton: some View {
        Button("Cancel") { model.cancel() }
    }

    private var sendButton: some View {
        Button("Send") { Task { await model.send() } }
            .disabled(!model.canSend)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .noServers:
            message("No server configured",
                    systemImage: "server.rack",
                    detail: "Add a server in the Aria2 Integration extension settings in Safari, then try again.")
        case .unsupported:
            message("Nothing to send",
                    systemImage: "link.badge.plus",
                    detail: "Share links, magnet links, or torrent and metalink files.")
        case .sent:
            message("Sent", systemImage: "checkmark.circle.fill", detail: nil)
        case .ready, .sending, .failed:
            form
        }
    }

    private var form: some View {
        Form {
            // Above the downloads, as their list can be long.
            if case let .failed(error) = model.state {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    if model.sentCount > 0 {
                        Text("Already sent: \(model.sentCount). Only the downloads below are left to send.")
                    }
                }
            }
            Section("Server") {
                Picker("Server", selection: $model.selectedServerID) {
                    ForEach(model.servers) { server in
                        Text(server.name).tag(Optional(server.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Section(model.payloads.count > 1 ? "Downloads (\(model.payloads.count))" : "Download") {
                ForEach(model.payloads, id: \.self) { payload in
                    Text(payload.displayText)
                        .lineLimit(model.payloads.count > 1 ? 2 : 4)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .disabled(model.state == .sending)
        .overlay {
            if model.state == .sending {
                ProgressView()
            }
        }
    }

    private func message(_ title: LocalizedStringKey, systemImage: String, detail: LocalizedStringKey?) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
                // Decorative: the title below says the same.
                .accessibilityHidden(true)
            Text(title).font(.headline)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
    }
}
