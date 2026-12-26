// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// Modified for NinebotDashX on 2026-12-10.
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package app.ninebot.dash.hotruntime.core.update


/**
 * Parsed semantic version (e.g. `v1.3.5`, `v1.6.7.1`, `1.3.1-beta.5`) with SemVer 2.0 + 4-part ordering.
 */
data class AppSemanticVersion(
    val major: Int,
    val minor: Int,
    val patch: Int,
    val revision: Int = 0,
    val prereleaseIdentifiers: List<String> = emptyList()
) : Comparable<AppSemanticVersion> {

    val isPrerelease: Boolean get() = prereleaseIdentifiers.isNotEmpty()
    val coreString: String
        get() = if (revision > 0) "$major.$minor.$patch.$revision" else "$major.$minor.$patch"
    val normalizedTag: String
        get() = if (prereleaseIdentifiers.isEmpty()) {
            "v$coreString"
        } else {
            "v$coreString-${prereleaseIdentifiers.joinToString(".")}"
        }

    override fun compareTo(other: AppSemanticVersion): Int {
        if (major != other.major) return major.compareTo(other.major)
        if (minor != other.minor) return minor.compareTo(other.minor)
        if (patch != other.patch) return patch.compareTo(other.patch)
        if (revision != other.revision) return revision.compareTo(other.revision)

        if (prereleaseIdentifiers.isEmpty() && other.prereleaseIdentifiers.isEmpty()) return 0
        // Stable version is always greater than prerelease of the same core version.
        if (prereleaseIdentifiers.isEmpty()) return 1
        if (other.prereleaseIdentifiers.isEmpty()) return -1

        val count = minOf(prereleaseIdentifiers.size, other.prereleaseIdentifiers.size)
        for (idx in 0 until count) {
            val a = prereleaseIdentifiers[idx]
            val b = other.prereleaseIdentifiers[idx]
            if (a == b) continue
            val aNum = a.toIntOrNull()
            val bNum = b.toIntOrNull()
            return when {
                aNum != null && bNum != null -> aNum.compareTo(bNum)
                aNum != null -> -1
                bNum != null -> 1
                else -> a.compareTo(b, ignoreCase = true)
            }
        }
        return prereleaseIdentifiers.size.compareTo(other.prereleaseIdentifiers.size)
    }

    companion object {
        /**
         * Parses strings like `"v1.3.5"`, `"1.3.5"`, `"1.3"`, `"v1.3.1-beta.5"`, `"1.3.5+14"`.
         * Requires at least `major.minor` numeric parts so HTTP codes like `"404"` are rejected.
         */
        fun parse(raw: String): AppSemanticVersion? {
            var s = raw.trim()
            if (s.startsWith("v") || s.startsWith("V")) {
                s = s.substring(1)
            }
            val plusIdx = s.indexOf('+')
            if (plusIdx >= 0) {
                s = s.substring(0, plusIdx)
            }
            if (s.isEmpty()) return null

            val dashIdx = s.indexOf('-')
            val corePart: String
            val prereleasePart: String?
            if (dashIdx >= 0) {
                corePart = s.substring(0, dashIdx)
                prereleasePart = s.substring(dashIdx + 1).takeIf { it.isNotEmpty() }
            } else {
                corePart = s
                prereleasePart = null
            }

            val numTokens = corePart.split('.')
            if (numTokens.size < 2 || numTokens.size > 4) return null
            val nums = ArrayList<Int>(numTokens.size)
            for (token in numTokens) {
                if (token.isEmpty() || !token.all { it in '0'..'9' }) return null
                val parsed = token.toIntOrNull() ?: return null
                nums.add(parsed)
            }

            val preIds = ArrayList<String>()
            if (prereleasePart != null) {
                val parts = prereleasePart.split('.')
                if (parts.isEmpty()) return null
                for (p in parts) {
                    if (p.isEmpty() || !p.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' }) {
                        return null
                    }
                    preIds.add(p)
                }
            }

            return AppSemanticVersion(
                major = nums[0],
                minor = nums[1],
                patch = if (nums.size >= 3) nums[2] else 0,
                revision = if (nums.size >= 4) nums[3] else 0,
                prereleaseIdentifiers = preIds
            )
        }
    }
}
