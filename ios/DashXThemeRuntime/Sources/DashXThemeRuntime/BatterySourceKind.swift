// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
// Extracted for NinebotDashX, 2026-12-10.

import Foundation

/// Active resolved source supplying the dashboard's vehicle battery readout.
public enum BatterySourceKind: String, Codable, Sendable, Equatable {
    case none = "none"
    case demo = "demo"
    case vehicleBLE = "vehicle_ble"
    case smartBMS = "smart_bms"
    case xiaohaBLE = "xiaoha_ble"
    case voltageEstimated = "voltage_estimated"

    public var shortTag: String {
        switch self {
        case .none: return "电量"
        case .demo: return "电量"
        case .vehicleBLE: return "电量"
        case .smartBMS: return "BMS"
        case .xiaohaBLE: return "小哈"
        case .voltageEstimated: return "估算"
        }
    }
}

