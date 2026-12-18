import AVFoundation
import Foundation
import UIKit

struct LogEntry: Identifiable {
    let id = UUID()
    let date: Date
    let text: String
}

private let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "pt_BR")
    f.dateFormat = "dd/MM HH:mm:ss"
    return f
}()

func vigiaTime(_ date: Date) -> String { timeFormatter.string(from: date) }

/// Coordena tudo: câmera → detecção → confirmação por IA → ligação; energia; heartbeat; Telegram.
@MainActor
final class Monitor: ObservableObject {
    @Published private(set) var config: AppConfig
    @Published private(set) var mode: ArmMode
    @Published private(set) var armedNow = false
    @Published private(set) var personVisible = false
    @Published private(set) var sceneLight: Double = 0
    @Published private(set) var lastAlertAt: Date?
    @Published private(set) var batteryText = "—"
    @Published private(set) var chargerText = "—"
    @Published private(set) var thermalText = "Normal"
    @Published private(set) var heartbeatText = "—"
    @Published private(set) var telegramText = "—"
    @Published private(set) var cameraText = "Iniciando…"
    @Published private(set) var log: [LogEntry] = []
    @Published var dimmed = false {
        didSet {
            guard dimmed != oldValue else { return }
            if dimmed {
                savedBrightness = UIScreen.main.brightness
                UIScreen.main.brightness = 0
            } else {
                UIScreen.main.brightness = savedBrightness
            }
        }
    }

    let camera = CameraManager()
    private let twilio = TwilioCaller()
    private let claude = ClaudeVerifier()
    private let telegram = TelegramBot()

    private var started = false
    private var hits = 0
    private var incidentInProgress = false
    private var cooldownUntil = Date.distantPast
    private var lastFrameAt = Date()
    private var darkSince: Date?
    private var darkWarned = false
    private var unpluggedSince: Date?
    private var powerAlertActive = false
    private var lowBatteryAlerted = false
    private var lastCameraWarning = Date.distantPast
    private var lastArmedState: Bool?
    private var savedBrightness: CGFloat = 0.5
    private var observers: [NSObjectProtocol] = []

    init() {
        config = AppConfig.load()
        mode = ArmMode(rawValue: UserDefaults.standard.string(forKey: "vigia.mode") ?? "") ?? .auto
    }

    // MARK: - Início

    func start() {
        guard !started else { return }
        started = true

        UIApplication.shared.isIdleTimerDisabled = true
        UIDevice.current.isBatteryMonitoringEnabled = true

        camera.setMinConfidence(Float(config.minConfidence))
        camera.onFrame = { [weak self] frame in
            Task { @MainActor in self?.handle(frame) }
        }

        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            UIDevice.batteryStateDidChangeNotification,
            UIDevice.batteryLevelDidChangeNotification
        ]
        for name in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.evaluatePower() }
            })
        }
        observers.append(center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.evaluateThermal() }
        })
        let cameraProblems: [Notification.Name] = [
            .AVCaptureSessionWasInterrupted,
            .AVCaptureSessionRuntimeError
        ]
        for name in cameraProblems {
            observers.append(center.addObserver(forName: name, object: camera.session, queue: .main) { [weak self] note in
                Task { @MainActor in self?.cameraProblem(note.name.rawValue) }
            })
        }

        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                if granted {
                    self.camera.start()
                    self.addLog("Câmera iniciada")
                } else {
                    self.cameraText = "Sem permissão"
                    self.addLog("Permissão da câmera negada — libere em Ajustes › Vigia")
                }
            }
        }

        lastFrameAt = Date()
        evaluatePower()
        evaluateThermal()
        updateArmedState(announce: false)
        addLog("Vigia iniciado — modo \(mode.label)")

        Task { await housekeepingLoop() }
        Task { await heartbeatLoop() }
        Task { await telegramLoop() }
    }

    /// Chamado quando o app volta para a frente.
    func resume() {
        guard started else { return }
        camera.start()
        evaluatePower()
    }

    // MARK: - Ações da interface

    func setMode(_ newMode: ArmMode, announce: Bool = true) {
        mode = newMode
        UserDefaults.standard.set(newMode.rawValue, forKey: "vigia.mode")
        addLog("Modo: \(newMode.label)")
        updateArmedState(announce: announce)
    }

    func updateConfig(_ newConfig: AppConfig) {
        config = newConfig
        newConfig.save()
        camera.setMinConfidence(Float(newConfig.minConfidence))
        updateArmedState(announce: true)
        addLog("Configurações salvas")
    }

    func testCall() {
        let cfg = config
        Task { await placeAlertCall("Este é um teste do sistema de vigilância do \(cfg.cameraName).", cfg: cfg) }
    }

    func testAI() {
        let cfg = config
        Task {
            guard cfg.aiConfigured else { addLog("Configure a chave da Anthropic primeiro"); return }
            guard let jpeg = await camera.snapshot() else { addLog("Não consegui capturar a imagem"); return }
            addLog("Testando a IA com a imagem atual…")
            let verdict = await claude.verify(jpeg: jpeg, config: cfg)
            switch verdict {
            case .person(let d): addLog("IA: há pessoa — \(d)")
            case .noPerson(let d): addLog("IA: sem pessoa — \(d)")
            case .failed(let e): addLog("IA falhou: \(e)")
            }
        }
    }

    func testTelegram() {
        let cfg = config
        Task {
            guard cfg.telegramConfigured, !cfg.telegramChatId.isEmpty else {
                addLog("Configure o token e o chat ID do Telegram primeiro"); return
            }
            guard let jpeg = await camera.snapshot() else { addLog("Não consegui capturar a imagem"); return }
            let ok = await telegram.sendPhoto(jpeg, caption: "📷 Teste do Vigia — \(cfg.cameraName)",
                                              chatId: cfg.telegramChatId, token: cfg.telegramBotToken)
            addLog(ok ? "Foto de teste enviada ao Telegram" : "Falha ao enviar foto ao Telegram")
        }
    }

    // MARK: - Detecção

    private func handle(_ frame: FrameResult) {
        lastFrameAt = Date()
        if cameraText != "Ativa" { cameraText = "Ativa" }
        sceneLight = frame.luma
        personVisible = frame.personCount > 0
        hits = frame.personCount > 0 ? min(hits + 1, 20) : max(0, hits - 1)
        checkDarkness(frame.luma)

        guard armedNow,
              !incidentInProgress,
              Date() >= cooldownUntil,
              hits >= max(1, config.consecutiveHits),
              let jpeg = frame.jpeg else { return }
        startIncident(jpeg: jpeg)
    }

    private func startIncident(jpeg: Data) {
        incidentInProgress = true
        let cfg = config
        Task {
            var description = "pessoa detectada"
            if cfg.aiConfigured {
                addLog("Pessoa detectada — confirmando com a IA…")
                let verdict = await claude.verify(jpeg: jpeg, config: cfg)
                switch verdict {
                case .noPerson(let d):
                    addLog("IA descartou o alarme: \(d)")
                    cooldownUntil = Date().addingTimeInterval(45)
                    hits = 0
                    incidentInProgress = false
                    return
                case .person(let d):
                    if !d.isEmpty { description = d }
                    addLog("IA confirmou: \(description)")
                case .failed(let e):
                    addLog("IA indisponível (\(e)) — alertando mesmo assim")
                }
            } else {
                addLog("Pessoa detectada")
            }

            cooldownUntil = Date().addingTimeInterval(Double(max(1, cfg.cooldownMinutes)) * 60)
            lastAlertAt = Date()

            // Fotos pelo Telegram em paralelo à ligação
            Task {
                await sendPhoto(jpeg, caption: "🚨 Alerta no \(cfg.cameraName): \(description)", cfg: cfg)
                for i in 1...3 {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if let more = await camera.snapshot() {
                        await sendPhoto(more, caption: "📷 +\(i * 5)s", cfg: cfg)
                    }
                }
            }

            await placeAlertCall("Alerta! Alguém entrou no \(cfg.cameraName). \(description)", cfg: cfg)
            incidentInProgress = false
        }
    }

    private func checkDarkness(_ luma: Double) {
        let threshold = Double(config.darkThresholdPercent) / 100
        if luma < threshold {
            if darkSince == nil { darkSince = Date() }
            if armedNow, !darkWarned, let since = darkSince, Date().timeIntervalSince(since) > 120 {
                darkWarned = true
                let msg = "🌑 A imagem do \(config.cameraName) está muito escura (luz apagada ou câmera coberta). "
                    + "Assim a detecção de pessoas não funciona."
                addLog(msg)
                notifyTelegram(msg)
            }
        } else if luma > threshold * 1.5 {
            darkSince = nil
            darkWarned = false
        }
    }

    // MARK: - Ligação

    private func placeAlertCall(_ message: String, cfg: AppConfig) async {
        guard cfg.twilioConfigured else {
            addLog("Twilio não configurado — ligação não feita")
            notifyTelegram("⚠️ \(message) (Twilio não configurado, sem ligação)")
            return
        }
        let attempts = max(1, cfg.callRetries + 1)
        for attempt in 1...attempts {
            do {
                let sid = try await twilio.placeCall(message: message, config: cfg)
                addLog("Ligando para \(cfg.alertPhoneNumber) (tentativa \(attempt) de \(attempts))")
                let status = await waitForCallEnd(sid: sid, cfg: cfg)
                addLog("Ligação terminou: \(callStatusLabel(status))")
                if status == "completed" { return }
            } catch {
                addLog("Falha ao ligar: \(error.localizedDescription)")
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
        notifyTelegram("⚠️ Não consegui completar a ligação de alerta. Mensagem: \(message)")
    }

    private func waitForCallEnd(sid: String, cfg: AppConfig) async -> String {
        let terminal: Set<String> = ["completed", "busy", "no-answer", "failed", "canceled"]
        for _ in 0..<24 { // até ~4 minutos
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            if let status = try? await twilio.callStatus(sid: sid, config: cfg), terminal.contains(status) {
                return status
            }
        }
        return "timeout"
    }

    private func callStatusLabel(_ status: String) -> String {
        switch status {
        case "completed": return "atendida"
        case "busy": return "ocupado"
        case "no-answer": return "não atendida"
        case "failed": return "falhou"
        case "canceled": return "cancelada"
        default: return status
        }
    }

    // MARK: - Energia e temperatura

    private func evaluatePower() {
        let device = UIDevice.current
        let level = device.batteryLevel
        let percent = level >= 0 ? Int((level * 100).rounded()) : -1
        batteryText = percent >= 0 ? "\(percent)%" : "?"

        switch device.batteryState {
        case .charging: chargerText = "Carregando"
        case .full: chargerText = "Conectado (cheia)"
        case .unplugged: chargerText = "DESCONECTADO"
        default: chargerText = "Desconhecido"
        }

        let cfg = config
        switch device.batteryState {
        case .charging, .full:
            unpluggedSince = nil
            if powerAlertActive {
                powerAlertActive = false
                lowBatteryAlerted = false
                let msg = "🔌 O iPhone do \(cfg.cameraName) voltou a carregar (bateria \(batteryText))."
                addLog(msg)
                notifyTelegram(msg)
                Task { await pingHeartbeat() }
            }
        case .unplugged:
            if unpluggedSince == nil {
                unpluggedSince = Date()
                addLog("Carregador desconectado")
            }
            if !powerAlertActive, let since = unpluggedSince,
               Date().timeIntervalSince(since) >= Double(cfg.unpluggedGraceSeconds) {
                powerAlertActive = true
                if percent >= 0, percent <= cfg.lowBatteryPercent { lowBatteryAlerted = true }
                let msg = "Atenção! O iPhone do \(cfg.cameraName) parou de carregar. Bateria em \(percent) por cento."
                addLog("🔋 " + msg)
                notifyTelegram("🔋 " + msg)
                Task {
                    await pingHeartbeat(fail: true)
                    await placeAlertCall(msg, cfg: cfg)
                }
            }
            if powerAlertActive, !lowBatteryAlerted, percent >= 0, percent <= cfg.lowBatteryPercent {
                lowBatteryAlerted = true
                let msg = "Atenção! A bateria do iPhone do \(cfg.cameraName) está em \(percent) por cento "
                    + "e ele continua sem carregar."
                addLog("🪫 " + msg)
                notifyTelegram("🪫 " + msg)
                Task { await placeAlertCall(msg, cfg: cfg) }
            }
        default:
            break
        }
    }

    private func evaluateThermal() {
        let state = ProcessInfo.processInfo.thermalState
        let text: String
        switch state {
        case .nominal: text = "Normal"
        case .fair: text = "Morno"
        case .serious: text = "QUENTE"
        case .critical: text = "CRÍTICO"
        @unknown default: text = "?"
        }
        guard text != thermalText else { return }
        thermalText = text
        if state == .serious || state == .critical {
            let msg = "🌡️ O iPhone do \(config.cameraName) está \(text.lowercased()). Verifique a ventilação e a bateria."
            addLog(msg)
            notifyTelegram(msg)
        }
    }

    // MARK: - Câmera parada

    private func cameraProblem(_ name: String) {
        addLog("Câmera: \(name) — reiniciando")
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            camera.restart()
        }
    }

    private func checkCameraWatchdog() {
        guard cameraText != "Sem permissão" else { return }
        guard Date().timeIntervalSince(lastFrameAt) > 30 else { return }
        cameraText = "Parada — reiniciando"
        camera.restart()
        if Date().timeIntervalSince(lastCameraWarning) > 600 {
            lastCameraWarning = Date()
            let msg = "📷 A câmera do \(config.cameraName) parou de enviar imagens; tentando reiniciar."
            addLog(msg)
            notifyTelegram(msg)
        }
    }

    // MARK: - Laços periódicos

    private func housekeepingLoop() async {
        while true {
            evaluatePower()
            updateArmedState(announce: true)
            checkCameraWatchdog()
            try? await Task.sleep(nanoseconds: 15_000_000_000)
        }
    }

    private func computeArmed() -> Bool {
        switch mode {
        case .armed: return true
        case .disarmed: return false
        case .auto:
            let hour = Calendar.current.component(.hour, from: Date())
            let start = config.armStartHour
            let end = config.armEndHour
            if start == end { return true }
            return start < end ? (hour >= start && hour < end) : (hour >= start || hour < end)
        }
    }

    private func updateArmedState(announce: Bool) {
        let now = computeArmed()
        armedNow = now
        if announce, let last = lastArmedState, last != now {
            let msg = now ? "🟢 Vigilância do \(config.cameraName) ARMADA" : "⚪️ Vigilância do \(config.cameraName) desarmada"
            addLog(msg)
            notifyTelegram(msg)
        }
        lastArmedState = now
        if !now { hits = 0 }
    }

    /// Ping de "estou vivo". Só manda se a câmera está funcionando e o iPhone está carregando;
    /// se os pings param, o healthchecks.io avisa você (cobre app fechado, iPhone desligado e internet caída).
    private func heartbeatLoop() async {
        while true {
            let cameraHealthy = Date().timeIntervalSince(lastFrameAt) < 60
            if !powerAlertActive && cameraHealthy {
                await pingHeartbeat()
            }
            let minutes = UInt64(max(1, config.heartbeatMinutes))
            try? await Task.sleep(nanoseconds: minutes * 60_000_000_000)
        }
    }

    private func pingHeartbeat(fail: Bool = false) async {
        let base = config.healthcheckURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: fail ? base + "/fail" : base) else {
            heartbeatText = "Não configurado"
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        do {
            let (_, status) = try await Net.data(request)
            heartbeatText = (200..<300).contains(status) ? "OK \(vigiaTime(Date()))" : "HTTP \(status)"
        } catch {
            heartbeatText = "Erro: \(error.localizedDescription)"
        }
    }

    // MARK: - Telegram

    private func notifyTelegram(_ text: String) {
        let cfg = config
        guard cfg.telegramConfigured, !cfg.telegramChatId.isEmpty else { return }
        Task { await telegram.send(text, chatId: cfg.telegramChatId, token: cfg.telegramBotToken) }
    }

    private func sendPhoto(_ jpeg: Data, caption: String, cfg: AppConfig) async {
        guard cfg.telegramConfigured, !cfg.telegramChatId.isEmpty else { return }
        let ok = await telegram.sendPhoto(jpeg, caption: caption, chatId: cfg.telegramChatId, token: cfg.telegramBotToken)
        if !ok { addLog("Falha ao enviar foto ao Telegram") }
    }

    private func telegramLoop() async {
        var offset: Int?
        var currentToken = ""
        while true {
            let cfg = config
            guard cfg.telegramConfigured else {
                telegramText = "Não configurado"
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                continue
            }
            if cfg.telegramBotToken != currentToken {
                currentToken = cfg.telegramBotToken
                offset = nil
            }
            do {
                if offset == nil {
                    // Ignora comandos antigos enviados enquanto o app estava fechado.
                    let old = try await telegram.getUpdates(offset: -1, timeout: 0, token: cfg.telegramBotToken)
                    offset = old.last.map { $0.update_id + 1 } ?? 0
                }
                let updates = try await telegram.getUpdates(offset: offset, timeout: 50, token: cfg.telegramBotToken)
                telegramText = "Conectado"
                for update in updates {
                    offset = update.update_id + 1
                    if let message = update.message, let text = message.text {
                        await handleCommand(text, chatId: String(message.chat.id))
                    }
                }
            } catch {
                telegramText = "Erro: \(error.localizedDescription)"
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    private func handleCommand(_ raw: String, chatId: String) async {
        let cfg = config
        let token = cfg.telegramBotToken
        func reply(_ text: String) async {
            await telegram.send(text, chatId: chatId, token: token)
        }

        guard chatId == cfg.telegramChatId else {
            await reply("Este chat não está autorizado. O ID deste chat é \(chatId) — coloque-o em telegramChatId no app Vigia.")
            addLog("Mensagem de um chat não autorizado (\(chatId))")
            return
        }

        let firstWord = raw.split(separator: " ").first.map(String.init) ?? ""
        let command = (firstWord.split(separator: "@").first.map(String.init) ?? "").lowercased()

        switch command {
        case "/status":
            await reply(statusSummary())
        case "/foto":
            if let jpeg = await camera.snapshot() {
                await sendPhoto(jpeg, caption: "📷 \(cfg.cameraName) — \(vigiaTime(Date()))", cfg: cfg)
            } else {
                await reply("Não consegui capturar a imagem.")
            }
        case "/armar":
            setMode(.armed, announce: false)
            await reply("🟢 Armado (ignorando o horário).")
        case "/desarmar":
            setMode(.disarmed, announce: false)
            await reply("⚪️ Desarmado.")
        case "/auto":
            setMode(.auto, announce: false)
            await reply("🕒 Seguindo o horário: arma às \(cfg.armStartHour)h e desarma às \(cfg.armEndHour)h. "
                        + "Agora está \(armedNow ? "armado" : "desarmado").")
        case "/testeligacao":
            await reply("Ligando…")
            await placeAlertCall("Este é um teste do sistema de vigilância do \(cfg.cameraName).", cfg: cfg)
        default:
            await reply("""
            Comandos do Vigia:
            /status — situação atual
            /foto — foto agora
            /armar — arma e ignora o horário
            /desarmar — desarma
            /auto — volta a seguir o horário
            /testeligacao — faz uma ligação de teste
            """)
        }
    }

    private func statusSummary() -> String {
        let lastAlert = lastAlertAt.map { vigiaTime($0) } ?? "nenhum"
        return """
        📊 Vigia — \(config.cameraName)
        Modo: \(mode.label) · \(armedNow ? "ARMADO" : "desarmado")
        Pessoa na imagem agora: \(personVisible ? "sim" : "não")
        Luz da cena: \(Int(sceneLight * 100))%
        Bateria: \(batteryText) · \(chargerText)
        Temperatura: \(thermalText)
        Câmera: \(cameraText)
        Último alerta: \(lastAlert)
        """
    }

    // MARK: - Registro

    func addLog(_ text: String) {
        log.append(LogEntry(date: Date(), text: text))
        if log.count > 300 { log.removeFirst(log.count - 300) }
        print("[Vigia] \(text)")
    }
}
