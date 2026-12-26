// Adapted from xmz28/ninebot_pro.
import Foundation

enum DashboardScreenModel: String, CaseIterable {
    var screenProfile: DashScreenProfile {
        switch self {
        case .fourThree: return .fourThreeInch
        case .five: return .fiveInch
        case .seven: return .sevenInch
        }
    }

    func screenProfile(usingTopRightSpace enabled: Bool) -> DashScreenProfile {
        let profile = screenProfile
        guard enabled, profile.floatingAnchor == .topRight else { return profile }
        return DashScreenProfile(
            id: profile.id, displayName: profile.displayName, width: profile.width, height: profile.height,
            physicalInches: profile.physicalInches, topInset: profile.topInset, bottomInset: profile.bottomInset,
            leftInset: profile.leftInset, rightInset: profile.rightInset, extraKeepouts: profile.extraKeepouts
        )
    }

    case fourThree = "4.3 寸"
    case five = "5 寸"
    case seven = "7 寸"

    var width: Int { self == .fourThree ? 480 : self == .seven ? 1024 : 848 }
    var height: Int { self == .fourThree ? 272 : self == .seven ? 600 : 480 }
    var defaultIP: String { self == .fourThree ? "192.168.169.1" : "192.168.1.1" }
    var maximumFPS: Int { self == .fourThree ? 10 : self == .seven ? 25 : 30 }
}

final class NinebotH264Packetizer {
    static let videoPort: UInt16 = 5012
    static let controlPort: UInt16 = 5013
    static let headerSize = 20
    static let chunkSize = 1_380

    private static let sequenceLock = NSLock()
    private static var nextSequence: UInt16 = 0

    private static func takeSequence() -> UInt16 {
        sequenceLock.lock()
        defer { sequenceLock.unlock() }
        let value = nextSequence
        nextSequence &+= 1
        return value
    }

    func packets(for annexB: Data, timestampMilliseconds: UInt32, isKeyframe: Bool, repeatKeyframe: Bool, chunkSize: Int = NinebotH264Packetizer.chunkSize) -> [Data] {
        guard !annexB.isEmpty else { return [] }
        var result: [Data] = []
        let copies = isKeyframe && repeatKeyframe ? 2 : 1
        for _ in 0..<copies {
            var offset = 0
            while offset < annexB.count {
                let count = min(chunkSize, annexB.count - offset)
                let first = offset == 0
                let last = offset + count == annexB.count
                var header = [UInt8](repeating: 0, count: Self.headerSize)
                header[0] = 0x90
                header[1] = 0x20 | (last ? 0x80 : 0)
                let sequence = Self.takeSequence()
                header.writeBE(sequence, at: 2)
                header.writeBE(timestampMilliseconds, at: 4)
                header[15] = 1
                header[17] = (isKeyframe ? 1 : 2) | (first ? 0x10 : 0) | (last ? 0x08 : 0)
                let timestampExtension = UInt16(timestampMilliseconds & 0x03ff) | 0x0400
                header.writeLE(timestampExtension, at: 18)

                var packet = Data(header)
                packet.append(annexB.subdata(in: offset..<(offset + count)))
                result.append(packet)
                offset += count
            }
        }
        return result
    }

    static func heartbeat(counter: UInt32) -> Data {
        var bytes = [UInt8](repeating: 0, count: 20)
        bytes[0] = 0x85
        bytes[1] = 0xcc
        bytes[3] = 4
        bytes.writeLE(counter, at: 12)
        bytes[16] = 2
        return Data(bytes)
    }

    static let bye = Data([0x80, 0xcb, 0x00, 0x00])

    static func sevenInchHeartbeatReply(_ data: Data) -> (counter: UInt32, conversation: UInt32)? {
        let bytes = [UInt8](data)
        guard bytes.count == 24, bytes.starts(with: [0x85, 0xcc, 0, 5]),
              bytes[4..<8].contains(where: { $0 != 0 }) else { return nil }
        return (bytes.readLE32(at: 12), bytes.readLE32(at: 20))
    }

    static func heartbeatReplyCounter(_ data: Data) -> UInt32? {
        let bytes = [UInt8](data)
        guard bytes.count == 20,
              bytes[0] == 0x85, bytes[1] == 0xcc, bytes[2] == 0, bytes[3] == 4,
              bytes[4] == 0, bytes[5] == 0, bytes[6] == 0, bytes[7] == 1,
              bytes[8] == 0, bytes[9] == 0, bytes[10] == 0, bytes[11] == 0,
              bytes[16] == 2, bytes[17] == 0, bytes[18] == 0, bytes[19] == 0 else {
            return nil
        }
        return bytes.readLE32(at: 12)
    }
}

final class NinebotJPEGPacketizer {
    static let headerSize = 20
    static let chunkSize = 1_400

    private let ssrc: UInt32
    private(set) var sequence: UInt16 = 0
    private var packetCount: UInt32 = 0
    private var octetCount: UInt32 = 0

    init(ssrc: UInt32 = UInt32.random(in: UInt32.min...UInt32.max)) {
        self.ssrc = ssrc
    }

    func packets(for jpeg: Data, timestamp: UInt32) throws -> [Data] {
        let bytes = [UInt8](jpeg)
        guard bytes.count >= 4,
              bytes[0] == 0xff, bytes[1] == 0xd8,
              bytes[bytes.count - 2] == 0xff, bytes[bytes.count - 1] == 0xd9 else {
            throw NinebotProtocolError.invalidJPEG
        }

        var result: [Data] = []
        var offset = 0
        while offset < jpeg.count {
            let count = min(Self.chunkSize, jpeg.count - offset)
            let last = offset + count == jpeg.count
            var header = [UInt8](repeating: 0, count: Self.headerSize)
            header[0] = 0x90
            header[1] = 0x20 | (last ? 0x80 : 0)
            header.writeBE(sequence, at: 2)
            sequence &+= 1
            header.writeBE(timestamp, at: 4)
            header.writeBE(ssrc, at: 8)
            header[15] = 1
            header[17] = 1

            var packet = Data(header)
            packet.append(jpeg.subdata(in: offset..<(offset + count)))
            result.append(packet)
            packetCount &+= 1
            octetCount &+= UInt32(count)
            offset += count
        }
        return result
    }

    static func heartbeat(counter: UInt32) -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        bytes[0] = 0x85
        bytes[1] = 0xcc
        bytes[3] = 3
        bytes[7] = 1
        bytes[8] = 0x6d
        bytes[9] = 0x70
        bytes[10] = 0x76
        bytes.writeLE(counter, at: 12)
        return Data(bytes)
    }

    static func heartbeatReplyCounter(_ data: Data) -> UInt32? {
        let bytes = [UInt8](data)
        guard bytes.count == 16, bytes.starts(with: [0x85, 0xcc, 0, 3]),
              bytes[8..<11].elementsEqual([0x6d, 0x70, 0x76]) else { return nil }
        return bytes.readLE32(at: 12)
    }

    func bye(timestamp: UInt32, unixMilliseconds: UInt64) -> Data {
        let reason = Array("jlibrtp says bye bye!".utf8)
        let byeLength = 44
        var bytes = [UInt8](repeating: 0, count: 28 + byeLength)
        bytes[0] = 0x80
        bytes[1] = 200
        bytes[3] = 6
        bytes.writeBE(ssrc, at: 4)
        bytes.writeBE(UInt32(truncatingIfNeeded: unixMilliseconds / 1_000 + 2_208_988_800), at: 8)
        let milliseconds = unixMilliseconds % 1_000
        let fraction = UInt32(Double(milliseconds) * 4_294_967_296.0 / 1_000.0)
        bytes.writeBE(fraction, at: 12)
        bytes.writeBE(timestamp, at: 16)
        bytes.writeBE(packetCount, at: 20)
        bytes.writeBE(octetCount, at: 24)
        bytes[28] = 0x81
        bytes[29] = 203
        bytes.writeBE(UInt16(byeLength / 4 - 1), at: 30)
        bytes.writeBE(ssrc, at: 32)
        bytes[36] = UInt8(reason.count)
        bytes.replaceSubrange(37..<(37 + reason.count), with: reason)
        return Data(bytes)
    }
}

enum H264AnnexB {
    static func convertFromAVCC(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        guard !bytes.isEmpty else { return data }
        // VideoToolbox 输出始终是 AVCC。不能用"开头像起始码"来猜格式：
        // 长度 256–511 字节的 NAL，其 4 字节长度前缀是 00 00 01 xx，会被误判成 Annex-B
        // 而原样发出，仪表解出损坏的 P 帧，表现为重影、拖影和卡顿。

        var result = Data()
        result.reserveCapacity(bytes.count + 16)
        var index = 0
        while index < bytes.count {
            guard bytes.count - index >= 4 else { throw NinebotProtocolError.incompleteAVCCLength }
            let size = Int(bytes.readBE32(at: index))
            index += 4
            guard size > 0, size <= bytes.count - index else { throw NinebotProtocolError.unknownH264Framing }
            result.append(contentsOf: [0, 0, 0, 1])
            result.append(contentsOf: bytes[index..<(index + size)])
            index += size
        }
        return result
    }

    static func containsNAL(type: UInt8, in data: Data) -> Bool {
        let bytes = [UInt8](data)
        guard bytes.count >= 4 else { return false }
        for index in 0..<(bytes.count - 3) {
            let length = startCodeLength(in: bytes, at: index)
            if length > 0, index + length < bytes.count,
               bytes[index + length] & 0x1f == type { return true }
        }
        return false
    }

    static func units(in data: Data) throws -> [Data] {
        guard data.count >= 4, data.count <= 8 * 1024 * 1024 else { throw NinebotProtocolError.unknownH264Framing }
        let bytes = [UInt8](data)
        var units = [Data]()
        var begin: Int?
        var index = 0
        while index + 2 < bytes.count {
            let length = startCodeLength(in: bytes, at: index)
            if length == 0 {
                index += 1
                continue
            }
            if let begin {
                guard index > begin, units.count < 1024 else { throw NinebotProtocolError.unknownH264Framing }
                units.append(Data(bytes[begin..<index]))
            } else if !bytes[..<index].allSatisfy({ $0 == 0 }) {
                throw NinebotProtocolError.unknownH264Framing
            }
            index += length
            begin = index
        }
        guard let begin, begin < bytes.count, units.count < 1024 else { throw NinebotProtocolError.unknownH264Framing }
        units.append(Data(bytes[begin...]))
        return units
    }

    private static func startCodeLength(in bytes: [UInt8], at index: Int) -> Int {
        guard index + 2 < bytes.count, bytes[index] == 0, bytes[index + 1] == 0 else { return 0 }
        if bytes[index + 2] == 1 { return 3 }
        if index + 3 < bytes.count, bytes[index + 2] == 0, bytes[index + 3] == 1 { return 4 }
        return 0
    }
}

enum NinebotProtocolError: LocalizedError {
    case incompleteAVCCLength
    case unknownH264Framing
    case invalidJPEG

    var errorDescription: String? {
        switch self {
        case .incompleteAVCCLength: CWL("H.264 长度前缀不完整")
        case .unknownH264Framing: CWL("未知 H.264 封装")
        case .invalidJPEG: CWL("JPEG 数据不完整")
        }
    }
}

private extension Array where Element == UInt8 {
    mutating func writeBE(_ value: UInt16, at index: Int) {
        self[index] = UInt8(truncatingIfNeeded: value >> 8)
        self[index + 1] = UInt8(truncatingIfNeeded: value)
    }

    mutating func writeBE(_ value: UInt32, at index: Int) {
        for offset in 0..<4 {
            self[index + offset] = UInt8(truncatingIfNeeded: value >> UInt32(24 - offset * 8))
        }
    }

    mutating func writeLE(_ value: UInt16, at index: Int) {
        self[index] = UInt8(truncatingIfNeeded: value)
        self[index + 1] = UInt8(truncatingIfNeeded: value >> 8)
    }

    mutating func writeLE(_ value: UInt32, at index: Int) {
        for offset in 0..<4 {
            self[index + offset] = UInt8(truncatingIfNeeded: value >> UInt32(offset * 8))
        }
    }

    func readBE32(at index: Int) -> UInt32 {
        (UInt32(self[index]) << 24) |
        (UInt32(self[index + 1]) << 16) |
        (UInt32(self[index + 2]) << 8) |
        UInt32(self[index + 3])
    }

    func readLE32(at index: Int) -> UInt32 {
        UInt32(self[index]) |
        (UInt32(self[index + 1]) << 8) |
        (UInt32(self[index + 2]) << 16) |
        (UInt32(self[index + 3]) << 24)
    }
}

// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import Foundation

/// Pure-Swift, zero-dependency KCP ARQ session wire-compatible with `skywind3000/kcp` (`ikcp.c`)
/// and `xmz28/CarWithin` (`NinebotKCPVideo.swift`) for Ninebot 7-inch TFT projection over UDP 5012.
///
/// Configured identically to CarWithin:
/// - `MTU = 1400` (`MSS = 1376`, `OVERHEAD = 24`)
/// - `wndsize(256, 256)`
/// - `nodelay(1, 10, 2, 1)` (fast resend=2, no congestion window throttle, 10 ms tick)
/// - Message mode (`stream = 0`): each private RTP packet is enqueued as one KCP message.
public final class NinebotKCP {
    public static let mtu = 1400
    public static let overhead = 24
    public static let mss = mtu - overhead // 1376
    public static let maxPendingSegments = 256
    public static let throttleSegments = 64
    public static let responseTimeoutSec: Double = 8.0

    private static let cmdPush: UInt8 = 81
    private static let cmdAck: UInt8 = 82
    private static let cmdWask: UInt8 = 83
    private static let cmdWins: UInt8 = 84

    private static let askSend: UInt32 = 1
    private static let askTell: UInt32 = 2

    private static let rtoMinNodelay: UInt32 = 30
    private static let rtoDefault: UInt32 = 200
    private static let rtoMax: UInt32 = 60_000
    private static let probeInitMs: UInt32 = 5_000
    private static let probeLimitMs: UInt32 = 120_000
    private static let fastAckLimit: UInt32 = 5

    private final class Segment {
        var conv: UInt32 = 0
        var cmd: UInt8 = 0
        var frg: UInt8 = 0
        var wnd: UInt16 = 0
        var ts: UInt32 = 0
        var sn: UInt32 = 0
        var una: UInt32 = 0
        var resendts: UInt32 = 0
        var rto: UInt32 = 0
        var fastack: UInt32 = 0
        var xmit: UInt32 = 0
        var data: Data

        init(data: Data = Data()) {
            self.data = data
        }
    }

    public let conversation: UInt32
    private let outputHandler: (Data) -> Void

    private let sndWnd: UInt32 = 256
    private let rcvWnd: UInt32 = 256
    private var rmtWnd: UInt32 = 128

    private var sndUna: UInt32 = 0
    private var sndNxt: UInt32 = 0
    private var rcvNxt: UInt32 = 0

    private var rxSrtt: Int32 = 0
    private var rxRttval: Int32 = 0
    private var rxRto: UInt32 = rtoDefault
    private let rxMinRto: UInt32 = rtoMinNodelay

    private var currentMs: UInt32 = 0
    private var intervalMs: UInt32 = 10
    private var tsFlush: UInt32 = 10
    private var updated = false

    private var probe: UInt32 = 0
    private var tsProbe: UInt32 = 0
    private var probeWait: UInt32 = 0

    private let fastResend: UInt32 = 2
    private var sndQueue: [Segment] = []
    private var sndBuf: [Segment] = []
    private var rcvBuf: [Segment] = []
    private var rcvQueue: [Segment] = []
    private var ackList: [(sn: UInt32, ts: UInt32)] = []

    private var waitingSinceUptime: Double?
    private var acknowledgedAnySegment = false
    public private(set) var lastPeerCmd: UInt8 = 0
    public private(set) var lastPeerSn: UInt32 = 0
    public private(set) var lastPeerUna: UInt32 = 0
    public private(set) var lastPeerWnd: UInt16 = 0
    public private(set) var peerUnaResyncCount: Int = 0
    private var pendingResync: (fromSn: UInt32, toUna: UInt32)?

    public init(conversation: UInt32, output: @escaping (Data) -> Void) {
        self.conversation = conversation
        self.outputHandler = output
    }

    /// Consumes the latest peer-`una` forward resync event (if the remote 7-inch dashboard's `rcv_nxt`
    /// was already ahead from a previous session on the same `conv`), so the caller can immediately emit a fresh IDR.
    public func consumePendingResync() -> (fromSn: UInt32, toUna: UInt32)? {
        defer { pendingResync = nil }
        return pendingResync
    }

    /// Total segments currently queued or awaiting acknowledgement.
    public var waitSendCount: Int {
        sndBuf.count + sndQueue.count
    }

    /// True when queue depth is below the backpressure throttle watermark (64 segments).
    public var canAcceptFrame: Bool {
        waitSendCount < Self.throttleSegments
    }

    /// True once the remote 7-inch dashboard has acknowledged at least one KCP segment.
    public var hasReceivedAck: Bool {
        acknowledgedAnySegment
    }

    /// Atomically enqueues a full frame's RTP packets if total segments stay within `maxPendingSegments`.
    /// Returns `false` (dropping the entire frame cleanly) when the link is congested.
    public func enqueueFrame(_ packets: [Data]) -> Bool {
        guard !packets.isEmpty else { return true }
        let neededSegments = packets.reduce(0) { acc, pkt in
            acc + max(1, (pkt.count + Self.mss - 1) / Self.mss)
        }
        guard waitSendCount + neededSegments <= Self.maxPendingSegments else { return false }
        for pkt in packets {
            _ = send(pkt)
        }
        return true
    }

    /// Enqueues a single message in KCP message mode (`stream = 0`, `frg` counts down to `0`).
    @discardableResult
    public func send(_ message: Data) -> Int {
        let count = message.isEmpty ? 1 : ((message.count + Self.mss - 1) / Self.mss)
        guard count <= Int(rcvWnd), count <= 255 else { return -2 }
        var offset = 0
        for i in 0..<count {
            let chunkLen = min(Self.mss, message.count - offset)
            let chunk = chunkLen > 0 ? message.subdata(in: offset..<(offset + chunkLen)) : Data()
            let seg = Segment(data: chunk)
            seg.frg = UInt8(count - i - 1)
            sndQueue.append(seg)
            offset += chunkLen
        }
        return message.count
    }

    /// Receives the next reassembled message (primarily used for peer/loopback verification).
    public func receive() -> Data? {
        guard !rcvQueue.isEmpty else { return nil }
        var msgLen = 0
        var complete = false
        var count = 0
        for seg in rcvQueue {
            msgLen += seg.data.count
            count += 1
            if seg.frg == 0 {
                complete = true
                break
            }
        }
        guard complete else { return nil }
        var out = Data(capacity: msgLen)
        for _ in 0..<count {
            let seg = rcvQueue.removeFirst()
            out.append(seg.data)
        }
        moveReadyReceiveBuffer()
        return out
    }

    /// Feeds one raw UDP datagram from port 5012 into KCP. Returns `true` if any queued segment was ACKed.
    @discardableResult
    public func input(_ datagram: Data, at uptime: Double) -> Bool {
        let bytes = [UInt8](datagram)
        guard bytes.count >= Self.overhead else { return false }

        let beforeWait = waitSendCount
        var offset = 0
        var sawAck = false
        var didResync = false
        var maxAck: UInt32 = 0
        var latestTs: UInt32 = 0

        while offset + Self.overhead <= bytes.count {
            let conv = bytes.kcpReadLE32(at: offset)
            guard conv == conversation else { return false }
            let cmd = bytes[offset + 4]
            let frg = bytes[offset + 5]
            let wnd = bytes.kcpReadLE16(at: offset + 6)
            let ts = bytes.kcpReadLE32(at: offset + 8)
            let sn = bytes.kcpReadLE32(at: offset + 12)
            let una = bytes.kcpReadLE32(at: offset + 16)
            let len = Int(bytes.kcpReadLE32(at: offset + 20))
            offset += Self.overhead
            guard len >= 0, offset + len <= bytes.count else { break }
            guard cmd == Self.cmdPush || cmd == Self.cmdAck || cmd == Self.cmdWask || cmd == Self.cmdWins else {
                return false
            }

            lastPeerCmd = cmd
            lastPeerSn = sn
            lastPeerUna = una
            lastPeerWnd = wnd
            rmtWnd = UInt32(wnd)

            // If the dashboard reused the same `conv` (e.g. conv=0) with an already-advanced `rcv_nxt`,
            // ikcp_input on the dashboard still sends CMD_ACK(una = rcv_nxt) while silently dropping all
            // payloads with `sn < rcv_nxt`. Fast-forward our send sequence to `una` so the next IDR lands in-window.
            if timeDiff(una, sndNxt) > 0 {
                let oldSndNxt = sndNxt
                sndBuf.removeAll(keepingCapacity: true)
                sndQueue.removeAll(keepingCapacity: true)
                sndUna = una
                sndNxt = una
                pendingResync = (fromSn: oldSndNxt, toUna: una)
                peerUnaResyncCount += 1
                didResync = true
            } else {
                parseUna(una)
                shrinkBuf()
            }

            switch cmd {
            case Self.cmdAck:
                let rtt = timeDiff(currentMs, ts)
                if rtt >= 0 {
                    updateRto(rtt: rtt)
                }
                if !didResync {
                    parseAck(sn)
                    shrinkBuf()
                }
                if !sawAck {
                    sawAck = true
                    maxAck = sn
                    latestTs = ts
                } else if timeDiff(sn, maxAck) > 0 {
                    maxAck = sn
                    latestTs = ts
                }

            case Self.cmdPush:
                if timeDiff(sn, rcvNxt &+ rcvWnd) < 0 {
                    ackList.append((sn, ts))
                    if timeDiff(sn, rcvNxt) >= 0 {
                        let seg = Segment(data: len > 0 ? Data(bytes[offset..<(offset + len)]) : Data())
                        seg.conv = conv
                        seg.cmd = cmd
                        seg.frg = frg
                        seg.wnd = wnd
                        seg.ts = ts
                        seg.sn = sn
                        seg.una = una
                        parseData(seg)
                    }
                }

            case Self.cmdWask:
                probe |= Self.askTell

            case Self.cmdWins:
                break

            default:
                break
            }
            offset += len
        }

        if sawAck && !didResync {
            parseFastAck(maxAck: maxAck, ts: latestTs)
        }

        let acked = waitSendCount < beforeWait || sawAck || didResync
        if acked {
            acknowledgedAnySegment = true
            waitingSinceUptime = waitSendCount > 0 ? uptime : nil
        }
        return acked
    }

    /// Drives KCP timers, retransmits, and outgoing packet flushing.
    /// Returns `true` if 8s passed with unacknowledged segments still pending (caller should recover/report).
    @discardableResult
    public func update(at uptime: Double) -> Bool {
        let nowMs = UInt32(truncatingIfNeeded: Int64(uptime * 1_000.0))
        currentMs = nowMs
        if !updated {
            updated = true
            tsFlush = currentMs
        }
        var slap = timeDiff(currentMs, tsFlush)
        if slap >= 10_000 || slap < -10_000 {
            tsFlush = currentMs
            slap = 0
        }
        if slap >= 0 {
            tsFlush = tsFlush &+ intervalMs
            if timeDiff(currentMs, tsFlush) >= 0 {
                tsFlush = currentMs &+ intervalMs
            }
            flush()
        }

        if waitSendCount == 0 {
            waitingSinceUptime = nil
            return false
        }
        if waitingSinceUptime == nil {
            waitingSinceUptime = uptime
        }
        if let since = waitingSinceUptime, (uptime - since) >= Self.responseTimeoutSec {
            return true
        }
        return false
    }

    /// Refreshes `currentMs` to `uptime` and immediately flushes pending KCP segments.
    public func flush(at uptime: Double) {
        currentMs = UInt32(truncatingIfNeeded: Int64(uptime * 1_000.0))
        if !updated {
            updated = true
            tsFlush = currentMs &+ intervalMs
        }
        flush()
    }

    /// Immediately flushes pending ACKs, probes, new segments, and retransmissions into MTU-bounded datagrams.
    public func flush() {
        guard updated else { return }

        var buffer = Data()
        buffer.reserveCapacity(Self.mtu)

        func emitIfFull(nextSize: Int) {
            if !buffer.isEmpty && buffer.count + nextSize > Self.mtu {
                outputHandler(buffer)
                buffer.removeAll(keepingCapacity: true)
            }
        }

        let wnd = wndUnused()

        // 1. Flush pending ACKs
        if !ackList.isEmpty {
            for ack in ackList {
                emitIfFull(nextSize: Self.overhead)
                appendHeader(
                    to: &buffer,
                    cmd: Self.cmdAck,
                    frg: 0,
                    wnd: wnd,
                    ts: ack.ts,
                    sn: ack.sn,
                    una: rcvNxt,
                    len: 0
                )
            }
            ackList.removeAll(keepingCapacity: true)
        }

        // 2. Zero-window probe
        if rmtWnd == 0 {
            if probeWait == 0 {
                probeWait = Self.probeInitMs
                tsProbe = currentMs &+ probeWait
            } else if timeDiff(currentMs, tsProbe) >= 0 {
                if probeWait < Self.probeInitMs { probeWait = Self.probeInitMs }
                probeWait = min(Self.probeLimitMs, probeWait &+ probeWait / 2)
                tsProbe = currentMs &+ probeWait
                probe |= Self.askSend
            }
        } else {
            tsProbe = 0
            probeWait = 0
        }

        // 3. Flush window probes
        if (probe & Self.askSend) != 0 {
            emitIfFull(nextSize: Self.overhead)
            appendHeader(to: &buffer, cmd: Self.cmdWask, frg: 0, wnd: wnd, ts: 0, sn: 0, una: rcvNxt, len: 0)
        }
        if (probe & Self.askTell) != 0 {
            emitIfFull(nextSize: Self.overhead)
            appendHeader(to: &buffer, cmd: Self.cmdWins, frg: 0, wnd: wnd, ts: 0, sn: 0, una: rcvNxt, len: 0)
        }
        probe = 0

        // 4. Move segments from sndQueue into sndBuf up to effective send window (nocwnd = 1)
        let cwnd = min(sndWnd, rmtWnd)
        while !sndQueue.isEmpty && timeDiff(sndNxt, sndUna &+ cwnd) < 0 {
            let seg = sndQueue.removeFirst()
            seg.conv = conversation
            seg.cmd = Self.cmdPush
            seg.wnd = wnd
            seg.ts = currentMs
            seg.sn = sndNxt
            sndNxt &+= 1
            seg.una = rcvNxt
            seg.resendts = currentMs
            seg.rto = rxRto
            seg.fastack = 0
            seg.xmit = 0
            sndBuf.append(seg)
        }

        // 5. Transmit new, timed-out, or fast-retransmit segments
        for seg in sndBuf {
            var needSend = false
            if seg.xmit == 0 {
                needSend = true
                seg.xmit = 1
                seg.rto = rxRto
                seg.resendts = currentMs &+ seg.rto
            } else if timeDiff(currentMs, seg.resendts) >= 0 {
                needSend = true
                seg.xmit &+= 1
                // nodelay = 1 uses 1.5x RTO backoff (rto += max(rto/2, rxMinRto))
                seg.rto = min(Self.rtoMax, seg.rto &+ max(seg.rto / 2, rxMinRto))
                seg.resendts = currentMs &+ seg.rto
            } else if seg.fastack >= fastResend && seg.xmit <= Self.fastAckLimit {
                needSend = true
                seg.xmit &+= 1
                seg.fastack = 0
                seg.resendts = currentMs &+ seg.rto
            }

            if needSend {
                seg.ts = currentMs
                seg.wnd = wnd
                seg.una = rcvNxt
                let need = Self.overhead + seg.data.count
                emitIfFull(nextSize: need)
                appendHeader(
                    to: &buffer,
                    cmd: seg.cmd,
                    frg: seg.frg,
                    wnd: seg.wnd,
                    ts: seg.ts,
                    sn: seg.sn,
                    una: seg.una,
                    len: UInt32(seg.data.count)
                )
                if !seg.data.isEmpty {
                    buffer.append(seg.data)
                }
            }
        }

        if !buffer.isEmpty {
            outputHandler(buffer)
        }
    }

    // MARK: - Helpers

    private func wndUnused() -> UInt16 {
        let unused = Int(rcvWnd) - rcvQueue.count
        return UInt16(max(0, min(0xFFFF, unused)))
    }

    private func timeDiff(_ later: UInt32, _ earlier: UInt32) -> Int32 {
        Int32(bitPattern: later &- earlier)
    }

    private func updateRto(rtt: Int32) {
        if rxSrtt == 0 {
            rxSrtt = rtt
            rxRttval = rtt / 2
        } else {
            let delta = abs(rtt - rxSrtt)
            rxRttval = (3 * rxRttval + delta) / 4
            rxSrtt = (7 * rxSrtt + rtt) / 8
            if rxSrtt < 1 { rxSrtt = 1 }
        }
        let rto = UInt32(max(0, rxSrtt + max(Int32(intervalMs), 4 * rxRttval)))
        rxRto = min(Self.rtoMax, max(rxMinRto, rto))
    }

    private func shrinkBuf() {
        sndUna = sndBuf.first?.sn ?? sndNxt
    }

    private func parseUna(_ una: UInt32) {
        sndBuf.removeAll { timeDiff($0.sn, una) < 0 }
    }

    private func parseAck(_ sn: UInt32) {
        guard timeDiff(sn, sndUna) >= 0 && timeDiff(sn, sndNxt) < 0 else { return }
        if let idx = sndBuf.firstIndex(where: { $0.sn == sn }) {
            sndBuf.remove(at: idx)
        }
    }

    private func parseFastAck(maxAck: UInt32, ts: UInt32) {
        guard timeDiff(maxAck, sndUna) >= 0 && timeDiff(maxAck, sndNxt) < 0 else { return }
        for seg in sndBuf {
            if timeDiff(maxAck, seg.sn) < 0 {
                break
            } else if maxAck != seg.sn {
                // IKCP_FASTACK_CONSERVE: only count if segment was sent at or before ACKed ts
                if timeDiff(ts, seg.ts) >= 0 {
                    seg.fastack &+= 1
                }
            }
        }
    }

    private func parseData(_ newSeg: Segment) {
        let sn = newSeg.sn
        guard timeDiff(sn, rcvNxt &+ rcvWnd) < 0 && timeDiff(sn, rcvNxt) >= 0 else { return }
        var insertIdx = rcvBuf.count
        for i in stride(from: rcvBuf.count - 1, through: 0, by: -1) {
            if rcvBuf[i].sn == sn { return } // duplicate
            if timeDiff(sn, rcvBuf[i].sn) > 0 {
                insertIdx = i + 1
                break
            }
            insertIdx = i
        }
        rcvBuf.insert(newSeg, at: insertIdx)
        moveReadyReceiveBuffer()
    }

    private func moveReadyReceiveBuffer() {
        while let first = rcvBuf.first, first.sn == rcvNxt && rcvQueue.count < Int(rcvWnd) {
            rcvBuf.removeFirst()
            rcvQueue.append(first)
            rcvNxt &+= 1
        }
    }

    private func appendHeader(
        to buffer: inout Data,
        cmd: UInt8,
        frg: UInt8,
        wnd: UInt16,
        ts: UInt32,
        sn: UInt32,
        una: UInt32,
        len: UInt32
    ) {
        var hdr = [UInt8](repeating: 0, count: Self.overhead)
        hdr.kcpWriteLE32(conversation, at: 0)
        hdr[4] = cmd
        hdr[5] = frg
        hdr.kcpWriteLE16(wnd, at: 6)
        hdr.kcpWriteLE32(ts, at: 8)
        hdr.kcpWriteLE32(sn, at: 12)
        hdr.kcpWriteLE32(una, at: 16)
        hdr.kcpWriteLE32(len, at: 20)
        buffer.append(contentsOf: hdr)
    }
}

private extension Array where Element == UInt8 {
    mutating func kcpWriteLE16(_ v: UInt16, at i: Int) {
        self[i] = UInt8(v & 0xFF)
        self[i + 1] = UInt8((v >> 8) & 0xFF)
    }

    mutating func kcpWriteLE32(_ v: UInt32, at i: Int) {
        self[i] = UInt8(v & 0xFF)
        self[i + 1] = UInt8((v >> 8) & 0xFF)
        self[i + 2] = UInt8((v >> 16) & 0xFF)
        self[i + 3] = UInt8((v >> 24) & 0xFF)
    }

    func kcpReadLE16(at i: Int) -> UInt16 {
        UInt16(self[i]) | (UInt16(self[i + 1]) << 8)
    }

    func kcpReadLE32(at i: Int) -> UInt32 {
        UInt32(self[i])
            | (UInt32(self[i + 1]) << 8)
            | (UInt32(self[i + 2]) << 16)
            | (UInt32(self[i + 3]) << 24)
    }
}
