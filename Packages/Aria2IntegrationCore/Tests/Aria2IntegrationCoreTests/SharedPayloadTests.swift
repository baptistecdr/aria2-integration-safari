import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Aria2IntegrationShare

@Suite("SharedPayload")
struct SharedPayloadTests {
    private func item(_ providers: NSItemProvider...) -> NSExtensionItem {
        let item = NSExtensionItem()
        item.attachments = providers
        return item
    }

    private func linkProvider(_ link: String) -> NSItemProvider {
        NSItemProvider(object: NSURL(string: link)!)
    }

    private func temporaryFile(named name: String, contents: Data) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name)
        try contents.write(to: file)
        return file
    }

    private let torrentData = Data("d4:infod4:name6:ubuntuee".utf8)
    private let metalinkData = Data("<metalink/>".utf8)

    @Test("A web link without a suggested name is sent as a URI, not as a torrent")
    func webLinkIsURI() async {
        let link = "https://n3zy9n.debrid.it/dl/5epfbx8e738/Tulsa%20King%20-%20S04E04%20-%20Case%20d%C3%A9part%202160p.DV.HDR.x265-Amen.mkv"
        let provider = linkProvider(link)
        #expect(provider.suggestedName == nil)

        let payload = await SharedPayload.load(from: [item(provider)])

        #expect(payload == [.uri(link)])
    }

    @Test("A magnet link is sent as a URI")
    func magnetIsURI() async {
        let magnet = "magnet:?xt=urn:btih:c9e15763f722f23e98a29decdfae341b98d53056&dn=ubuntu"

        let payload = await SharedPayload.load(from: [item(linkProvider(magnet))])

        #expect(payload == [.uri(magnet)])
    }

    @Test("A remote link to a .torrent file is sent as a URI for aria2 to fetch")
    func remoteTorrentLinkIsURI() async {
        let link = "https://releases.ubuntu.com/ubuntu.iso.torrent"

        let payload = await SharedPayload.load(from: [item(linkProvider(link))])

        #expect(payload == [.uri(link)])
    }

    @Test("A local .torrent file is sent as a torrent")
    func localTorrentFile() async throws {
        let file = try temporaryFile(named: "ubuntu.torrent", contents: torrentData)
        let provider = try #require(NSItemProvider(contentsOf: file))

        let payload = await SharedPayload.load(from: [item(provider)])

        guard payload.count == 1, case let .torrent(data, name) = payload[0] else {
            Issue.record("Expected a torrent, got \(String(describing: payload))")
            return
        }
        #expect(data == torrentData)
        #expect(name.hasPrefix("ubuntu"))
    }

    @Test("Torrent data typed as org.bittorrent.torrent is sent as a torrent")
    func torrentTypedData() async {
        let provider = NSItemProvider()
        provider.suggestedName = "debian.torrent"
        provider.registerDataRepresentation(forTypeIdentifier: SharedPayload.torrentTypeIdentifier, visibility: .all) { completion in
            completion(self.torrentData, nil)
            return nil
        }

        let payload = await SharedPayload.load(from: [item(provider)])

        #expect(payload == [.torrent(torrentData, name: "debian.torrent")])
    }

    @Test("A local file that is not a torrent is rejected")
    func otherLocalFileIsRejected() async throws {
        let file = try temporaryFile(named: "notes.txt", contents: Data("hello".utf8))
        let provider = try #require(NSItemProvider(contentsOf: file))

        let payload = await SharedPayload.load(from: [item(provider)])

        #expect(payload.isEmpty)
    }

    @Test("Nothing shared gives no payload")
    func nothingShared() async {
        #expect(await SharedPayload.load(from: []).isEmpty)
        #expect(await SharedPayload.load(from: [NSExtensionItem()]).isEmpty)
    }

    @Test("Returns every link and file, in order and without duplicates")
    func severalAttachments() async throws {
        let torrent = try #require(NSItemProvider(contentsOf: temporaryFile(named: "ubuntu.torrent", contents: torrentData)))
        let metalink = try #require(NSItemProvider(contentsOf: temporaryFile(named: "debian.meta4", contents: metalinkData)))

        let payloads = await SharedPayload.load(from: [
            item(linkProvider("https://example.com/b.zip"), torrent, linkProvider("https://example.com/a.zip")),
            item(linkProvider("https://example.com/b.zip"), metalink),
        ])

        try #require(payloads.count == 4)
        #expect(payloads[0] == .uri("https://example.com/b.zip"))
        #expect(payloads[2] == .uri("https://example.com/a.zip"))
        guard case .torrent(torrentData, _) = payloads[1], case .metalink(metalinkData, _) = payloads[3] else {
            Issue.record("Expected a torrent and a metalink, got \(payloads)")
            return
        }
    }

    @Test("A local metalink file is sent as a metalink", arguments: ["debian.metalink", "debian.META4"])
    func localMetalinkFile(name: String) async throws {
        let provider = try #require(NSItemProvider(contentsOf: temporaryFile(named: name, contents: metalinkData)))

        let payloads = await SharedPayload.load(from: [item(provider)])

        guard payloads.count == 1, case .metalink(metalinkData, _) = payloads[0] else {
            Issue.record("Expected a metalink, got \(payloads)")
            return
        }
    }

    @Test("Data typed as a metalink is sent as a metalink, even without its extension")
    func metalinkTypedData() async {
        let provider = NSItemProvider()
        provider.suggestedName = "debian"
        provider.registerDataRepresentation(forTypeIdentifier: SharedPayload.metalinkTypeIdentifier, visibility: .all) { completion in
            completion(self.metalinkData, nil)
            return nil
        }

        #expect(await SharedPayload.load(from: [item(provider)]) == [.metalink(metalinkData, name: "debian")])
    }

    @Test("Returns the links of a shared text")
    func linksInText() async {
        let text = NSItemProvider(object: "First https://example.com/a.zip,\nthen magnet:?xt=urn:btih:abc&dn=b" as NSString)

        #expect(await SharedPayload.load(from: [item(text)]) == [.uri("https://example.com/a.zip"), .uri("magnet:?xt=urn:btih:abc&dn=b")])
    }

    @Test("Returns the links of a text shared as an item, as Safari does for the selected text")
    func linksInTextItem() async {
        let text = NSItemProvider(item: "https://example.com/a.zip https://example.com/b.zip" as NSString, typeIdentifier: UTType.plainText.identifier)

        #expect(await SharedPayload.load(from: [item(text)]) == [.uri("https://example.com/a.zip"), .uri("https://example.com/b.zip")])
    }

    @Test("Ignores the links of a text shared with a link")
    func textWithLink() async {
        let text = NSItemProvider(object: "Found on https://social.example/post" as NSString)

        #expect(await SharedPayload.load(from: [item(text, linkProvider("https://example.com/a.zip"))]) == [.uri("https://example.com/a.zip")])
    }

    @Test("Reads the links of a text without duplicates")
    func payloadsInText() {
        #expect(SharedPayload.payloads(inText: "https://a.test/1\nhttps://a.test/2 https://a.test/1") == [.uri("https://a.test/1"), .uri("https://a.test/2")])
        #expect(SharedPayload.payloads(inText: "no link").isEmpty)
    }

    @Test("Recognizes a file by its type, or else by its name")
    func fileData() {
        #expect(SharedPayload(data: torrentData, fileName: "a.torrent") == .torrent(torrentData, name: "a.torrent"))
        #expect(SharedPayload(data: metalinkData, fileName: "a.meta4", typeIdentifier: "public.data") == .metalink(metalinkData, name: "a.meta4"))
        #expect(SharedPayload(data: torrentData, fileName: "a", typeIdentifier: SharedPayload.torrentTypeIdentifier) == .torrent(torrentData, name: "a"))
        #expect(SharedPayload(data: torrentData, fileName: "a.txt") == nil)
    }

    /// Same cases as `extractLinks` in test/domain/capture-rules.spec.ts.
    @Test("Leaves out the punctuation around a link", arguments: [
        ("See https://example.com/a.zip.", ["https://example.com/a.zip"]),
        ("(https://example.com/a.zip)", ["https://example.com/a.zip"]),
        ("https://example.com/a_(1)", ["https://example.com/a_(1)"]),
        ("<HTTPS://example.com/a.zip> \"ftp://example.com/b\"", ["HTTPS://example.com/a.zip", "ftp://example.com/b"]),
        ("sftp://example.com/a?b=c#d", ["sftp://example.com/a?b=c#d"]),
        ("no link, mailto:a@example.com", []),
    ])
    func extractLinks(text: String, links: [String]) {
        #expect(SharedPayload.extractLinks(from: text) == links)
    }

    @Test("Skips unsupported attachments")
    func skipsUnsupportedAttachments() async {
        let text = NSItemProvider(object: "just some text" as NSString)
        let link = "https://example.com/file.zip"

        let payload = await SharedPayload.load(from: [item(text, linkProvider(link))])

        #expect(payload == [.uri(link)])
    }

    @Test("Displays the URI or the torrent name")
    func displayText() {
        #expect(SharedPayload.uri("https://example.com/a.zip").displayText == "https://example.com/a.zip")
        #expect(SharedPayload.torrent(torrentData, name: "ubuntu.torrent").displayText == "ubuntu.torrent")
    }
}
