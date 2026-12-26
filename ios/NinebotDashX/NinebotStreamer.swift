import CoreMedia
import CoreVideo
import Foundation
import CoreImage
import ImageIO

/// Owns the dashboard’s UDP heartbeat and video transport.
final class NinebotStreamer {
    static let heartbeatTimeout: TimeInterval = 4

    enum State: Equatable {
        case idle
        case retrying(String)
        case waitingReply
        case streaming
        case failed(String)
    }

    struct Config {
        var dashboardIP = "192.168.1.1"
        var resumingAfterPower = false
        var fps: Int = 15
        var bitrateKbps: Int = 1600
        var model: DashboardScreenModel = .five
    }

    struct PreparedFirstFrame {
        let model: DashboardScreenModel
        let buffer: CVPixelBuffer
        let capturedAt: TimeInterval
        fileprivate let data: Data
    }

    struct StreamStats {
        var framesSent: UInt64 = 0
        var packetsSent: UInt64 = 0
        var bytesSent: UInt64 = 0
        var dashboardLossReports: UInt64 = 0
        var rttMs: Double = 0
        var lastHeartbeatReplyAt: Date?
        var fpsActual: Double = 0
    }

    private let stateLock = NSLock()
    private var currentState: State = .idle
    var state: State { stateLock.withLock { currentState } }
    private(set) var stats = StreamStats()
    private var config = Config()
    private var sessionID = UUID()
    private var openFailures = 0
    private var initialRebinds = 0
    private var temporaryVideoPort = false
    private var openedAt: TimeInterval = 0
    private var retryTask: DispatchWorkItem?
    var onStateChange: ((UUID, State) -> Void)?
    var onLog: ((String) -> Void)?
    var onDashboardFeedback: ((String) -> Void)?
    var onConfirmedHeartbeat: (@MainActor (UUID, TimeInterval) -> Void)?

    private var videoSocket: NinebotUDPSocket?
    private var controlSocket: NinebotUDPSocket?
    private var encoder: H264Encoder?
    private var encoderGeneration: UInt64 = 0
    private var encoderRetry: DispatchWorkItem?
    private var encoderRetries = 0
    private var consecutiveDrops = 0
    private var backgrounded = false
    private var useNV12 = false
    private let packetizer = NinebotH264Packetizer()
    private let queue = DispatchQueue(label: "ninebot.streamer", qos: .userInitiated)
    private let preparationQueue = DispatchQueue(label: "ninebot.first-frame", qos: .userInitiated)
    private var preparedFirstFrame: PreparedFirstFrame?
    private var heartbeatTimer: DispatchSourceTimer?
    private var videoKeepaliveTimer: DispatchSourceTimer?
    private var lastRenderedVideoBuffer: CVPixelBuffer?
    private var lastHeartbeatTick: TimeInterval?
    private var resumeGraceUntil: TimeInterval = 0
    private var lastReplyUptime: TimeInterval?
    private var heartbeatCounter: UInt32 = 0
    private var heartbeatSentAt: [UInt32: TimeInterval] = [:]
    private var running = false
    private var frameCountWindow: [TimeInterval] = []
    private var firstHeartbeatLogged = false
    private var firstReplyLogged = false
    private var waitingKeyframe = true
    private var controlPoll: DispatchSourceTimer?
    /// Latest accepted encoded frame; dropped silently when the encoder is busy.
    private struct InputFrame {
        let buffer: CVPixelBuffer
        let timestamp: Int64
        let forceKeyframe: Bool
    }
    private let inputLock = NSLock()
    private var acceptingFrames = false
    private var newestInput: InputFrame?
    private var drainScheduled = false
    private var pendingBuffer: CVPixelBuffer?
    private var pendingTimestampMs: Int64 = 0
    private var lastEncodedTimestampMs: Int64?
    private var pendingKeyframe = false
    private var submittedAt: TimeInterval?

    // MARK: lifecycle

    func prepareFirstFrame(_ buffer: CVPixelBuffer, config: Config, completion: @escaping @MainActor (PreparedFirstFrame?) -> Void) {
        let capturedAt = ProcessInfo.processInfo.systemUptime
        preparationQueue.async { [weak self] in
            let frame: PreparedFirstFrame? = autoreleasepool {
                guard let self, CVPixelBufferGetWidth(buffer) == config.model.width,
                      CVPixelBufferGetHeight(buffer) == config.model.height else { return nil }
                let data = config.model == .fourThree
                    ? self.encodeJPEG(buffer)
                    : Self.encodeFirstKeyframe(buffer, config: config)
                return data.map {
                    PreparedFirstFrame(model: config.model, buffer: buffer, capturedAt: capturedAt, data: $0)
                }
            }
            DispatchQueue.main.async { completion(frame) }
        }
    }

    func discardPreparedFirstFrame() {
        queue.async { [weak self] in self?.preparedFirstFrame = nil }
    }

    private static func encodeFirstKeyframe(_ buffer: CVPixelBuffer, config: Config) -> Data? {
        let resultLock = NSLock()
        var data: Data?
        do {
            let encoder = try H264Encoder(width: config.model.width, height: config.model.height,
                                          fps: min(max(1, config.fps), config.model.maximumFPS),
                                          bitrate: config.bitrateKbps * 1000) { result in
                if case .success(let frame) = result, frame.isKeyframe,
                   H264AnnexB.containsNAL(type: 5, in: frame.data) {
                    resultLock.withLock { data = frame.data }
                }
            }
            try encoder.encode(buffer, presentationTime: .zero, forceKeyframe: true)
            encoder.complete()
        } catch {
            return nil
        }
        return resultLock.withLock { data }
    }

    func start(config: Config = Config(), sessionID: UUID = UUID(), firstFrame: PreparedFirstFrame? = nil) {
        queue.async { [weak self] in self?._start(config: config, sessionID: sessionID, firstFrame: firstFrame) }
    }

    private func _start(config: Config, sessionID: UUID, firstFrame: PreparedFirstFrame?) {
        guard !running else { return }
        running = true
        self.config = config
        self.config.fps = min(max(1, config.fps), config.model.maximumFPS)
        self.sessionID = sessionID
        preparedFirstFrame = firstFrame?.model == config.model ? firstFrame : nil
        openFailures = 0
        initialRebinds = 0
        useNV12 = backgrounded && config.resumingAfterPower
        if useNV12 { onLog?("锁屏中恢复投屏，从首帧使用 NV12 输入") }
        encoderRetries = 0
        stats = StreamStats()
        openTransport()
    }

    private var jpegPacketizer = NinebotJPEGPacketizer()
    private let jpegContext = CIContext()
    private var lastJPEGFrame: TimeInterval = -.infinity
    private var kcpSession: NinebotKCP?

    private func openTransport() {
        jpegPacketizer = NinebotJPEGPacketizer()
        lastJPEGFrame = -.infinity
        kcpSession = nil
        if config.model == .fourThree { heartbeatCounter = .max }
        firstHeartbeatLogged = false
        firstReplyLogged = false
        waitingKeyframe = true
        openedAt = ProcessInfo.processInfo.systemUptime
        lastHeartbeatTick = nil
        resumeGraceUntil = 0
        lastReplyUptime = nil
        heartbeatSentAt.removeAll(keepingCapacity: true)
        frameCountWindow.removeAll(keepingCapacity: true)
        do {
            let control = try NinebotUDPSocket(localIP: "0.0.0.0", localPort: NinebotH264Packetizer.controlPort,
                                               remoteIP: config.dashboardIP, remotePort: NinebotH264Packetizer.controlPort)
            let videoPort = NinebotH264Packetizer.videoPort
            let video: NinebotUDPSocket
            temporaryVideoPort = false
            do {
                video = try NinebotUDPSocket(localIP: "0.0.0.0", localPort: videoPort,
                                             remoteIP: config.dashboardIP, remotePort: videoPort)
            } catch NinebotSocketError.portInUse(let port) where port == videoPort && openFailures >= 3 {
                video = try NinebotUDPSocket(localIP: "0.0.0.0", localPort: 0,
                                             remoteIP: config.dashboardIP, remotePort: videoPort)
                temporaryVideoPort = true
                onLog?("手机 5012 仍被占用，临时使用系统分配的视频源端口。等待仪表 5013 心跳后再发画面。")
            }

            controlSocket = control
            videoSocket = video
            inputLock.withLock { acceptingFrames = true }
            openFailures = 0

            setState(.waitingReply)
            startHeartbeat()
            startControlPolling(control)
            startVideoKeepalive()
            sendPreparedFirstFrame()
            openEncoder()
            onLog?("九号 \(config.model.rawValue)推流已启动：目标 \(config.dashboardIP) UDP 5012/5013")
        } catch {
            let message = error.localizedDescription
            if (error as? NinebotSocketError)?.canRetryOpening == true, openFailures < 3 {
                let delay = [1, 3, 6][openFailures]
                openFailures += 1
                retry(after: delay, message: "\(message) \(delay) 秒后重试（\(openFailures)/3）。")
            } else if config.resumingAfterPower, (error as? NinebotSocketError)?.isRouteUnavailable == true {
                retry(after: 12, message: "车辆已重新上线，等待仪表 Wi-Fi 路由就绪，12 秒后再试。")
            } else {
                running = false
                preparedFirstFrame = nil
                setState(.failed(message))
                onLog?("投屏启动失败：\(message)")
            }
        }
    }

    private func retry(after seconds: Int, message: String) {
        closeTransport(notifyDashboard: false)
        setState(.retrying(message))
        onLog?(message)
        let id = sessionID
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.running, self.sessionID == id else { return }
            self.retryTask = nil
            self.openTransport()
        }
        retryTask = task
        queue.asyncAfter(deadline: .now() + .seconds(seconds), execute: task)
    }

    func stop(notifyDashboard: Bool = true) {
        queue.async { [weak self] in self?._stop(notifyDashboard: notifyDashboard) }
    }

    private func _stop(notifyDashboard: Bool) {
        guard running else { setState(.idle); return }
        running = false
        retryTask?.cancel()
        retryTask = nil
        closeTransport(notifyDashboard: notifyDashboard)
        setState(.idle)
        onLog?("已停止九号仪表推流")
    }

    private func closeTransport(notifyDashboard: Bool) {
        inputLock.withLock {
            acceptingFrames = false
            newestInput = nil
        }
        controlPoll?.cancel()
        controlPoll = nil
        heartbeatTimer?.cancel(); heartbeatTimer = nil
        videoKeepaliveTimer?.cancel()
        videoKeepaliveTimer = nil
        lastRenderedVideoBuffer = nil
        lastEncodedTimestampMs = nil
        preparedFirstFrame = nil
        if notifyDashboard, let control = controlSocket {
            do {
                if config.model == .fourThree {
                    let stamp = UInt64(Date().timeIntervalSince1970 * 1000)
                    try control.send(jpegPacketizer.bye(timestamp: UInt32(truncatingIfNeeded: stamp), unixMilliseconds: stamp))
                } else {
                    try control.send(NinebotH264Packetizer.bye)
                }
                onLog?("已发送停止信号，本次累计发送 \(stats.framesSent) 帧")
            } catch { onLog?("仪表停止信号发送失败：\(error.localizedDescription)") }
        }
        discardEncoder()
        kcpSession = nil
        videoSocket?.close(); videoSocket = nil
        controlSocket?.close(); controlSocket = nil
        pendingBuffer = nil
        pendingKeyframe = false
    }

    // MARK: frame input — safe to call from any thread

    func submitFrame(_ pixelBuffer: CVPixelBuffer, timestampMs: Int64, forceKeyframe: Bool = false) {
        let schedule = inputLock.withLock {
            guard acceptingFrames else { return false }
            newestInput = InputFrame(buffer: pixelBuffer, timestamp: timestampMs,
                                     forceKeyframe: forceKeyframe || newestInput?.forceKeyframe == true)
            guard !drainScheduled else { return false }
            drainScheduled = true
            return true
        }
        if schedule { queue.async { [weak self] in self?.takeNewestFrame() } }
    }

    private func takeNewestFrame() {
        let frame = inputLock.withLock {
            defer { newestInput = nil; drainScheduled = false }
            return newestInput
        }
        guard let frame, videoSocket != nil, !temporaryVideoPort || state == .streaming else { return }
        if config.model == .fourThree && state != .streaming { return }
        if config.model == .seven && (state != .streaming || kcpSession?.canAcceptFrame != true) { return }
        preparedFirstFrame = nil
        lastRenderedVideoBuffer = frame.buffer
        scheduleVideoKeepalive()
        let now = ProcessInfo.processInfo.systemUptime
        if config.model == .fourThree {
            sendJPEG(frame.buffer, at: now)
            return
        }
        // The renderer paces capture. Variable draw times can bring two on-time frames
        // close together here. Keep the newest input while the encoder is occupied.
        pendingBuffer = frame.buffer
        pendingTimestampMs = frame.timestamp
        pendingKeyframe = pendingKeyframe || frame.forceKeyframe
        if let submittedAt, now - submittedAt >= 2 {
            recoverEncoder("H.264 已有新画面等待，上一帧超过 2 秒没有回调")
        } else {
            pumpEncode()
        }
    }

    private func sendPreparedFirstFrame() {
        guard let frame = preparedFirstFrame else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - frame.capturedAt < 5 else {
            preparedFirstFrame = nil
            return
        }
        if config.model == .fourThree {
            guard sendJPEG(frame.buffer, at: now, preparedJPEG: frame.data) else { return }
        } else {
            switch config.model {
            case .five:
                guard !temporaryVideoPort || state == .streaming else { return }
            case .seven:
                guard state == .streaming, kcpSession?.canAcceptFrame == true else { return }
            case .fourThree: return
            }
            let timestamp = Int64(now * 1000)
            guard send(encoded: H264EncodedFrame(data: frame.data, isKeyframe: true,
                                                 presentationTime: CMTime(value: timestamp, timescale: 1000))) else { return }
            lastEncodedTimestampMs = timestamp
            // The live encoder is a new H.264 session, so start it with its own IDR.
            waitingKeyframe = true
        }
        preparedFirstFrame = nil
        lastRenderedVideoBuffer = frame.buffer
        scheduleVideoKeepalive()
        onLog?("已发送提前准备的主题首帧")
    }

    private func startVideoKeepalive() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .distantFuture)
        timer.setEventHandler { [weak self] in self?.sendVideoKeepalive() }
        timer.resume()
        videoKeepaliveTimer = timer
    }

    private func scheduleVideoKeepalive() {
        let interval = DispatchTimeInterval.milliseconds(config.model == .fourThree ? 300 : 200)
        videoKeepaliveTimer?.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(8))
    }

    private func sendVideoKeepalive() {
        // Feed real video during a render gap so a parked instrument does not reclaim
        // the screen. Fresh input always wins, and standby never sends a cached frame.
        guard state == .streaming, let buffer = lastRenderedVideoBuffer,
              pendingBuffer == nil, submittedAt == nil,
              inputLock.withLock({ acceptingFrames && !drainScheduled }) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if config.model == .fourThree {
            sendJPEG(buffer, at: now)
            return
        }
        guard encoder != nil, config.model != .seven || kcpSession?.canAcceptFrame == true else { return }
        pendingBuffer = buffer
        pendingTimestampMs = Int64(now * 1000)
        pumpEncode()
    }

    func setBackgrounded(_ value: Bool) {
        queue.async { [weak self] in
            guard let self, self.backgrounded != value else { return }
            self.backgrounded = value
            guard self.running, self.videoSocket != nil else { return }
            self.onLog?(value ? "投屏进入后台" : "投屏回到前台")
            if !value {
                self.waitingKeyframe = true
                if self.encoderRetry != nil {
                    self.discardEncoder()
                    self.useNV12 = false
                    self.encoderRetries = 0
                    self.openEncoder()
                }
            }
        }
    }

    private func discardEncoder() {
        encoderGeneration &+= 1
        encoderRetry?.cancel()
        encoderRetry = nil
        encoder?.invalidate()
        encoder = nil
        submittedAt = nil
        consecutiveDrops = 0
        waitingKeyframe = true
    }

    private func openEncoder() {
        guard running, videoSocket != nil, config.model != .fourThree else { return }
        let generation = encoderGeneration
        do {
            encoder = try H264Encoder(width: config.model.width, height: config.model.height,
                                      fps: config.fps, bitrate: config.bitrateKbps * 1000, useNV12: useNV12) { [weak self] result in
                self?.queue.async { [weak self] in
                    guard let self, self.running, self.encoderGeneration == generation else { return }
                    self.handleEncoded(result)
                }
            }
            pumpEncode()
        } catch {
            recoverEncoder(error.localizedDescription)
        }
    }

    private func recoverEncoder(_ message: String) {
        discardEncoder()
        let keepTryingInBackground = backgrounded && (stats.framesSent > 0 || config.resumingAfterPower)
        if keepTryingInBackground && !useNV12 {
            useNV12 = true
            onLog?("后台画面已中断，切换到 CPU 转换的 NV12 视频输入")
        }
        guard encoderRetries < 3 || keepTryingInBackground else {
            running = false
            closeTransport(notifyDashboard: true)
            let reason = "H.264 编码器重试 3 次后仍失败：" + message
            onLog?(reason)
            setState(.failed(reason))
            return
        }
        let delay = encoderRetries < 3 ? 1 << encoderRetries : 15
        encoderRetries = min(encoderRetries + 1, 4)
        if encoderRetries == 4 {
            onLog?("\(message)；后台保留心跳，15 秒后再次尝试编码")
        } else {
            onLog?("\(message)；\(delay) 秒后重建 H.264 编码器（\(encoderRetries)/3）")
        }
        let generation = encoderGeneration
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.running, self.encoderGeneration == generation else { return }
            self.encoderRetry = nil
            self.openEncoder()
        }
        encoderRetry = task
        queue.asyncAfter(deadline: .now() + .seconds(delay), execute: task)
    }

    private func pumpEncode() {
        guard submittedAt == nil, let buffer = pendingBuffer, let encoder else { return }
        pendingBuffer = nil
        let forceKeyframe = pendingKeyframe || waitingKeyframe
        pendingKeyframe = false
        submittedAt = ProcessInfo.processInfo.systemUptime
        // A late render may have started before the keepalive frame.
        let timestamp = lastEncodedTimestampMs.map { max(pendingTimestampMs, $0 + 1) } ?? pendingTimestampMs
        lastEncodedTimestampMs = timestamp
        let time = CMTime(value: timestamp, timescale: 1000)
        do {
            try encoder.encode(buffer, presentationTime: time, forceKeyframe: forceKeyframe)
        } catch {
            recoverEncoder(error.localizedDescription)
        }
    }

    private func handleEncoded(_ result: Result<H264EncodedFrame, Error>) {
        submittedAt = nil
        switch result {
        case .success(let frame):
            consecutiveDrops = 0
            if !waitingKeyframe || frame.isKeyframe { send(encoded: frame) }
        case .failure(H264EncoderError.frameDropped):
            consecutiveDrops += 1
            if consecutiveDrops >= max(config.fps * 2, 10) {
                recoverEncoder("H.264 连续丢弃 \(consecutiveDrops) 帧")
                return
            }
        case .failure(let error):
            recoverEncoder(error.localizedDescription)
            return
        }
        pumpEncode()
    }

    @discardableResult
    private func send(encoded: H264EncodedFrame) -> Bool {
        guard let video = videoSocket else { return false }
        do {
            let timestampMs = UInt32(truncatingIfNeeded: CMTimeConvertScale(encoded.presentationTime,
                                                                          timescale: 1000, method: .default).value)
            let packets = packetizer.packets(for: encoded.data, timestampMilliseconds: timestampMs,
                                             isKeyframe: encoded.isKeyframe, repeatKeyframe: false,
                                             chunkSize: config.model == .seven ? NinebotKCP.mss - NinebotH264Packetizer.headerSize : NinebotH264Packetizer.chunkSize)
            if config.model == .seven {
                guard state == .streaming, let kcpSession, kcpSession.enqueueFrame(packets) else {
                    waitingKeyframe = true
                    return false
                }
                kcpSession.flush(at: ProcessInfo.processInfo.systemUptime)
            } else {
                for packet in packets { try video.send(packet) }
            }
            guard !packets.isEmpty else { return false }
            if encoded.isKeyframe {
                waitingKeyframe = false
                if encoderRetries > 0 {
                    encoderRetries = 0
                    onLog?("H.264 编码已恢复，已重新发送完整关键帧")
                }
            }
            stats.framesSent &+= 1
            if stats.framesSent == 1 { onLog?("首帧 H.264 已发送至仪表视频端口 5012（\(packets.count) 个 UDP 包）") }
            stats.packetsSent &+= UInt64(packets.count)
            stats.bytesSent &+= UInt64(encoded.data.count)
            let now = ProcessInfo.processInfo.systemUptime
            frameCountWindow.append(now)
            frameCountWindow = frameCountWindow.filter { now - $0 < 3 }
            stats.fpsActual = Double(frameCountWindow.count) / 3.0
            return true
        } catch {
            onLog?("视频发送失败：\(error.localizedDescription)，等待下一关键帧自动恢复")
            waitingKeyframe = true
            return false
        }
    }

    private func encodeJPEG(_ buffer: CVPixelBuffer) -> Data? {
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return jpegContext.jpegRepresentation(of: CIImage(cvPixelBuffer: buffer), colorSpace: CGColorSpaceCreateDeviceRGB(),
                                               options: [quality: 0.48])
    }

    @discardableResult
    private func sendJPEG(_ buffer: CVPixelBuffer, at now: TimeInterval, preparedJPEG: Data? = nil) -> Bool {
        guard state == .streaming, let video = videoSocket, now - lastJPEGFrame >= 1.0 / Double(config.fps) - 0.005 else { return false }
        lastJPEGFrame = now
        guard let jpeg = preparedJPEG ?? encodeJPEG(buffer) else { return false }
        let stamp = UInt32(truncatingIfNeeded: UInt64(Date().timeIntervalSince1970 * 1000))
        do {
            let packets = try jpegPacketizer.packets(for: jpeg, timestamp: stamp)
            for packet in packets { try video.send(packet) }
            stats.framesSent &+= 1
            stats.packetsSent &+= UInt64(packets.count)
            stats.bytesSent &+= UInt64(jpeg.count)
            return true
        } catch {
            onLog?("JPEG 发送失败：\(error.localizedDescription)")
            return false
        }
    }

    // MARK: heartbeat / control

    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.2, repeating: 1.0)
        timer.setEventHandler { [weak self] in self?.sendHeartbeat() }
        timer.resume()
        heartbeatTimer = timer
    }

    private func sendHeartbeat() {
        guard let control = controlSocket else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let previous = lastHeartbeatTick, now - previous > 4 {
            heartbeatSentAt.removeAll(keepingCapacity: true)
            resumeGraceUntil = now + 4
        }
        lastHeartbeatTick = now
        heartbeatCounter &+= 1
        do {
            let heartbeat = config.model == .fourThree
                ? NinebotJPEGPacketizer.heartbeat(counter: heartbeatCounter)
                : NinebotH264Packetizer.heartbeat(counter: heartbeatCounter)
            try control.send(heartbeat)
            heartbeatSentAt[heartbeatCounter] = ProcessInfo.processInfo.systemUptime
            heartbeatSentAt = heartbeatSentAt.filter { heartbeatCounter &- $0.key < 32 }
            if !firstHeartbeatLogged {
                firstHeartbeatLogged = true
                onLog?("已发送首个 UDP 5013 心跳包")
            }
        } catch {
            onLog?("心跳发送异常：\(error.localizedDescription)")
        }
        guard now >= resumeGraceUntil else { return }
        if lastReplyUptime == nil, initialRebinds < 2,
           ProcessInfo.processInfo.systemUptime - openedAt >= (initialRebinds == 0 ? 8 : 16) {
            initialRebinds += 1
            retry(after: 1, message: "首次心跳尚无回应，正在重新连接仪表 Wi-Fi 路由（\(initialRebinds)/2）。")
            return
        }
        if config.resumingAfterPower, lastReplyUptime == nil, initialRebinds >= 2, now - openedAt >= 20 {
            retry(after: 1, message: "重投仍在等待仪表首个心跳，重新选择 Wi-Fi 路由。")
            return
        }
        if state == .streaming, let last = lastReplyUptime, now - last > Self.heartbeatTimeout {
            onLog?("超过 4 秒未收到仪表心跳回应，等待重连…")
            setState(.waitingReply)
        }
    }

    private func startControlPolling(_ control: NinebotUDPSocket) {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let interval = config.model == .seven ? 10 : 40
        timer.schedule(deadline: .now(), repeating: .milliseconds(interval), leeway: .milliseconds(4))
        timer.setEventHandler { [weak self, weak control] in
            guard let self, let control, self.controlSocket === control else { return }
            // recv is nonblocking. Limit each turn so a busy dashboard cannot starve video or STOP.
            for _ in 0..<32 {
                guard let data = try? control.receive() else { break }
                self.handleControl(data)
            }
            if self.config.model == .seven, let video = self.videoSocket, let kcp = self.kcpSession {
                let now = ProcessInfo.processInfo.systemUptime
                for _ in 0..<32 {
                    guard let data = try? video.receive() else { break }
                    _ = kcp.input(data, at: now)
                }
                while kcp.receive() != nil {}
                if kcp.update(at: now) {
                    self.kcpSession = nil
                    self.waitingKeyframe = true
                }
            }
        }
        controlPoll = timer
        timer.resume()
    }

    private func handleControl(_ data: Data) {
        let sevenReply = NinebotH264Packetizer.sevenInchHeartbeatReply(data)
        let counter: UInt32?
        switch config.model {
        case .five: counter = NinebotH264Packetizer.heartbeatReplyCounter(data)
        case .fourThree:
            counter = NinebotJPEGPacketizer.heartbeatReplyCounter(data) ?? NinebotH264Packetizer.heartbeatReplyCounter(data)
        case .seven: counter = sevenReply?.counter
        }
        if let counter {
            let now = ProcessInfo.processInfo.systemUptime
            guard let sent = heartbeatSentAt.removeValue(forKey: counter), now - sent <= 3 else { return }
            if config.model == .seven, let conversation = sevenReply?.conversation,
               kcpSession?.conversation != conversation, let video = videoSocket {
                kcpSession = NinebotKCP(conversation: conversation) { [weak video] packet in try? video?.send(packet) }
                waitingKeyframe = true
            }
            lastReplyUptime = now
            stats.lastHeartbeatReplyAt = Date()
            stats.rttMs = (ProcessInfo.processInfo.systemUptime - sent) * 1000
            if state == .waitingReply {
                waitingKeyframe = true
                if !firstReplyLogged {
                    firstReplyLogged = true
                    onLog?("收到九号仪表心跳回应 (counter=\(counter))")
                }
                setState(.streaming)
            }
            sendPreparedFirstFrame()
            if let notify = onConfirmedHeartbeat {
                let id = sessionID
                DispatchQueue.main.async { notify(id, now) }
            }
            return
        }
        let bytes = [UInt8](data)
        guard bytes.count >= 8 else { return }
        // dashboard feedback: best-effort, mirrors the original app's log strings
        switch bytes[1] {
        case 0xd1:
            stats.dashboardLossReports &+= 1
            onLog?("收到仪表 5013 丢包报告 (value=\(bytes[4]))")
        case 0xd2 where bytes.count >= 12:
            let kbps = Int(readLE32(bytes, at: 8))
            if kbps > 0 {
                onDashboardFeedback?("仪表请求码率 \(kbps)")
                onLog?("收到仪表 5013 请求码率：\(kbps) kbps")
            }
        case 0xd3 where bytes.count >= 12:
            let fps = Int(readLE32(bytes, at: 8))
            if fps > 0 {
                onDashboardFeedback?("仪表请求帧率 \(fps)")
                onLog?("收到仪表 5013 请求帧率：\(fps)")
            }
        default:
            onLog?("收到未知 5013 报文 (\(bytes.prefix(4).map { String(format: "%02x", $0) }.joined(separator: " ")))")
        }
    }

    private func readLE32(_ bytes: [UInt8], at index: Int) -> UInt32 {
        UInt32(bytes[index]) | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2]) << 16 | UInt32(bytes[index + 3]) << 24
    }

    private func setState(_ next: State) {
        guard state != next else { return }
        stateLock.withLock { currentState = next }
        let handler = onStateChange
        let id = sessionID
        DispatchQueue.main.async { handler?(id, next) }
    }
}
