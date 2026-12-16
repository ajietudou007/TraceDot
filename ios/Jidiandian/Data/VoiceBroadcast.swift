import AVFoundation
import Foundation

/// 语音广播：场景、模板、车站、车次与接口（接口 / 字段与安卓 `VoiceBroadcastScreen.kt` 一致）。
enum VoiceBroadcastData {

    static let stationApi = "https://data.railgo.zenglingkun.cn/api/station/preselect"
    static let boardApi = "https://rg-api.zenglingkun.cn/api/v2/getStationBigScreen"
    static let defaultRelay = "https://tts.jidiandian.top"

    static let hotStations = ["北京南", "上海虹桥", "广州南", "深圳北", "杭州东", "南京南", "成都东", "西安北"]

    struct Scene: Identifiable {
        let id: String
        let no: String
        let name: String
        let zh: String
        let en: String
    }

    static let scenes: [Scene] = [
        Scene(id: "boarding", no: "01", name: "开始检票",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车，现在开始检票。请各位旅客携带好随身物品，到{gate}进站，在{platform}候车。本次列车{timeZh}发车，请抓紧时间检票。请照顾好同行的老人和儿童，注意脚下安全。",
              en: "Attention please. Train {train} from {fromEN} to {toEN} is now boarding. Please take your belongings, proceed to {gateEN} for ticket inspection, and wait at {platformEN}. The train is scheduled to depart at {time}."),
        Scene(id: "stop", no: "02", name: "停止检票",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车，检票已经停止。请尚未上车的旅客尽快与车站工作人员联系，前往{gate}办理相关手续。列车即将发车，请勿翻越站台，注意安全。",
              en: "Attention please. Ticket inspection for Train {train} from {fromEN} to {toEN} has now closed. Passengers who have not yet boarded, please contact station staff at {gateEN} immediately."),
        Scene(id: "arrive", no: "03", name: "列车到达",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车，已经到达本站。请在{platform}下车的旅客携带好随身物品，按照站台引导有序出站。需要换乘的旅客，请留意站内换乘引导标识。",
              en: "Attention please. Train {train} from {fromEN} to {toEN} has arrived at {stationEN}. Passengers alighting, please take your belongings and exit in order following the platform signs."),
        Scene(id: "depart", no: "04", name: "即将发车",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车即将发车，车门即将关闭。请已经上车的旅客坐稳扶好，请勿在车厢连接处停留。站台上的旅客请退至安全线以内，注意安全。",
              en: "Attention please. Train {train} from {fromEN} to {toEN} is about to depart. The doors are closing. Passengers on the platform, please stand behind the safety line."),
        Scene(id: "delay", no: "05", name: "晚点通知",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车，因{reason}，预计晚点{delay}分钟。请您在候车区域耐心等候，关注车站广播和显示屏信息。给您带来的不便，敬请谅解。",
              en: "Attention please. Train {train} from {fromEN} to {toEN} is delayed by approximately {delay} minutes due to {reasonEN}. Please wait patiently in the waiting area."),
        Scene(id: "safety", no: "06", name: "安全提示",
              zh: "旅客们请注意：为了您和他人的安全，请不要在站台上追逐奔跑，不要越过安全白线，不要在站台边缘停留。携带大件行李的旅客，请乘坐无障碍电梯。严禁携带易燃易爆等危险品进站上车。",
              en: "Attention please. For your safety, please do not run on the platform, do not cross the safety line, and do not stand at the platform edge. Dangerous articles are strictly prohibited."),
        Scene(id: "care", no: "07", name: "重点旅客",
              zh: "旅客们请注意：由{from}开往{to}的{train}次列车有重点旅客需要帮助，请车站工作人员到{gate}集合，协助旅客进站乘车。请照顾好同行的老人、儿童和行动不便的旅客。",
              en: "Attention please. Train {train} from {fromEN} to {toEN} requires assistance for passengers with special needs. Station staff please gather at {gateEN}."),
        Scene(id: "emergency", no: "08", name: "应急广播",
              zh: "紧急通知：{station}站{emerArea}发生{emerType}，请全体旅客在工作人员引导下，按照安全出口指示有序撤离到站前广场，不要乘坐电梯，不要携带大件行李。",
              en: "Emergency notice. A {emerTypeEn} has occurred at {stationEN}. All passengers please evacuate in order following the exit signs. Do not use the elevators."),
    ]

    static func scene(_ id: String) -> Scene {
        scenes.first { $0.id == id } ?? scenes[0]
    }

    struct Chime: Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    static let startChimes: [Chime] = [
        Chime(key: "toa", label: "四音提示音（默认）"),
        Chime(key: "jzStart", label: "京张 · 开始"),
        Chime(key: "xwStart", label: "先维 · 开始"),
        Chime(key: "ycStart", label: "易程 · 开始"),
        Chime(key: "jrStart", label: "JR 东武铁道 · 开始"),
        Chime(key: "none", label: "不播放"),
    ]

    static let endChimes: [Chime] = [
        Chime(key: "none", label: "不播放"),
        Chime(key: "jzEnd", label: "京张 · 结束"),
        Chime(key: "xwEnd", label: "先维 · 结束"),
        Chime(key: "xwEnd2", label: "先维 · 结束 2"),
        Chime(key: "ycEnd", label: "易程 · 结束"),
    ]

    static func chimeLabel(_ list: [Chime], _ key: String) -> String {
        list.first { $0.key == key }?.label ?? (list.first?.label ?? "")
    }

    struct Station: Identifiable, Hashable {
        let name: String
        let telecode: String
        var pinyin: String = ""
        var id: String { telecode + "|" + name }
    }

    struct Train: Identifiable, Hashable {
        let num: String
        let from: String
        let to: String
        let time: String
        let delay: Int
        let statusCode: String
        let statusText: String
        let gate: String

        var id: String { num }

        var statusClass: String {
            if statusCode.contains("STOP") || statusText.contains("停止") { return "stop" }
            if statusCode.contains("CHECK") || statusText.contains("检票") { return "check" }
            if delay > 0 || statusCode.contains("DELAY") || statusText.contains("晚点") { return "late" }
            if statusCode.contains("ARRIV") || statusText.contains("到达") { return "arrive" }
            return "wait"
        }
    }

    static func statusText(of code: String) -> String {
        switch code {
        case "CHECKING", "CHECK_BEGIN": return "检票中"
        case "CHECK_STOP": return "停止检票"
        case "DELAY": return "晚点"
        case "ARRIVED", "ARRIVE": return "到达"
        default: return "候车"
        }
    }

    static func cleanGate(_ raw: String?) -> String {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        var arr: [String] = []
        if let data = raw.data(using: .utf8),
           let list = try? JSONSerialization.jsonObject(with: data) as? [Any] {
            arr = list.map { "\($0)" }
        } else {
            arr = [raw]
        }
        let hit = arr.first { $0.contains("检票口") && !$0.contains("快速进站") }
            ?? arr.first { $0.contains("检票口") }
            ?? arr.first
            ?? ""
        var out = hit.replacingOccurrences(of: "快速进站[^厅]*厅", with: "", options: .regularExpression)
        out = out.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        return out
    }

    static func timeZh(_ t: String) -> String {
        guard let r = t.range(of: "(\\d{1,2}):(\\d{2})", options: .regularExpression) else {
            return t.isEmpty ? "—" : t
        }
        let s = String(t[r])
        let parts = s.split(separator: ":").map(String.init)
        guard parts.count == 2, let h = Int(parts[0]) else { return s }
        return "\(h)点\(parts[1])分"
    }

    static let enStation: [String: String] = [
        "北京南": "Beijing South", "北京西": "Beijing West", "北京": "Beijing",
        "上海虹桥": "Shanghai Hongqiao", "上海": "Shanghai", "广州南": "Guangzhou South",
        "深圳北": "Shenzhen North", "杭州东": "Hangzhou East", "南京南": "Nanjing South",
        "成都东": "Chengdu East", "西安北": "Xi'an North", "武汉": "Wuhan",
        "重庆北": "Chongqing North", "郑州东": "Zhengzhou East", "长沙南": "Changsha South",
        "天津西": "Tianjin West", "济南西": "Jinan West", "青岛": "Qingdao",
        "沈阳北": "Shenyang North", "合肥南": "Hefei South", "南昌西": "Nanchang West",
        "福州": "Fuzhou", "厦门北": "Xiamen North", "昆明南": "Kunming South",
        "贵阳北": "Guiyang North", "南宁东": "Nanning East", "哈尔滨西": "Harbin West",
        "长春": "Changchun", "太原南": "Taiyuan South", "石家庄": "Shijiazhuang",
        "兰州西": "Lanzhou West", "西宁": "Xining", "银川": "Yinchuan", "乌鲁木齐": "Urumqi",
    ]

    static func enName(_ name: String) -> String {
        var n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.hasSuffix("站") { n.removeLast() }
        return enStation[n] ?? n
    }

    static func fill(_ template: String, _ values: [String: String]) -> String {
        guard let re = try? NSRegularExpression(pattern: "\\{(\\w+)\\}") else { return template }
        let ns = template as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: template, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let key = m.numberOfRanges > 1 ? ns.substring(with: m.range(at: 1)) : ""
            out += values[key] ?? ""
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }

    // MARK: - 网络

    private static func fetchText(_ url: String) async throws -> String {
        guard let target = URL(string: url) else { throw URLError(.badURL) }
        var request = URLRequest(url: target)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else { throw NSError(domain: "vb", code: status, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"]) }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func escape(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
    }

    /// 严格 query 参数编码（对应安卓 `URLEncoder.encode(..., "UTF-8")`）：
    /// `.urlQueryAllowed` 不会转义 `+` / `&` / `=`，中继服务会把 `+3Hz` 里的 `+` 当成空格，
    /// 导致 Edge TTS 报 400、在线音色全部不可用。
    static func queryEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    static func searchStations(_ keyword: String) async -> [Station] {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if kw.isEmpty { return [] }
        guard let body = try? await fetchText(stationApi + "?keyword=" + escape(kw)),
              let data = body.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        var out: [Station] = []
        for o in arr {
            let name = (o["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let code = o["telecode"] as? String ?? ""
            if name.isEmpty || code.isEmpty { continue }
            out.append(Station(name: name, telecode: code, pinyin: o["pinyin"] as? String ?? ""))
        }
        return out
    }

    static func fetchBoard(_ telecode: String) async throws -> [Train] {
        let body = try await fetchText(boardApi + "?stationTelecode=" + escape(telecode))
        guard let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "vb", code: -1, userInfo: [NSLocalizedDescriptionKey: "大屏数据暂不可用"])
        }
        let ok = (root["success"] as? Bool) ?? ((root["success"] as? NSNumber)?.boolValue ?? false)
        if !ok {
            let msg = root["msg"] as? String ?? "大屏数据暂不可用"
            throw NSError(domain: "vb", code: -2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let arr = root["data"] as? [[String: Any]] ?? []
        var out: [Train] = []
        for o in arr {
            let num = (o["trainNum"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            if num.isEmpty { continue }
            let code = o["bigScreenStatusCode"] as? String ?? ""
            var from = o["trainStartStation"] as? String ?? ""
            if from.trimmingCharacters(in: .whitespaces).isEmpty { from = "—" }
            var to = o["trainEndStation"] as? String ?? ""
            if to.trimmingCharacters(in: .whitespaces).isEmpty { to = "—" }
            let delay = (o["timeDelay"] as? NSNumber)?.intValue ?? Int(o["timeDelay"] as? String ?? "") ?? 0
            var resolvedStatus = o["bigScreenStatus"] as? String ?? ""
            if resolvedStatus.trimmingCharacters(in: .whitespaces).isEmpty {
                resolvedStatus = statusText(of: code)
            }
            let gateRaw = o["bigScreenPort"] as? String ?? ""
            out.append(Train(
                num: num, from: from, to: to,
                time: o["time"] as? String ?? "",
                delay: delay,
                statusCode: code,
                statusText: resolvedStatus,
                gate: cleanGate(gateRaw.isEmpty ? nil : gateRaw)
            ))
        }
        return out.sorted { a, b in
            let ta = a.time.isEmpty ? "99:99" : a.time
            let tb = b.time.isEmpty ? "99:99" : b.time
            return ta < tb
        }
    }

    static func fetchAudio(_ url: String) async throws -> Data {
        guard let target = URL(string: url) else { throw URLError(.badURL) }
        var request = URLRequest(url: target)
        request.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw NSError(domain: "vb", code: status, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"])
        }
        return data
    }

    // MARK: - 四音提示音（44100Hz / 16bit 单声道 WAV，G#4 → C#5 → D#5 → G#5）
    // 与安卓 `TOA_CHIME_WAV` 同一套合成参数。

    static let toaChimeWav: Data = {
        let sr = 44100
        let total = 3.30
        let n = Int(Double(sr) * total)
        var buf = [Double](repeating: 0, count: n)
        let notes: [[Double]] = [
            [415.30, 0.00, 1.15, 0.95],
            [554.37, 0.48, 1.15, 1.00],
            [622.25, 0.96, 1.20, 1.00],
            [830.61, 1.44, 1.65, 1.10],
        ]
        let harmAmp = [0.62, 0.22, 0.10, 0.05]
        for note in notes {
            let f0 = note[0], delay = note[1], len = note[2], gain = note[3]
            for h in 1...4 {
                let amp = 0.5 * gain * harmAmp[h - 1]
                let decayEnd = len * (1 - Double(h - 1) * 0.18)
                let start = Int(delay * Double(sr))
                let stop = min(n, Int((delay + len + 0.05) * Double(sr)))
                if start >= stop { continue }
                for i in start..<stop {
                    let t = Double(i) / Double(sr) - delay
                    let env = t < 0.012 ? t / 0.012 : exp(-log(2500.0) * (t - 0.012) / (decayEnd - 0.012))
                    buf[i] += amp * env * sin(2 * Double.pi * f0 * Double(h) * t)
                }
            }
        }
        let fade = Int(Double(sr) * 0.02)
        if fade > 0 && fade < n {
            for i in 0..<fade {
                buf[n - 1 - i] *= Double(i) / Double(fade)
            }
        }
        var out = Data(capacity: 44 + n * 2)
        func putLE(_ v: Int, _ bytes: Int) {
            for b in 0..<bytes { out.append(UInt8((v >> (8 * b)) & 0xFF)) }
        }
        out.append(contentsOf: Array("RIFF".utf8))
        putLE(36 + n * 2, 4)
        out.append(contentsOf: Array("WAVE".utf8))
        out.append(contentsOf: Array("fmt ".utf8))
        putLE(16, 4); putLE(1, 2); putLE(1, 2)
        putLE(sr, 4); putLE(sr * 2, 4); putLE(2, 2); putLE(16, 2)
        out.append(contentsOf: Array("data".utf8))
        putLE(n * 2, 4)
        for i in 0..<n {
            let v = Int(max(-1, min(1, buf[i])) * 32767)
            putLE(v & 0xFFFF, 2)
        }
        return out
    }()
}

// MARK: - 播报引擎（AVSpeechSynthesizer + AVAudioPlayer，对应安卓 TextToSpeech / MediaPlayer）

final class VoiceBroadcastEngine: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {

    @Published private(set) var playing = false
    @Published var tip = ""

    var voice = "local_auto"
    var rate: Float = 0.95
    var volume: Float = 0.85
    var relayBase = VoiceBroadcastData.defaultRelay
    var bakerBase = ""

    /// 页面内提示（对应安卓 Toast）。
    var onToast: ((String) -> Void)?

    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var token = 0
    private var speechDone: (() -> Void)?

    override init() {
        super.init()
        synth.delegate = self
    }

    func stop() {
        token += 1
        speechDone = nil
        synth.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        DispatchQueue.main.async {
            self.playing = false
            self.tip = ""
        }
    }

    /// 完整播报链：开始提示音 → 中文 → 英文 → 结束提示音。
    func broadcast(preview: Bool, zh: String, en: String, playEn: Bool,
                   chimeStart: String, chimeEnd: String) {
        stop()
        let token = self.token
        let parts: [String] = {
            var out: [String] = []
            let zhAll = zh.trimmingCharacters(in: .whitespacesAndNewlines)
            if !zhAll.isEmpty { out.append(preview ? String(zhAll.prefix(48)) : zhAll) }
            let enAll = en.trimmingCharacters(in: .whitespacesAndNewlines)
            if playEn && !enAll.isEmpty { out.append(preview ? String(enAll.prefix(90)) : enAll) }
            return out
        }()
        if parts.isEmpty {
            onToast?("播报文本为空")
            return
        }
        playing = true
        tip = preview ? "试听中…" : "正在播报…"

        func finish() {
            if token != self.token { return }
            self.playing = false
            self.tip = ""
        }

        func step(_ i: Int) {
            if token != self.token { return }
            if i >= parts.count {
                if !preview && chimeEnd != "none" {
                    self.tip = "结束提示音…"
                    self.playChime(chimeEnd, token: token) { finish() }
                } else {
                    finish()
                }
                return
            }
            if parts.count == 1 {
                self.tip = preview ? "试听中…" : "正在播报…"
            } else if i == 0 {
                self.tip = "正在播报中文…"
            } else {
                self.tip = "正在播报英文…"
            }
            self.speakOne(parts[i], token: token) { step(i + 1) }
        }

        if chimeStart != "none" {
            tip = "提示音…"
            playChime(chimeStart, token: token) { step(0) }
        } else {
            step(0)
        }
    }

    /// 试听单个提示音（设置页）。
    func previewChime(_ key: String) {
        if key == "none" { return }
        stop()
        let token = self.token
        playChime(key, token: token) {}
    }

    private func playChime(_ key: String, token: Int, onDone: @escaping () -> Void) {
        if token != self.token { return }
        if key == "none" { onDone(); return }
        if key == "toa" {
            DispatchQueue.global(qos: .userInitiated).async {
                let data = VoiceBroadcastData.toaChimeWav
                DispatchQueue.main.async {
                    if token != self.token { return }
                    self.playAudio(data, token: token, onDone: onDone)
                }
            }
            return
        }
        // 安卓端内嵌的 MP3 提示音未随 iOS 包投递：显式提示边界，不伪造播放成功。
        onToast?("iOS 包未内置该车站提示音，当前仅支持「四音提示音」")
        onDone()
    }

    private func playAudio(_ data: Data, token: Int, onDone: @escaping () -> Void) {
        if token != self.token { onDone(); return }
        do {
            let p = try AVAudioPlayer(data: data)
            p.delegate = self
            p.volume = volume
            p.prepareToPlay()
            player = p
            p.play()
            pendingCompletion = { [weak self] in
                guard let self, token == self.token else { return }
                self.player = nil
                onDone()
            }
        } catch {
            onDone()
        }
    }

    private var pendingCompletion: (() -> Void)?

    private func speakOne(_ content: String, token: Int, onDone: @escaping () -> Void) {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || token != self.token {
            onDone(); return
        }
        let nRate = Int((rate - 1) * 100)
        let rateStr = (nRate >= 0 ? "+" : "") + "\(nRate)%"
        let hasZh = content.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        let useRelay = voice == "relay_xiaoxiao" || voice == "relay_yunxi" || voice == "relay_xiaoyi" || voice == "en_aria" || voice == "baker"
        if !useRelay {
            // 端侧离线 / 轻量离线在 iOS 上统一由 AVSpeechSynthesizer 合成
            _ = hasZh
            speakSystem(content, token: token, onDone: onDone)
            return
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                let data: Data
                if self.voice == "baker" {
                    let base = self.bakerBase.trimmingCharacters(in: .whitespacesAndNewlines)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if base.isEmpty { throw NSError(domain: "vb", code: -3, userInfo: [NSLocalizedDescriptionKey: "未填写标贝服务地址"]) }
                    let speed = String(format: "%.2f", self.rate)
                    let text = VoiceBroadcastData.queryEncode(content)
                    data = try await VoiceBroadcastData.fetchAudio("\(base)/tts?text=\(text)&speed=\(speed)&style=standard&voice=baker")
                } else {
                    data = try await self.relayBytes(content, rateStr: rateStr)
                }
                await MainActor.run {
                    if token != self.token { return }
                    self.playAudio(data, token: token, onDone: onDone)
                }
            } catch {
                await MainActor.run {
                    if token != self.token { return }
                    self.onToast?("在线语音不可用，已改用系统语音")
                    self.speakSystem(content, token: token, onDone: onDone)
                }
            }
        }
    }

    private func relayBytes(_ content: String, rateStr: String) async throws -> Data {
        let base = relayBase.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let root = base.isEmpty ? VoiceBroadcastData.defaultRelay : base
        let hasZh = content.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        let voiceId: String
        if !hasZh {
            voiceId = "en-US-AriaNeural"
        } else {
            switch voice {
            case "relay_yunxi": voiceId = "zh-CN-YunxiNeural"
            case "relay_xiaoyi": voiceId = "zh-CN-XiaoyiNeural"
            case "en_aria": voiceId = "en-US-AriaNeural"
            default: voiceId = "zh-CN-XiaoxiaoNeural"
            }
        }
        let text = VoiceBroadcastData.queryEncode(content)
        let rate = VoiceBroadcastData.queryEncode(rateStr)
        let pitch = VoiceBroadcastData.queryEncode("+3Hz")
        return try await VoiceBroadcastData.fetchAudio("\(root)/tts?text=\(text)&voice=\(voiceId)&rate=\(rate)&pitch=\(pitch)&volume=1")
    }

    private func speakSystem(_ content: String, token: Int, onDone: @escaping () -> Void) {
        if token != self.token { onDone(); return }
        synth.stopSpeaking(at: .immediate)
        speechDone = { [weak self] in
            guard let self, token == self.token else { return }
            onDone()
        }
        let utterance = AVSpeechUtterance(string: content)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        // 安卓语速范围 0.6–1.4，默认 0.95；AVSpeech 默认 0.5 对应原速。
        utterance.rate = Float(max(0.1, min(1.0, Double(rate) * 0.5)))
        utterance.volume = volume
        synth.speak(utterance)
    }

    // MARK: - AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let cb = speechDone
        speechDone = nil
        DispatchQueue.main.async { cb?() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speechDone = nil
    }

    // MARK: - AVAudioPlayerDelegate

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let cb = pendingCompletion
        pendingCompletion = nil
        DispatchQueue.main.async { cb?() }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let cb = pendingCompletion
        pendingCompletion = nil
        DispatchQueue.main.async { cb?() }
    }
}
