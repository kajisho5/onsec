import Testing
@testable import OnSecCore

@Suite struct StatusTextTests {
    @Test func syncedShowsLastSync() {
        let s = StatusText.make(.synced(errorMs: 12), compact: true, lastSync: "12:00:05", syncing: false, japanese: true)
        #expect(s.level == .ok)
        #expect(s.text.hasPrefix("同期済み "))
        #expect(s.right == "最終同期 12:00:05")
    }

    @Test func syncingReplacesRight() {
        let s = StatusText.make(.synced(errorMs: 12), compact: false, lastSync: "12:00:05", syncing: true, japanese: false)
        #expect(s.right == "Syncing…")
        #expect(StatusText.make(.first, compact: false, lastSync: nil, syncing: true, japanese: true).right == "")
    }

    @Test func levels() {
        #expect(StatusText.make(.unsynced, compact: true, lastSync: nil, syncing: false, japanese: true).level == .stop)
        #expect(StatusText.make(.staleSlow(errorMs: 80), compact: true, lastSync: nil, syncing: false, japanese: true).level == .warn)
    }
}
