import Testing
@testable import OpenIslandApp

struct AppUpdaterTests {
    @Test
    func configuredOnlyWithFeedAndKey() {
        #expect(AppUpdater.isConfigured(["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "key"]))
        #expect(!AppUpdater.isConfigured(["SUFeedURL": "https://example.com/appcast.xml"]))
        #expect(!AppUpdater.isConfigured(["SUPublicEDKey": "key"]))
        #expect(!AppUpdater.isConfigured(["SUFeedURL": "", "SUPublicEDKey": "key"]))
        #expect(!AppUpdater.isConfigured(nil))
    }
}
