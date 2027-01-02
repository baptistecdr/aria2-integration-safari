import Foundation
import Testing
@testable import Aria2IntegrationCore

@Suite("OptionsStore")
struct OptionsStoreTests {
    private let suiteName = "Aria2IntegrationCoreTests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    private static let serializedOptions = """
    {
      "servers": {
        "b": { "uuid": "b", "name": "zeta", "host": "zeta.lan" },
        "a": { "uuid": "a", "name": "Alpha", "host": "alpha.lan", "secret": "token" },
        "c": { "uuid": "c", "name": "beta", "host": "beta.lan" }
      },
      "theme": "auto"
    }
    """

    @Test("Saves the options and reads the servers back sorted by name")
    func savesAndReadsServers() {
        #expect(OptionsStore.save(serializedOptions: Self.serializedOptions, in: defaults))

        let servers = OptionsStore.servers(in: defaults)

        #expect(servers.map(\.name) == ["Alpha", "beta", "zeta"])
        #expect(servers.first?.secret == "token")
    }

    @Test("Always returns the servers with the same name in the same order")
    func sortsSameNames() {
        let uuids = (0 ..< 20).map { String(format: "%02d", $0) }
        let servers = uuids.map { #""\#($0)": { "uuid": "\#($0)", "name": "Localhost" }"# }.joined(separator: ",")
        OptionsStore.save(serializedOptions: #"{ "servers": { \#(servers) } }"#, in: defaults)

        #expect(OptionsStore.servers(in: defaults).map(\.uuid) == uuids)
    }

    @Test("Remembers the last server, also when the options change")
    func lastServer() {
        #expect(OptionsStore.lastServerID(in: defaults) == nil)

        OptionsStore.save(lastServerID: "b", in: defaults)
        OptionsStore.save(serializedOptions: Self.serializedOptions, in: defaults)

        #expect(OptionsStore.lastServerID(in: defaults) == "b")
    }

    @Test("Overwrites the previous options")
    func overwritesPreviousOptions() {
        OptionsStore.save(serializedOptions: Self.serializedOptions, in: defaults)
        OptionsStore.save(serializedOptions: #"{ "servers": {} }"#, in: defaults)

        #expect(OptionsStore.servers(in: defaults).isEmpty)
    }

    @Test("Tells whether the options differ from the saved ones")
    func detectsChanges() {
        #expect(OptionsStore.isChanged(serializedOptions: Self.serializedOptions, in: defaults))

        OptionsStore.save(serializedOptions: Self.serializedOptions, in: defaults)

        #expect(OptionsStore.isChanged(serializedOptions: Self.serializedOptions, in: defaults) == false)
        #expect(OptionsStore.isChanged(serializedOptions: #"{ "servers": {} }"#, in: defaults))
    }

    @Test("Returns no server when nothing was synced yet")
    func emptyWhenNothingSaved() {
        #expect(OptionsStore.servers(in: defaults).isEmpty)
    }

    @Test("Returns no server when the stored options are invalid")
    func emptyWhenInvalid() {
        OptionsStore.save(serializedOptions: "not json", in: defaults)

        #expect(OptionsStore.servers(in: defaults).isEmpty)
    }

    @Test("Does nothing without access to the App Group")
    func noAppGroup() {
        #expect(OptionsStore.save(serializedOptions: Self.serializedOptions, in: nil) == false)
        #expect(OptionsStore.servers(in: nil).isEmpty)
    }
}
