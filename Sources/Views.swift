import AVFoundation
import SwiftUI
import UIKit

@main
struct VigiaApp: App {
    @StateObject private var monitor = Monitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(monitor)
                .onAppear { monitor.start() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { monitor.resume() }
        }
    }
}

// MARK: - Tela principal

struct ContentView: View {
    @EnvironmentObject var monitor: Monitor
    @State private var showSettings = false

    var body: some View {
        ZStack {
            NavigationStack {
                List {
                    Section {
                        CameraPreview(session: monitor.camera.session)
                            .frame(height: 240)
                            .listRowInsets(EdgeInsets())
                    }

                    Section("Vigilância") {
                        Picker("Modo", selection: Binding(
                            get: { monitor.mode },
                            set: { monitor.setMode($0) }
                        )) {
                            ForEach(ArmMode.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        InfoRow(title: "Estado", value: monitor.armedNow ? "ARMADO" : "Desarmado",
                                highlight: monitor.armedNow)
                        InfoRow(title: "Pessoa na imagem", value: monitor.personVisible ? "Sim" : "Não",
                                highlight: monitor.personVisible)
                        InfoRow(title: "Luz da cena", value: "\(Int(monitor.sceneLight * 100))%")
                        InfoRow(title: "Câmera", value: monitor.cameraText)
                        InfoRow(title: "Último alerta", value: monitor.lastAlertAt.map { vigiaTime($0) } ?? "—")
                    }

                    Section("Energia") {
                        InfoRow(title: "Bateria", value: monitor.batteryText)
                        InfoRow(title: "Carregador", value: monitor.chargerText,
                                highlight: monitor.chargerText == "DESCONECTADO")
                        InfoRow(title: "Temperatura", value: monitor.thermalText,
                                highlight: monitor.thermalText == "QUENTE" || monitor.thermalText == "CRÍTICO")
                    }

                    Section("Conexões") {
                        InfoRow(title: "Heartbeat", value: monitor.heartbeatText)
                        InfoRow(title: "Telegram", value: monitor.telegramText)
                    }

                    Section("Testes") {
                        Button("Fazer ligação de teste") { monitor.testCall() }
                        Button("Testar a IA com a imagem atual") { monitor.testAI() }
                        Button("Enviar foto de teste ao Telegram") { monitor.testTelegram() }
                    }

                    Section("Registro") {
                        ForEach(monitor.log.reversed()) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(vigiaTime(entry.date)).font(.caption2).foregroundColor(.secondary)
                                Text(entry.text).font(.footnote)
                            }
                        }
                    }
                }
                .navigationTitle("Vigia")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Escurecer") { monitor.dimmed = true }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView(config: monitor.config) { monitor.updateConfig($0) }
                }
            }

            if monitor.dimmed {
                Color.black
                    .ignoresSafeArea()
                    .overlay(
                        Text("Vigia ativo · toque para acender")
                            .font(.caption)
                            .foregroundColor(Color.white.opacity(0.25))
                    )
                    .onTapGesture { monitor.dimmed = false }
            }
        }
    }
}

struct InfoRow: View {
    let title: String
    let value: String
    var highlight = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(highlight ? .red : .secondary)
                .fontWeight(highlight ? .bold : .regular)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Prévia da câmera

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer {
        // swiftlint:disable:next force_cast
        layer as! AVCaptureVideoPreviewLayer
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

// MARK: - Configurações

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cfg: AppConfig
    @State private var alertText: String?
    private let onSave: (AppConfig) -> Void

    init(config: AppConfig, onSave: @escaping (AppConfig) -> Void) {
        _cfg = State(initialValue: config)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Colar configuração (JSON)") { pasteJSON() }
                } footer: {
                    Text("Monte o JSON no computador (veja config-exemplo.json), mande para o iPhone, copie e toque aqui. Depois toque em Salvar.")
                }

                Section("Geral") {
                    plainField("Nome do local (ex.: estoque)", $cfg.cameraName)
                }

                Section("Ligação — Twilio") {
                    plainField("Account SID", $cfg.twilioAccountSid)
                    plainField("API Key SID (opcional)", $cfg.twilioApiKeySid)
                    SecureField("API Key Secret ou Auth Token", text: $cfg.twilioSecret)
                    plainField("Número Twilio (de), ex.: +1…", $cfg.twilioFromNumber, keyboard: .phonePad)
                    plainField("Seu celular (para), ex.: +55…", $cfg.alertPhoneNumber, keyboard: .phonePad)
                    plainField("Voz", $cfg.callVoice)
                    Stepper("Tentativas extras: \(cfg.callRetries)", value: $cfg.callRetries, in: 0...5)
                }

                Section("IA — Claude") {
                    Toggle("Confirmar com IA antes de ligar", isOn: $cfg.useAIConfirmation)
                    SecureField("Chave da API Anthropic", text: $cfg.anthropicApiKey)
                    plainField("Modelo", $cfg.anthropicModel)
                }

                Section("Telegram (fotos e comandos)") {
                    SecureField("Token do bot", text: $cfg.telegramBotToken)
                    plainField("Chat ID", $cfg.telegramChatId, keyboard: .numbersAndPunctuation)
                }

                Section("Heartbeat — healthchecks.io") {
                    plainField("URL de ping", $cfg.healthcheckURL, keyboard: .URL)
                    Stepper("Ping a cada \(cfg.heartbeatMinutes) min", value: $cfg.heartbeatMinutes, in: 1...30)
                }

                Section("Vigilância") {
                    Stepper("No modo Horário, arma às \(cfg.armStartHour)h", value: $cfg.armStartHour, in: 0...23)
                    Stepper("… e desarma às \(cfg.armEndHour)h", value: $cfg.armEndHour, in: 0...23)
                    VStack(alignment: .leading) {
                        Text("Confiança mínima do detector: \(Int(cfg.minConfidence * 100))%")
                        Slider(value: $cfg.minConfidence, in: 0.2...0.95)
                    }
                    Stepper("Leituras seguidas: \(cfg.consecutiveHits)", value: $cfg.consecutiveHits, in: 1...10)
                    Stepper("Intervalo entre alertas: \(cfg.cooldownMinutes) min", value: $cfg.cooldownMinutes, in: 1...120)
                    Stepper("Aviso de escuro abaixo de \(cfg.darkThresholdPercent)%", value: $cfg.darkThresholdPercent, in: 0...50)
                }

                Section("Energia") {
                    Stepper("Ligar após \(cfg.unpluggedGraceSeconds)s sem carregar",
                            value: $cfg.unpluggedGraceSeconds, in: 10...600, step: 10)
                    Stepper("Ligar de novo com bateria ≤ \(cfg.lowBatteryPercent)%",
                            value: $cfg.lowBatteryPercent, in: 5...90, step: 5)
                }
            }
            .navigationTitle("Configurações")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        onSave(cfg)
                        dismiss()
                    }
                }
            }
            .alert(alertText ?? "", isPresented: Binding(
                get: { alertText != nil },
                set: { if !$0 { alertText = nil } }
            )) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func plainField(_ title: String, _ text: Binding<String>,
                            keyboard: UIKeyboardType = .default) -> some View {
        TextField(title, text: text)
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    private func pasteJSON() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            alertText = "A área de transferência está vazia."
            return
        }
        do {
            cfg = try AppConfig.merging(json: Data(text.utf8), into: cfg)
            alertText = "Configuração carregada. Confira e toque em Salvar."
        } catch {
            alertText = "Não consegui ler o JSON: \(error.localizedDescription)"
        }
    }
}
