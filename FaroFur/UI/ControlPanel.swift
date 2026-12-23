import SwiftUI

struct ControlPanel: View {
    @ObservedObject var session: SessionController
    @ObservedObject var login: LoginController
    let updates: SparkleUpdates?
    let retry: () -> Void
    let dismiss: () -> Void
    let quit: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var editing: EditorPurpose?
    @State private var updateState: UpdatePanelState = .idle
    @AccessibilityFocusState private var headingFocused: Bool

    private enum EditorPurpose: Equatable { case chooseDuration, turnOn }

    private enum UpdatePanelState: Equatable {
        case idle, checking, upToDate, failed
        case available(tagName: String, releaseURL: URL?)

        var isChecking: Bool { self == .checking }
    }

    // Official public repository.
    private static let repositoryURL = URL(string: "https://github.com/furthurr/FaroFur")!
    private static let installedVersion = InstalledVersion(info: Bundle.main.infoDictionary ?? [:])
    private let panelWidth: CGFloat = 348
    private let spacing: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            header
            Divider()
            mainControl
            if session.hasLid {
                closedLidControl
            }
            durationControl
            if let editing {
                WallTimeEditor(session: session, enableIfOff: editing == .turnOn) {
                    self.editing = nil
                    headingFocused = true
                }
            }
            Divider()
            powerAndLoginControls
            Divider()
            footer
        }
        .padding(16)
        .frame(width: panelWidth)
        .onAppear { headingFocused = true }
        .onExitCommand {
            if editing == nil { dismiss() } else { editing = nil }
        }
    }

    private var header: some View {
        let signal = Signal(session.state)
        return HStack(alignment: .top, spacing: spacing) {
            ZStack {
                Circle().fill(Color(nsColor: signal.color))
                Circle().strokeBorder(.primary.opacity(0.24))
                Image(systemName: signal.symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("FaroFur").font(.headline).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($headingFocused)
                if let version = Self.installedVersion {
                    if let build = version.build {
                        Text("Versión \(version.number) (compilación \(build))")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Versión \(version.number)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                // The hosting view (and thus this timeline) only exists while the popover is open.
                TimelineView(.everyMinute) { _ in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(StatusText.title(session)).fontWeight(.medium)
                        if let detail = StatusText.detail(session) {
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if let advice = session.state.advice {
                    Text(advice).font(.caption).foregroundStyle(.secondary)
                }
                if session.state.canRetry {
                    Button("Reintentar", action: retry).controlSize(.small)
                }
            }
        }
    }

    private var mainControl: some View {
        Toggle("Mantener activa la Mac", isOn: Binding(
            get: { session.request != nil },
            set: { enabled in
                editing = session.setEnabled(enabled) ? nil : .turnOn
            }
        ))
        .toggleStyle(.switch)
        .fontWeight(.medium)
        .accessibilityHint("Evita el reposo por inactividad sin impedir el apagado de pantalla.")
    }

    private var closedLidControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Mantener activa con la tapa cerrada", isOn: Binding(
                get: { session.closedLidRequested }, set: { session.setClosedLid($0) }
            ))
            .toggleStyle(.switch)
            .disabled(session.request == nil)
            .accessibilityHint("Activa primero «Mantener activa la Mac». Solo para esta sesión y con corriente.")
            if let status = session.lidStatus {
                Text(status).font(.caption).fontWeight(.medium)
            }
            Text(session.closedLidRequested
                 ? "Bloquea con ⌃⌘Q antes de cerrar la tapa. Mantén la Mac ventilada y conectada a la corriente."
                 : "Experimental · Solo con corriente y durante esta sesión.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var durationControl: some View {
        VStack(alignment: .leading, spacing: 5) {
            Picker("Duración", selection: Binding(
                get: { session.preferences.duration },
                set: {
                    if $0 == .until { editing = .chooseDuration }
                    else {
                        editing = nil
                        session.chooseDuration($0)
                    }
                }
            )) {
                ForEach(DurationChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            if session.preferences.duration == .until && editing == nil {
                HStack {
                    if let date = session.preparedUntil {
                        Text(StatusText.dateAndZone(date)).font(.caption).foregroundStyle(.secondary)
                    } else if session.request == nil {
                        Text("Confirma una hora al activar.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Elegir hora…") { editing = .chooseDuration }
                        .controlSize(.small)
                }
            }
        }
    }

    private var powerAndLoginControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Solo con corriente", isOn: Binding(
                get: { session.preferences.acOnly }, set: { session.setACOnly($0) }
            ))
            Toggle("Iniciar al abrir sesión", isOn: Binding(
                get: { login.status.requested }, set: { login.setEnabled($0) }
            ))
            .disabled(!login.status.canChange)
            .accessibilityHint("Abre FaroFur sin activar la prevención de reposo.")
            if let guidance = login.status.guidance {
                Text(guidance).font(.caption).foregroundStyle(.secondary)
            }
            if let error = login.operationError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Permitir reposo con batería baja", isOn: Binding(
                get: { session.preferences.protectBattery }, set: { session.setProtectBattery($0) }
            ))
            .accessibilityHint("Pausa al 20 %. Se reanuda con corriente o al 25 % de batería.")
            if session.power.battery == .absent {
                Text("No aplica: esta Mac no informa de batería interna.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Acerca de FaroFur ↗") { openURL(Self.repositoryURL) }
                .accessibilityHint("Abre el repositorio de FaroFur en el navegador.")
            if let updates {
                InstallUpdatesButton(updates: updates, dismiss: dismiss)
            } else {
                Button("Buscar actualizaciones", action: checkForUpdates)
                    .disabled(updateState.isChecking)
                    .accessibilityHint("Consulta GitHub solo al pulsar para saber si hay una versión nueva.")
                updateStatus
            }
            Button("Cerrar FaroFur", action: quit)
                .keyboardShortcut("q", modifiers: .command)
        }
        .buttonStyle(.link)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updateState {
        case .idle:
            EmptyView()
        case .checking:
            Text("Buscando actualizaciones…")
                .font(.caption).foregroundStyle(.secondary)
        case .upToDate:
            Text("FaroFur está actualizado")
                .font(.caption).foregroundStyle(.secondary)
        case .available(let tagName, let releaseURL):
            HStack(spacing: 8) {
                Text("Hay una versión nueva: \(tagName)")
                    .font(.caption).foregroundStyle(.secondary)
                if let releaseURL {
                    Button("Ver la release ↗") { openURL(releaseURL) }
                        .accessibilityHint("Abre la release en el navegador.")
                }
            }
        case .failed:
            Text("No se pudo comprobar si hay actualizaciones. Revisa tu conexión e inténtalo de nuevo.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func checkForUpdates() {
        Task { @MainActor in
            updateState = .checking
            // The installed version comes from the bundle, never hardcoded.
            guard let version = Self.installedVersion else {
                updateState = .failed
                return
            }
            let outcome = await UpdateChecker().check(currentVersion: version.number)
            switch outcome {
            case .upToDate:
                updateState = .upToDate
            case .updateAvailable(let tagName, let releaseURL):
                updateState = .available(tagName: tagName, releaseURL: releaseURL)
            case .failed:
                updateState = .failed
            }
        }
    }
}

private struct InstallUpdatesButton: View {
    @ObservedObject var updates: SparkleUpdates
    let dismiss: () -> Void

    var body: some View {
        Button("Buscar actualizaciones") {
            dismiss()
            updates.checkForUpdates()
        }
        .disabled(!updates.canCheckForUpdates)
        .accessibilityHint("Busca una versión nueva y te permite instalarla desde FaroFur.")
    }
}

private struct WallTimeEditor: View {
    @ObservedObject var session: SessionController
    let enableIfOff: Bool
    let done: () -> Void

    @State private var hour: Int
    @State private var minute: Int
    @State private var occurrence: RepeatedTime
    @State private var stale = false
    @FocusState private var hourFocused: Bool

    init(session: SessionController, enableIfOff: Bool, done: @escaping () -> Void) {
        self.session = session
        self.enableIfOff = enableIfOff
        self.done = done
        _hour = State(initialValue: session.preferences.time.hour)
        _minute = State(initialValue: session.preferences.time.minute)
        _occurrence = State(initialValue: session.preferences.repeatedTime)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Hora", selection: $hour) {
                    ForEach(0..<24) { value in Text(twoDigits(value)).tag(value) }
                }.focused($hourFocused)
                Picker("Minuto", selection: $minute) {
                    ForEach(0..<60) { value in Text(twoDigits(value)).tag(value) }
                }
            }
            .onAppear { hourFocused = true }
            TimelineView(.everyMinute) { _ in
                if let time = CivilTime(hour: hour, minute: minute) {
                    preview(time, calendar: WallTimeResolver.localCalendar)
                }
            }
            .id(session.civilRevision)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func preview(_ time: CivilTime, calendar: Calendar) -> some View {
        switch WallTimeResolver.resolve(time, after: session.now, calendar: calendar) {
        case .nonexistent:
            Text("Esta hora no existe por el cambio de horario. Elige otra.")
                .font(.caption)
            Button("Cancelar", action: done)
        case .available(let options):
            if let option = options.first(where: { $0.occurrence == occurrence }) ?? options.first {
                if options.count > 1 {
                    Picker("Hora repetida", selection: $occurrence) {
                        ForEach(options) { choice in
                            Text("\(choice.occurrence == .first ? "Primera" : "Segunda") · "
                                 + StatusText.dateAndZone(choice.date, zone: calendar.timeZone))
                                .tag(choice.occurrence)
                        }
                    }
                }
                let day = calendar.isDate(option.date, inSameDayAs: session.now) ? "Hoy" : "Mañana"
                Text("\(day) · \(StatusText.dateAndZone(option.date, zone: calendar.timeZone))")
                    .font(.caption)
                if stale { Text("La fecha cambió. Revisa la nueva hora antes de confirmar.").font(.caption) }
                HStack {
                    Button("Cancelar", action: done)
                    Spacer()
                    Button("Confirmar") {
                        guard calendar.timeZone == WallTimeResolver.localCalendar.timeZone,
                              session.confirmUntil(option, time: time, calendar: calendar, enableIfOff: enableIfOff)
                        else {
                            stale = true
                            session.civilTimeChanged()
                            return
                        }
                        done()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func twoDigits(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
}
