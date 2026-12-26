// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Extracted for NinebotDashX, 2026-12-10.

import Foundation

/// Parsed semantic version (e.g. `v1.3.5`, `v1.6.7.1`, `1.3.1-beta.5`) with SemVer 2.0 + 4-part ordering.
public struct AppSemanticVersion: Equatable, Comparable, Hashable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let revision: Int
    public let prereleaseIdentifiers: [String]

    public var isPrerelease: Bool {
        !prereleaseIdentifiers.isEmpty
    }

    public var coreString: String {
        revision > 0 ? "\(major).\(minor).\(patch).\(revision)" : "\(major).\(minor).\(patch)"
    }

    public var normalizedTag: String {
        if prereleaseIdentifiers.isEmpty {
            return "v\(coreString)"
        }
        return "v\(coreString)-\(prereleaseIdentifiers.joined(separator: "."))"
    }

    public init(major: Int, minor: Int, patch: Int, revision: Int = 0, prereleaseIdentifiers: [String] = []) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.revision = max(0, revision)
        self.prereleaseIdentifiers = prereleaseIdentifiers
    }

    /// Parses strings like `"v1.3.5"`, `"1.6.7.1"`, `"1.3"`, `"v1.3.1-beta.5"`, `"1.3.5+14"`.
    /// Requires at least `major.minor` numeric parts so HTTP codes like `"404"` are rejected.
    public static func parse(_ raw: String) -> AppSemanticVersion? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let plusIdx = s.firstIndex(of: "+") {
            s = String(s[..<plusIdx])
        }
        guard !s.isEmpty else { return nil }

        let corePart: String
        let prereleasePart: String?
        if let dashIdx = s.firstIndex(of: "-") {
            corePart = String(s[..<dashIdx])
            let tail = String(s[s.index(after: dashIdx)...])
            prereleasePart = tail.isEmpty ? nil : tail
        } else {
            corePart = s
            prereleasePart = nil
        }

        let numTokens = corePart.split(separator: ".", omittingEmptySubsequences: false)
        guard numTokens.count >= 2, numTokens.count <= 4 else { return nil }
        var nums: [Int] = []
        nums.reserveCapacity(numTokens.count)
        for token in numTokens {
            guard !token.isEmpty, token.allSatisfy({ $0.isASCII && $0.isNumber }), let val = Int(token) else {
                return nil
            }
            nums.append(val)
        }

        var preIDs: [String] = []
        if let pre = prereleasePart {
            let parts = pre.split(separator: ".", omittingEmptySubsequences: false)
            guard !parts.isEmpty else { return nil }
            for p in parts {
                guard !p.isEmpty, p.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else {
                    return nil
                }
                preIDs.append(String(p))
            }
        }

        return AppSemanticVersion(
            major: nums[0],
            minor: nums[1],
            patch: nums.count >= 3 ? nums[2] : 0,
            revision: nums.count >= 4 ? nums[3] : 0,
            prereleaseIdentifiers: preIDs
        )
    }

    public static func < (lhs: AppSemanticVersion, rhs: AppSemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        if lhs.revision != rhs.revision { return lhs.revision < rhs.revision }

        if lhs.prereleaseIdentifiers.isEmpty && rhs.prereleaseIdentifiers.isEmpty {
            return false
        }
        // Stable version is always greater than prerelease of same core version.
        if lhs.prereleaseIdentifiers.isEmpty { return false }
        if rhs.prereleaseIdentifiers.isEmpty { return true }

        let count = min(lhs.prereleaseIdentifiers.count, rhs.prereleaseIdentifiers.count)
        for idx in 0..<count {
            let a = lhs.prereleaseIdentifiers[idx]
            let b = rhs.prereleaseIdentifiers[idx]
            if a == b { continue }
            let aNum = Int(a)
            let bNum = Int(b)
            switch (aNum, bNum) {
            case let (x?, y?):
                if x != y { return x < y }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                let cmp = a.localizedCaseInsensitiveCompare(b)
                if cmp != .orderedSame { return cmp == .orderedAscending }
            }
        }
        return lhs.prereleaseIdentifiers.count < rhs.prereleaseIdentifiers.count
    }
}

