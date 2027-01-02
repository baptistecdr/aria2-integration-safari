import Foundation
import UniformTypeIdentifiers

/// A download the user shared to the extension.
public enum SharedPayload: Hashable, Sendable {
    case uri(String)
    case torrent(Data, name: String)
    case metalink(Data, name: String)

    public static let torrentTypeIdentifier = "org.bittorrent.torrent"
    /// Declared by the apps, as the system has no type for these files.
    public static let metalinkTypeIdentifier = "org.metalinker.metalink"

    public var displayText: String {
        switch self {
        case let .uri(uri): uri
        case let .torrent(_, name), let .metalink(_, name): name
        }
    }

    /// Everything aria2 can download among the shared items, in order and without duplicates.
    public static func load(from items: [NSExtensionItem]) async -> [SharedPayload] {
        let providers = items.flatMap { $0.attachments ?? [] }
        var payloads: [SharedPayload] = []
        for provider in providers {
            if let payload = await load(from: provider) {
                payloads.append(payload)
            }
        }
        // An app that shares a link often adds a text about it: read the texts only when they are all there is.
        if payloads.isEmpty {
            for provider in providers {
                payloads += extractLinks(from: await loadText(from: provider) ?? "").map(SharedPayload.uri)
            }
        }
        return withoutDuplicates(payloads)
    }

    /// The links of a text, in order and without duplicates.
    public static func payloads(inText text: String) -> [SharedPayload] {
        withoutDuplicates(extractLinks(from: text).map(SharedPayload.uri))
    }

    /// `nil` when the file is neither a torrent nor a metalink, according to its type or else its name.
    public init?(data: Data, fileName: String, typeIdentifier: String? = nil) {
        guard let kind = FileKind.allCases.first(where: { $0.typeIdentifier == typeIdentifier }) ?? FileKind(fileName: fileName)
        else { return nil }
        self = kind.payload(data, name: fileName)
    }

    private static func withoutDuplicates(_ payloads: [SharedPayload]) -> [SharedPayload] {
        var seen: Set<SharedPayload> = []
        return payloads.filter { seen.insert($0).inserted }
    }

    /// Same rules as `extractLinks` in src/domain/capture-rules.ts.
    static func extractLinks(from text: String) -> [String] {
        let links = #/\b(?:(?:https?|s?ftp)://|magnet:\?)[^\s<>"]+/#.ignoresCase().wordBoundaryKind(.simple)
        return text.matches(of: links).map { match in
            let link = match.output
            // A closing parenthesis belongs to the link only when the link also has an opening one.
            let punctuation = link.contains("(") ? ".,;:!?'»]" : ".,;:!?'»])"
            guard let end = link.lastIndex(where: { !punctuation.contains($0) }) else { return String(link) }
            return String(link[...end])
        }
    }

    /// The files whose content is sent to aria2.
    private enum FileKind: CaseIterable {
        case torrent, metalink

        var typeIdentifier: String {
            switch self {
            case .torrent: torrentTypeIdentifier
            case .metalink: metalinkTypeIdentifier
            }
        }

        private var extensions: [String] {
            switch self {
            case .torrent: ["torrent"]
            case .metalink: ["metalink", "meta4"]
            }
        }

        init?(fileName: String?) {
            let fileExtension = (fileName as NSString?)?.pathExtension.lowercased() ?? ""
            guard let kind = Self.allCases.first(where: { $0.extensions.contains(fileExtension) }) else { return nil }
            self = kind
        }

        func payload(_ data: Data, name: String?) -> SharedPayload {
            switch self {
            case .torrent: .torrent(data, name: name ?? "file.torrent")
            case .metalink: .metalink(data, name: name ?? "file.metalink")
            }
        }
    }

    private static func load(from provider: NSItemProvider) async -> SharedPayload? {
        // A web link (http, https, ftp, magnet...) is always sent as a URI, whatever its file name.
        var sharedFileURL: URL?
        if let url = await loadURL(from: provider) {
            guard url.isFileURL else { return .uri(url.absoluteString) }
            sharedFileURL = url
        }

        let suggestedName = provider.suggestedName
        let typedKind = FileKind.allCases.first { provider.hasItemConformingToTypeIdentifier($0.typeIdentifier) }
        if let kind = typedKind ?? FileKind(fileName: suggestedName),
           let data = await loadData(from: provider, typeIdentifier: typedKind?.typeIdentifier ?? UTType.data.identifier) {
            return kind.payload(data, name: suggestedName ?? sharedFileURL?.lastPathComponent)
        }

        if let sharedFileURL {
            return readFile(at: sharedFileURL)
        }
        return nil
    }

    /// Depending on the sharing app, the URL comes back as an `NSURL` or as its data representation.
    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        if provider.canLoadObject(ofClass: NSURL.self) {
            let url: URL? = await withCheckedContinuation { continuation in
                _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                    continuation.resume(returning: (object as? NSURL) as URL?)
                }
            }
            if let url { return url }
        }

        guard provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
              let item = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)
        else { return nil }
        switch item {
        case let url as URL: return url
        case let data as Data: return URL(dataRepresentation: data, relativeTo: nil)
        case let string as String: return URL(string: string)
        default: return nil
        }
    }

    /// Depending on the sharing app, the text comes back as an object, as the item itself or as its data.
    private static func loadText(from provider: NSItemProvider) async -> String? {
        guard provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) else { return nil }
        if provider.canLoadObject(ofClass: NSString.self) {
            let text: String? = await withCheckedContinuation { continuation in
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    continuation.resume(returning: object as? String)
                }
            }
            if let text { return text }
        }

        switch try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) {
        case let string as String: return string
        case let attributedString as NSAttributedString: return attributedString.string
        case let data as Data: return String(data: data, encoding: .utf8)
        default: return nil
        }
    }

    private static func loadData(from provider: NSItemProvider, typeIdentifier: String) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private static func readFile(at url: URL) -> SharedPayload? {
        guard let kind = FileKind(fileName: url.lastPathComponent) else { return nil }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return kind.payload(data, name: url.lastPathComponent)
    }
}
