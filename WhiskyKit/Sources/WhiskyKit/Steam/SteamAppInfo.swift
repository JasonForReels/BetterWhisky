//
//  SteamAppInfo.swift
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

/// What the bottle's Steam client knows about a game's branches: which builds
/// Steam serves, read from its own cache (`appcache/appinfo.vdf`), so nothing
/// is fetched.
public enum SteamAppInfo {
    public struct Branch: Equatable, Sendable {
        public let buildID: Int
        /// When the branch last moved to another build.
        public let updated: Date?
    }

    /// The game's branches (`public`, `public-previous`, …), or empty when
    /// the cache doesn't have the game or has a format this doesn't read.
    public static func branches(appId: Int, bottleURL: URL) -> [String: Branch] {
        guard let steamRoot = SteamLibrary.detectInstall(bottleURL: bottleURL),
              let data = try? Data(
                contentsOf: steamRoot.appending(path: "appcache/appinfo.vdf"), options: .mappedIfSafe
              )
        else { return [:] }
        return branches(appId: appId, in: data)
    }

    static func branches(appId: Int, in data: Data) -> [String: Branch] {
        guard let root = appInfo(appId: appId, in: data),
              case .table(let appinfo)? = root["appinfo"],
              case .table(let depots)? = appinfo["depots"],
              case .table(let branches)? = depots["branches"] else { return [:] }
        var result: [String: Branch] = [:]
        for (name, value) in branches {
            guard case .table(let branch) = value, let build = branch["buildid"]?.integer else { continue }
            result[name] = Branch(
                buildID: build,
                updated: branch["timeupdated"]?.integer.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            )
        }
        return result
    }

    // MARK: Binary key-values

    indirect enum Value {
        case table([String: Value])
        case string(String)
        case int(Int)

        var integer: Int? {
            switch self {
            case .int(let value): value
            case .string(let text): Int(text)
            case .table: nil
            }
        }
    }

    /// The file's versions: 0x29 keeps key names in a table at the end, 0x28
    /// writes them inline.
    static let magicWithStringTable: UInt32 = 0x0756_4429
    static let magicInline: UInt32 = 0x0756_4428

    static func appInfo(appId: Int, in data: Data) -> [String: Value]? {
        var reader = Reader(data: data)
        guard let magic = reader.u32(), magic == magicWithStringTable || magic == magicInline,
              reader.u32() != nil else { return nil }
        var keys: [String]?
        var end = data.count
        if magic == magicWithStringTable {
            guard let offset = reader.u64(), offset > 0, Int(offset) < data.count else { return nil }
            end = Int(offset)
            var table = Reader(data: data, offset: Int(offset))
            guard let count = table.u32() else { return nil }
            keys = (0..<count).compactMap { _ in table.cString() }
        }
        while reader.offset < end {
            guard let entryId = reader.u32(), entryId != 0, let size = reader.u32() else { return nil }
            let next = reader.offset + Int(size)
            if entryId == appId {
                // infoState, lastUpdated, picsToken, sha1, changeNumber, binary sha1.
                reader.offset += 4 + 4 + 8 + 20 + 4 + 20
                return reader.table(keys: keys)
            }
            reader.offset = next
        }
        return nil
    }

    struct Reader {
        let data: Data
        var offset = 0

        mutating func bytes(_ count: Int) -> Data? {
            guard offset + count <= data.count else { return nil }
            defer { offset += count }
            return data.subdata(in: data.startIndex + offset..<data.startIndex + offset + count)
        }

        mutating func u32() -> UInt32? {
            bytes(4).map { $0.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) } }
        }

        mutating func u64() -> UInt64? {
            bytes(8).map { $0.withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(as: UInt64.self)) } }
        }

        mutating func cString() -> String? {
            guard let end = data[(data.startIndex + offset)...].firstIndex(of: 0) else { return nil }
            let text = String(bytes: data[(data.startIndex + offset)..<end], encoding: .utf8) ?? ""
            offset = end - data.startIndex + 1
            return text
        }

        mutating func table(keys: [String]?) -> [String: Value]? {
            var result: [String: Value] = [:]
            while let type = bytes(1)?.first {
                if type == 8 { return result }
                let key: String?
                if let keys {
                    key = u32().flatMap { Int($0) < keys.count ? keys[Int($0)] : nil }
                } else {
                    key = cString()
                }
                guard let key, let value = value(of: type, keys: keys) else { return nil }
                result[key] = value
            }
            return nil
        }

        mutating func value(of type: UInt8, keys: [String]?) -> Value? {
            switch type {
            case 0: table(keys: keys).map { .table($0) }
            case 1: cString().map { .string($0) }
            case 2: u32().map { .int(Int(Int32(bitPattern: $0))) }
            case 7: u64().map { .int(Int(truncatingIfNeeded: $0)) }
            default: nil
            }
        }
    }
}
