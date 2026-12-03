//
//  GameVersionNamesTests.swift
//  WhiskyKitTests
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import Foundation
import Testing
@testable import WhiskyKit

struct GameVersionNamesTests {
    let wikitext = """
    == 2026 ==
    === 19.X Updates ===

    ==== 19.1.0 ====
    December 2, 2026

    * Christmas has started.

    ==== 19.0.1 ====
    November 3, 2026 (iOS and Android only)

    * Increased the Ad Rewards limit.

    ==== 19.0.0 ====
    October 31, 2026

    * Horse Mode is no longer available.

    September 29, 2026
    * New role.

    ==== 18.0.0 ====
    August 18, 2026
    * New role.
    """

    @Test func readsReleasesAndNamesDateVersions() {
        let releases = GameVersionNames.parse(wikitext: wikitext)
        #expect(releases.map(\.name) == ["19.1.0", "19.0.1", "19.0.0", "18.0.0"])
        #expect(releases[1].mobileOnly)
        #expect(releases[2].dateVersion == "2026.9.29")
        #expect(GameVersionNames.name(for: "2026.12.1", in: releases) == "19.1.0")
        #expect(GameVersionNames.name(for: "2026.9.29", in: releases) == "19.0.0")
        #expect(GameVersionNames.name(for: "2025.1.1", in: releases) == nil)
        #expect(GameVersionNames.label(for: "2026.12.1", in: releases) == "19.1.0 (2026.12.1)")
        // Steam's step back from 19.1.0 skips the phone-only 19.0.1.
        #expect(GameVersionNames.previous(before: "2026.12.1", in: releases)?.name == "19.0.0")
    }

    @Test func releaseDatesComeFromTheWikiUnlessItLags() throws {
        let releases = GameVersionNames.parse(wikitext: wikitext)
        let steam = Date(timeIntervalSince1970: 1_796_234_277) // 2026-12-02
        let dates = try #require(GameVersionNames.releaseDates(steamUpdated: steam, in: releases))
        #expect(ModGameVersion.dateVersion(of: dates.latest) == "2026.12.2")
        #expect(dates.previous.map(ModGameVersion.dateVersion(of:)) == "2026.9.29")
        // Steam updated weeks after the wiki's newest version: the wiki is behind.
        let later = steam.addingTimeInterval(20 * 86_400)
        #expect(GameVersionNames.releaseDates(steamUpdated: later, in: releases) == nil)
    }

    @Test func readmeNamesAVersionByItsPublicName() {
        let releases = GameVersionNames.parse(wikitext: wikitext)
        #expect(GameVersionNames.statedVersion(
            in: "# Town of Us\nWorks with Among Us v19.0.0 on Steam.", releases: releases
        ) == "2026.9.29")
        // Phone-only versions and unrelated numbers don't count.
        #expect(GameVersionNames.statedVersion(in: "Among Us 19.0.1", releases: releases) == nil)
        #expect(GameVersionNames.statedVersion(in: "BepInEx 6.0.0", releases: releases) == nil)
    }

    @Test func readsBranchesFromSteamCache() {
        let data = AppInfoFixture.make(appId: 945_360, branches: [
            .init(name: "public", build: 26_576_233), .init(name: "public-previous", build: 25_134_893)
        ])
        let branches = SteamAppInfo.branches(appId: 945_360, in: data)
        #expect(branches["public"]?.buildID == 26_576_233)
        #expect(branches["public-previous"]?.buildID == 25_134_893)
        #expect(SteamAppInfo.branches(appId: 620, in: data).isEmpty)
    }
}

struct ModDateRuleTests {
    let latestLive = Date(timeIntervalSince1970: 1_796_234_277) // 2026-12-02
    let previousLive = Date(timeIntervalSince1970: 1_790_701_233) // 2026-09-29

    @Test func modBeforeTheUpdateNeedsThePreviousVersion() {
        let published = Date(timeIntervalSince1970: 1_794_810_440) // 2026-11-16
        #expect(ModGameVersion.required(
            published: published, latestLive: latestLive, previousLive: previousLive, stated: nil
        ) == "2026.9.29")
    }

    @Test func modAfterTheUpdateSupportsIt() {
        let published = latestLive.addingTimeInterval(86_400)
        let required = ModGameVersion.required(
            published: published, latestLive: latestLive, previousLive: previousLive, stated: "2026.9.29"
        )
        #expect(required == "2026.12.2")
        // The game's own date for that version is a day earlier: the same release.
        #expect(ModGameVersion.matches(required ?? "", "2026.12.1"))
        #expect(!ModGameVersion.isOlder("2026.12.2", than: "2026.12.1"))
    }

    @Test func noDatesFallsBackToWhatTheReleaseSays() {
        #expect(ModGameVersion.required(
            published: nil, latestLive: latestLive, previousLive: previousLive, stated: "2026.9.29"
        ) == "2026.9.29")
    }
}

/// A minimal `appinfo.vdf` in the format with a key table (0x29).
enum AppInfoFixture {
    struct Branch {
        let name: String
        let build: UInt32
    }

    static func make(appId: UInt32, branches: [Branch]) -> Data {
        var keys: [String] = []
        func key(_ name: String) -> UInt32 {
            if let index = keys.firstIndex(of: name) { return UInt32(index) }
            keys.append(name)
            return UInt32(keys.count - 1)
        }
        var body = Data()
        func u32(_ value: UInt32, _ out: inout Data) {
            withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) }
        }
        func open(_ name: String) { body.append(0); u32(key(name), &body) }
        func int(_ name: String, _ value: UInt32) { body.append(2); u32(key(name), &body); u32(value, &body) }
        func close() { body.append(8) }
        open("appinfo"); open("depots"); open("branches")
        for branch in branches {
            open(branch.name); int("buildid", branch.build); int("timeupdated", 1_790_000_000); close()
        }
        close(); close(); close(); close()

        var entry = Data(count: 4 + 4 + 8 + 20 + 4 + 20)
        entry.append(body)
        var file = Data()
        u32(0x0756_4429, &file)
        u32(1, &file)
        var record = Data()
        u32(appId, &record)
        u32(UInt32(entry.count), &record)
        record.append(entry)
        u32(0, &record)
        let tableOffset = UInt64(16 + record.count)
        withUnsafeBytes(of: tableOffset.littleEndian) { file.append(contentsOf: $0) }
        file.append(record)
        u32(UInt32(keys.count), &file)
        for name in keys { file.append(contentsOf: Array(name.utf8) + [0]) }
        return file
    }
}
