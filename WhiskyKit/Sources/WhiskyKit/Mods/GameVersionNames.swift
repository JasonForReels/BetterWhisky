//
//  GameVersionNames.swift
//  WhiskyKit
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

/// Among Us's public version names (`19.1.0`) for the date versions in its
/// files (`2026.12.1`).
///
/// The game only carries the date, which is close to the day the version
/// came out. The names come from the Among Us wiki's version history, which
/// lists each name with its release date; a date version gets the PC release
/// dated within a few days of it. Read once a day and kept, so the names
/// show offline too. Names are for showing: mods are matched by date version.
public enum GameVersionNames {
    public struct Release: Equatable, Sendable, Codable {
        public let name: String
        public let year: Int
        public let month: Int
        public let day: Int
        /// Released on phones only, so never on Steam.
        public let mobileOnly: Bool

        /// The release as a date version, `2026.9.29`.
        public var dateVersion: String { "\(year).\(month).\(day)" }
    }

    static let source = URL(string: "https://among-us.fandom.com/api.php") ?? URL(fileURLWithPath: "/")
    static let sourceQuery = "?action=parse&page=Among_Us/Version_history&prop=wikitext&format=json"
    /// How far a date version may be from the release date it names.
    static let toleranceDays = 4

    // MARK: Lookup

    /// The public name for a date version, like `19.1.0` for `2026.12.1`.
    public static func name(for dateVersion: String, in releases: [Release]) -> String? {
        release(for: dateVersion, in: releases)?.name
    }

    /// `19.1.0 (2026.12.1)` when the name is known, else the date version.
    public static func label(for dateVersion: String, in releases: [Release]) -> String {
        name(for: dateVersion, in: releases).map { "\($0) (\(dateVersion))" } ?? dateVersion
    }

    static func release(for dateVersion: String, in releases: [Release]) -> Release? {
        guard let date = day(of: dateVersion) else { return nil }
        return releases.filter { !$0.mobileOnly }
            .compactMap { release in day(of: release.dateVersion).map { (release, abs($0 - date)) } }
            .filter { $0.1 <= toleranceDays }
            .min { $0.1 < $1.1 }?.0
    }

    /// The PC release before the one `dateVersion` names: what Steam's
    /// previous-version branch holds while `dateVersion` is the latest.
    public static func previous(before dateVersion: String, in releases: [Release]) -> Release? {
        guard let current = release(for: dateVersion, in: releases),
              let index = releases.firstIndex(of: current) else { return nil }
        return releases[(index + 1)...].first { !$0.mobileOnly }
    }

    /// When the newest PC version and the one before it came out, from the
    /// wiki, for comparing a mod's release date against. Nil when the wiki
    /// hasn't caught up with Steam yet (Steam moved on more than a few days
    /// after the wiki's newest version), so the caller uses Steam's dates.
    public static func releaseDates(
        steamUpdated: Date?, in releases: [Release]
    ) -> (latest: Date, previous: Date?)? {
        let onPC = releases.filter { !$0.mobileOnly }
        guard let newest = onPC.first, let newestDay = day(of: newest.dateVersion) else { return nil }
        if let steamUpdated, Int(steamUpdated.timeIntervalSince1970 / 86_400) - newestDay > toleranceDays {
            return nil
        }
        let date = { (day: Int) in Date(timeIntervalSince1970: TimeInterval(day) * 86_400) }
        return (date(newestDay), onPC.dropFirst().first.flatMap { day(of: $0.dateVersion) }.map(date))
    }

    /// The game version a mod's README or release notes name by its public
    /// name ("Among Us 19.0.0", "AmongUs/v19.0.0"), as the date version the
    /// wiki gives it. Only names of PC versions count.
    public static func statedVersion(in text: String, releases: [Release]) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"(?<![\d.])v?(\d{1,3}\.\d{1,2}\.\d{1,2})(?![\d.])"#)
        else { return nil }
        let onPC = releases.filter { !$0.mobileOnly }
        for line in text.components(separatedBy: .newlines) {
            let lower = line.lowercased()
            guard lower.contains("among us") || lower.contains("amongus") else { continue }
            let range = NSRange(line.startIndex..., in: line)
            for match in regex.matches(in: line, range: range) {
                guard let found = Range(match.range(at: 1), in: line) else { continue }
                if let release = onPC.first(where: { $0.name == String(line[found]) }) { return release.dateVersion }
            }
        }
        return nil
    }

    /// Whether a date version and a release are the same version.
    public static func matches(_ dateVersion: String, _ release: Release) -> Bool {
        guard let date = day(of: dateVersion), let other = day(of: release.dateVersion) else { return false }
        return abs(date - other) <= toleranceDays
    }

    /// Days since 1970 for a date version, for comparing how far apart two are.
    static func day(of dateVersion: String) -> Int? {
        let parts = ModGameVersion.normalize(dateVersion).split(separator: ".").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return nil }
        return Int(date.timeIntervalSince1970 / 86_400)
    }

    // MARK: Reading the wiki

    /// The releases in the wiki page's text, newest first. A release's date
    /// is the last one listed under its heading (later dates are events).
    static func parse(wikitext: String) -> [Release] {
        guard let heading = try? NSRegularExpression(pattern: #"\n====\s*(\d+\.\d+\.\d+)\s*====\s*\n"#),
              let dated = try? NSRegularExpression(
                pattern: #"^([A-Z][a-z]+) (\d{1,2}), (20\d\d)(.*)$"#, options: .anchorsMatchLines
              ) else { return [] }
        let text = wikitext as NSString
        let headings = heading.matches(in: wikitext, range: NSRange(location: 0, length: text.length))
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                      "October", "November", "December"]
        return headings.enumerated().compactMap { index, match in
            let bodyStart = match.range.location + match.range.length
            let bodyEnd = index + 1 < headings.count ? headings[index + 1].range.location : text.length
            let body = text.substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
            let lines = dated.matches(in: body, range: NSRange(location: 0, length: (body as NSString).length))
            guard let last = lines.last else { return nil }
            let part = { (group: Int) in (body as NSString).substring(with: last.range(at: group)) }
            guard let month = months.firstIndex(of: part(1)), let day = Int(part(2)), let year = Int(part(3))
            else { return nil }
            let note = part(4).lowercased()
            return Release(
                name: text.substring(with: match.range(at: 1)), year: year, month: month + 1, day: day,
                mobileOnly: note.contains("ios") || note.contains("android") || note.contains("mobile")
            )
        }
    }

    // MARK: Fetching

    static var cacheFile: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: Bundle.whiskyBundleIdentifier)
            .appending(path: "AmongUsVersionNames.json")
    }

    /// The releases, read from the wiki at most once a day; the kept copy
    /// when offline, or none.
    public static func releases(session: URLSession = .shared) async -> [Release] {
        let cached = (try? Data(contentsOf: cacheFile)).flatMap { try? JSONDecoder().decode([Release].self, from: $0) }
        let age = (try? cacheFile.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate.map { Date().timeIntervalSince($0) } ?? .infinity
        if let cached, !cached.isEmpty, age < 24 * 60 * 60 { return cached }
        guard let url = URL(string: source.absoluteString + sourceQuery) else { return cached ?? [] }
        var request = URLRequest(url: url)
        request.setValue("BetterWhisky", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await session.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let parsed = json["parse"] as? [String: Any],
              let wikitext = (parsed["wikitext"] as? [String: Any])?["*"] as? String else { return cached ?? [] }
        let releases = parse(wikitext: wikitext)
        guard !releases.isEmpty else { return cached ?? [] }
        try? FileManager.default.createDirectory(
            at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? JSONEncoder().encode(releases).write(to: cacheFile)
        return releases
    }
}
