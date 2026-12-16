import SwiftUI

struct ClaudeCodeExpandedView: View {
    @ObservedObject var claude: ClaudeCodeMonitorService
    @ObservedObject var coordinator: IslandCoordinator
    @ObservedObject var settings: SettingsStore

    private let accent = IslandTab.claudeCode.accentColor
    private let emerald = Color(red: 0.22, green: 0.90, blue: 0.52)
    private let coral = Color(red: 1.0, green: 0.42, blue: 0.40)
    private let amber = Color(red: 1.0, green: 0.74, blue: 0.24)
    private let aqua = Color(red: 0.26, green: 0.88, blue: 0.80)
    private let waterBlue = Color(red: 0.30, green: 0.78, blue: 1.0)
    private let lavender = Color(red: 0.68, green: 0.58, blue: 1.0)

    private var buttonBg: Color {
        settings.resolvedButtonColor(fallback: accent)
    }

    private var buttonFg: Color {
        settings.resolvedButtonForeground(fallback: .white)
    }

    private var barTint: Color {
        settings.resolvedSliderColor(fallback: emerald)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            topBar

            if let notice = claude.hookInstallNotice {
                infoBanner(text: notice, tint: emerald, icon: "checkmark.circle.fill")
            } else if case .portBusyBySpyWater(let port) = claude.serverStatus {
                spyWaterPortBanner(port: port)
            } else if !claude.hooksConfigured {
                setupHooksBanner
            } else if !claude.agyHooksConfigured {
                setupAgyHooksBanner
            }

            Group {
                switch claude.activeSubtab {
                case .live:
                    liveSessionsTab
                case .recent:
                    recentSessionsTab
                case .usage:
                    usageAnalyticsTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 8) {
            connectionIndicator

            HStack(spacing: 2) {
                ForEach(AgentSourceFilter.allCases) { item in
                    let isSelected = claude.sourceFilter == item
                    let dotColor: Color? = {
                        switch item {
                        case .all: return nil
                        case .claude: return AgentSessionSource.claudeCode.color
                        case .antigravity: return AgentSessionSource.antigravity.color
                        }
                    }()

                    Button {
                        withAnimation(settings.sizeSpring) {
                            claude.sourceFilter = item
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if let dotColor {
                                Circle()
                                    .fill(dotColor)
                                    .frame(width: 5, height: 5)
                            }
                            Text(item.rawValue)
                                .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                        }
                        .foregroundStyle(isSelected ? .white : Color.white.opacity(0.56))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(isSelected ? Color.white.opacity(0.13) : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.white.opacity(0.06), in: Capsule())

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                ForEach(ClaudeMonitorSubtab.allCases) { tab in
                    let isSelected = claude.activeSubtab == tab
                    Button {
                        withAnimation(settings.sizeSpring) {
                            claude.activeSubtab = tab
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(tab.title)
                                .font(.system(size: 10, weight: .bold))
                            if tab == .live && claude.liveSessionCount > 0 {
                                Text("\(claude.liveSessionCount)")
                                    .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(isSelected ? buttonFg : (claude.urgentCount > 0 ? coral : emerald))
                            }
                        }
                        .foregroundStyle(isSelected ? buttonFg : Color.white.opacity(0.64))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(isSelected ? buttonBg : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.white.opacity(0.06), in: Capsule())
        }
    }

    @ViewBuilder
    private var connectionIndicator: some View {
        switch claude.serverStatus {
        case .listening(let port):
            Circle()
                .fill(emerald)
                .frame(width: 6, height: 6)
                .padding(4)
                .help("Escutando eventos locais na porta :\(port)")

        case .portBusyBySpyWater(let port):
            Button {
                claude.takeOverPortFromSpyWater()
            } label: {
                HStack(spacing: 4) {
                    Circle()
                        .fill(amber)
                        .frame(width: 5.5, height: 5.5)
                    Text("Assumir")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(amber)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(amber.opacity(0.15), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Porta :\(port) ocupada pelo SpyWater. Clique para assumir.")

        case .starting:
            Circle()
                .fill(Color.white.opacity(0.45))
                .frame(width: 6, height: 6)
                .padding(4)
                .help("Iniciando servidor local…")

        case .failed(let err):
            Button {
                claude.retryBindServer()
            } label: {
                HStack(spacing: 4) {
                    Circle()
                        .fill(coral)
                        .frame(width: 5.5, height: 5.5)
                    Text("Reconectar")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(coral)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(coral.opacity(0.15), in: Capsule())
            }
            .buttonStyle(.plain)
            .help(err)
        }
    }

    // MARK: - Banners

    private func infoBanner(text: String, tint: Color, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func spyWaterPortBanner(port: UInt16) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(amber)
            Text("SpyWater está usando a porta :\(port)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                claude.takeOverPortFromSpyWater()
            } label: {
                Text("Assumir")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(amber, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var setupHooksBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "terminal.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(accent)
            Text("Ative os hooks do Claude Code para ver sessões em tempo real")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                claude.installStandaloneHooks()
            } label: {
                Text("Ativar Claude")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(buttonFg)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(buttonBg, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var setupAgyHooksBanner: some View {
        let gemColor = AgentSessionSource.antigravity.color
        return HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(gemColor)
            Text("Ative os hooks do Gemini / Antigravity para alertas ao vivo")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button {
                claude.installAgyHooks()
            } label: {
                Text("Ativar Gemini")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(gemColor, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(gemColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Subtab 1: Ao vivo

    private var liveSessionsTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                let visiblePending = claude.pending.filter { claude.sourceFilter.matches($0.source) }
                let assistanceList = claude.assistanceSessions
                let workingList = claude.workingSessions
                let finishedList = claude.finishedSessions

                if visiblePending.isEmpty && assistanceList.isEmpty && workingList.isEmpty && finishedList.isEmpty {
                    emptyLiveState
                } else {
                    if !visiblePending.isEmpty || !assistanceList.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            sectionHeader(
                                title: "Precisa de você",
                                count: visiblePending.count + assistanceList.count,
                                tint: coral
                            )

                            ForEach(visiblePending) { req in
                                pendingRequestCard(req)
                            }

                            ForEach(assistanceList) { session in
                                sessionRow(session)
                            }
                        }
                    }

                    if !workingList.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            sectionHeader(
                                title: "Em andamento",
                                count: workingList.count,
                                tint: emerald
                            )

                            ForEach(workingList) { session in
                                sessionRow(session)
                            }
                        }
                    }

                    if !finishedList.isEmpty || (claude.hideInactiveSessions && claude.hiddenInactiveCount > 0) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                sectionHeader(
                                    title: "Concluídas",
                                    count: finishedList.count,
                                    tint: aqua
                                )

                                Spacer()

                                if claude.hiddenInactiveCount > 0 {
                                    Button {
                                        withAnimation(settings.sizeSpring) {
                                            claude.hideInactiveSessions.toggle()
                                        }
                                    } label: {
                                        Text(claude.hideInactiveSessions ? "Mostrar (\(claude.hiddenInactiveCount))" : "Ocultar inativas")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(claude.hideInactiveSessions ? aqua : Color.white.opacity(0.55))
                                    }
                                    .buttonStyle(.plain)
                                }

                                if !finishedList.isEmpty {
                                    Button {
                                        withAnimation(settings.sizeSpring) {
                                            claude.dismissInactiveSessions()
                                        }
                                    } label: {
                                        Text("Limpar")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.55))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            ForEach(finishedList) { session in
                                sessionRow(session)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func sectionHeader(title: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)

            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.88))

            Text("\(count)")
                .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(tint.opacity(0.14), in: Capsule())
        }
        .padding(.top, 2)
    }

    private var emptyLiveState: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 36, height: 36)
                Image(systemName: claude.sourceFilter == .antigravity ? "sparkles" : "terminal.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(claude.sourceFilter == .antigravity ? AgentSessionSource.antigravity.color : accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(claude.hideInactiveSessions && claude.hiddenInactiveCount > 0
                     ? "Sessões inativas ocultadas (\(claude.hiddenInactiveCount))"
                     : "Nenhum agente ativo agora")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                Text("Quando o Claude Code ou Gemini estiverem rodando, o progresso aparece aqui.")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            if claude.hideInactiveSessions && claude.hiddenInactiveCount > 0 {
                Button {
                    withAnimation(settings.sizeSpring) {
                        claude.hideInactiveSessions = false
                    }
                } label: {
                    Text("Mostrar")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(aqua, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    withAnimation(settings.sizeSpring) {
                        claude.activeSubtab = .recent
                    }
                } label: {
                    Text("Ver recentes")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 0.75)
        )
    }

    private func sessionRow(_ session: ClaudeSession) -> some View {
        let state = claude.effectiveState(for: session)
        let cat = claude.category(for: session)
        let isUrgent = (state == .needsYou || state == .error)
        let canDismiss = (cat != .working)

        let borderColor: Color = {
            if cat == .needsAssistance { return state.color.opacity(0.45) }
            if cat == .working { return emerald.opacity(0.24) }
            return Color.white.opacity(0.07)
        }()

        return HStack(spacing: 10) {
            ZStack {
                switch cat {
                case .working:
                    AgentCalmWorkingRing(color: emerald)
                case .needsAssistance:
                    AgentCalmPulseDot(color: state.color, urgent: isUrgent)
                case .finished:
                    if state == .yourTurn {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(aqua)
                    } else {
                        Circle()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: 6, height: 6)
                    }
                }
            }
            .frame(width: 14, height: 14)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(session.projectName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(cat == .finished && state != .yourTurn ? Color.white.opacity(0.74) : .white)
                        .lineLimit(1)

                    Text(session.source.label)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(session.source.color)

                    if let model = session.model {
                        Text("· \(model)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.48))
                            .lineLimit(1)
                    }

                    if session.subagentsRunning > 0 {
                        Text("+\(session.subagentsRunning)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(aqua)
                    }

                    if cat == .needsAssistance {
                        Text(state.label)
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(state.color)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(state.color.opacity(0.14), in: Capsule())
                    }
                }

                Text(sessionPrimaryLine(session, state: state))
                    .font(.system(
                        size: 10.5,
                        weight: .regular,
                        design: session.activity.hasPrefix("$ ") ? .monospaced : .default
                    ))
                    .foregroundStyle(Color.white.opacity(cat == .finished && state != .yourTurn ? 0.48 : 0.68))
                    .lineLimit(1)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 5) {
                        if let tok = session.sessionTokens, tok > 0 {
                            let billable = session.sessionBillableTokens ?? tok
                            Text("\(ClaudeFormatting.formatTokens(tok)) tok")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(cat == .working ? session.source.color : Color.white.opacity(0.78))
                                .contentTransition(.numericText())
                                .help("Tokens gastos nesta sessão: \(ClaudeFormatting.formatTokens(tok)) (\(ClaudeFormatting.formatTokens(billable)) novos)")
                        }
                        if let pct = session.contextPct {
                            let ctxHelp: String = {
                                if let ctxTok = session.contextTokens, let win = session.contextWindow {
                                    return "Janela de contexto: \(Int(pct.rounded()))% preenchida (\(ClaudeFormatting.formatTokens(ctxTok)) / \(ClaudeFormatting.formatTokens(win)))"
                                }
                                return "Janela de contexto: \(Int(pct.rounded()))% preenchida"
                            }()
                            Text("\(Int(pct.rounded()))% ctx")
                                .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(contextColor(pct: pct))
                                .help(ctxHelp)
                        }
                    }

                    HStack(spacing: 4) {
                        if let cost = session.costUSD, cost > 0 {
                            Text(ClaudeFormatting.formatCost(cost))
                                .font(.system(size: 8.5, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.46))
                            Text("·")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color.white.opacity(0.32))
                        }
                        Text(ClaudeFormatting.formatRelativeTime(session.lastEventAt, now: claude.now))
                            .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.42))
                    }
                }

                Button {
                    claude.focusTerminal(for: session.id)
                } label: {
                    Image(systemName: session.source == .antigravity ? "sparkles" : "terminal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(session.source == .antigravity ? session.source.color : .white.opacity(0.82))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(session.source == .antigravity ? "Focar Antigravity" : "Focar terminal")

                Button {
                    claude.openInFinder(cwd: session.cwd)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Abrir pasta no Finder (\(session.cwd))")

                if canDismiss {
                    Button {
                        withAnimation(settings.sizeSpring) {
                            claude.dismissSession(id: session.id)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(width: 20, height: 20)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Remover da lista")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(borderColor, lineWidth: cat == .needsAssistance ? 1.0 : 0.75)
        )
    }

    private func sessionPrimaryLine(_ session: ClaudeSession, state: ClaudeSessionState) -> String {
        if state == .yourTurn, let summary = session.lastAssistantMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
            return summary.replacingOccurrences(of: "\n", with: " ")
        }
        if !session.activity.isEmpty && session.activity != "Sessão ativa" {
            if let prompt = session.lastPrompt, state == .idle {
                return prompt.replacingOccurrences(of: "\n", with: " ")
            }
            return session.activity
        }
        return session.displayTitle
    }

    private func contextColor(pct: Double) -> Color {
        if pct >= 85 { return coral }
        if pct >= 60 { return amber }
        return Color.white.opacity(0.58)
    }

    // MARK: - Pending Request Card (Permission / Question / Plan)

    @ViewBuilder
    private func pendingRequestCard(_ req: ClaudePendingRequest) -> some View {
        let projectName = claude.sessions[req.sessionId]?.projectName ?? req.source.label
        let tint: Color = req.kind == .question ? amber : coral

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: req.kind == .question ? "questionmark.circle.fill" : (req.kind == .plan ? "doc.text.magnifyingglass" : "hand.raised.fill"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)

                Text(projectName)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(req.source.label)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(req.source.color)

                Text("• \(req.kind.displayLabel)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)

                if req.kind == .permission {
                    Text(req.toolName)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(tint.opacity(0.16), in: Capsule())
                }

                Spacer()

                Text("\(max(0, Int(claude.now.timeIntervalSince(req.createdAt))))s")
                    .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.50))
            }

            if req.kind == .question {
                questionRequestBody(req)
            } else {
                permissionOrPlanBody(req, tint: tint)
            }
        }
        .padding(10)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(tint.opacity(0.45), lineWidth: 1.0)
        )
    }

    @ViewBuilder
    private func permissionOrPlanBody(_ req: ClaudePendingRequest, tint: Color) -> some View {
        let summaryText = pendingDetailPreview(req)
        Text(summaryText)
            .font(.system(size: 10, weight: .medium, design: req.toolName == "Bash" || req.toolName == "run_command" ? .monospaced : .default))
            .foregroundStyle(Color.white.opacity(0.88))
            .lineLimit(req.kind == .plan ? 4 : 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(7)
            .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

        if claude.expandedDenyRequestId == req.id {
            HStack(spacing: 6) {
                TextField("Motivo / instrução…", text: $claude.denyReasonDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .onSubmit {
                        claude.deny(req, message: claude.denyReasonDraft)
                    }

                Button {
                    claude.deny(req, message: claude.denyReasonDraft)
                } label: {
                    Text("Enviar")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(coral, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    claude.expandedDenyRequestId = nil
                    claude.denyReasonDraft = ""
                } label: {
                    Text("Cancelar")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }
        }

        HStack(spacing: 6) {
            Button {
                claude.allow(req)
            } label: {
                Text(req.kind == .plan ? "Aprovar plano" : "Permitir")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(red: 0.03, green: 0.14, blue: 0.06))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(emerald, in: Capsule())
            }
            .buttonStyle(.plain)

            if let suggestion = req.suggestions.first {
                Button {
                    claude.allowAlways(req, suggestion: suggestion)
                } label: {
                    Text("Sempre")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(Color.white.opacity(0.11), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Permitir sempre esta ferramenta nesta sessão")
            }

            Button {
                claude.deny(req)
            } label: {
                Text("Negar")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(coral)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(coral.opacity(0.18), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                if claude.expandedDenyRequestId == req.id {
                    claude.expandedDenyRequestId = nil
                } else {
                    claude.denyReasonDraft = ""
                    claude.expandedDenyRequestId = req.id
                }
            } label: {
                Text("Instrução…")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4.5)
                    .background(Color.white.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                claude.release(req)
                claude.focusTerminal(for: req.sessionId)
            } label: {
                Text(req.source == .antigravity ? "Antigravity" : "Terminal")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.65))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func questionRequestBody(_ req: ClaudePendingRequest) -> some View {
        let questions = (req.toolInput["questions"] as? [[String: Any]]) ?? []
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(questions.enumerated()), id: \.offset) { idx, q in
                let qText = (q["question"] as? String) ?? "Pergunta \(idx + 1)"
                let parsedOpts: [String] = {
                    if let dictOpts = q["options"] as? [[String: Any]] {
                        return dictOpts.compactMap { $0["label"] as? String }.filter { !$0.isEmpty }
                    }
                    if let strOpts = q["options"] as? [String] {
                        return strOpts.filter { !$0.isEmpty }
                    }
                    return []
                }()
                let isMulti = (q["multiSelect"] as? Bool) ?? (q["is_multi_select"] as? Bool) ?? false

                VStack(alignment: .leading, spacing: 4) {
                    Text(qText)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)

                    ForEach(Array(parsedOpts.enumerated()), id: \.offset) { _, label in
                        let isSelected: Bool = isMulti
                            ? claude.selectedMultiOptions(requestId: req.id, index: idx).contains(label)
                            : (claude.selectedSingleOption(requestId: req.id, index: idx) == label)

                        Button {
                            claude.selectQuestionOption(requestId: req.id, index: idx, label: label, isMulti: isMulti)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: isMulti
                                      ? (isSelected ? "checkmark.square.fill" : "square")
                                      : (isSelected ? "largecircle.fill.circle" : "circle"))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(isSelected ? aqua : Color.white.opacity(0.55))
                                Text(label)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)
                            .background(isSelected ? aqua.opacity(0.16) : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    TextField(
                        "Outro (opcional)…",
                        text: claude.bindingForQuestionOther(requestId: req.id, index: idx, isMulti: isMulti)
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }

            HStack {
                Button {
                    claude.submitQuestions(for: req)
                } label: {
                    Text("Enviar resposta")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            claude.canSubmitQuestions(for: req) ? amber : Color.white.opacity(0.20),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(!claude.canSubmitQuestions(for: req))

                Spacer()

                Button {
                    claude.release(req)
                    claude.focusTerminal(for: req.sessionId)
                } label: {
                    Text(req.source == .antigravity ? "Responder no Antigravity" : "Responder no terminal")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pendingDetailPreview(_ req: ClaudePendingRequest) -> String {
        switch req.toolName {
        case "Bash":
            return (req.toolInput["command"] as? String) ?? ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput)
        case "run_command":
            return (req.toolInput["CommandLine"] as? String) ?? ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput)
        case "Edit", "MultiEdit", "Write":
            let path = (req.toolInput["file_path"] as? String) ?? ""
            return path.isEmpty ? ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput) : "\(req.toolName): \(path)"
        case "edit_file", "replace_file_content", "multi_replace_file_content", "write_file", "write_to_file":
            let path = (req.toolInput["Path"] as? String) ?? (req.toolInput["TargetFile"] as? String) ?? ""
            return path.isEmpty ? ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput) : "\(req.toolName): \(path)"
        case "ask_permission":
            let action = (req.toolInput["Action"] as? String) ?? ""
            let target = (req.toolInput["Target"] as? String) ?? ""
            let msg = [action, target].filter { !$0.isEmpty }.joined(separator: " ")
            return msg.isEmpty ? ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput) : msg
        case "ExitPlanMode":
            return (req.toolInput["plan"] as? String) ?? "Plano pronto para revisão"
        default:
            return ClaudeCodeMonitorService.describeTool(req.toolName, input: req.toolInput)
        }
    }

    // MARK: - Subtab 2: Recentes

    private var recentSessionsTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Últimos 7 dias")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                    Spacer()
                    Button {
                        claude.refreshRecent()
                    } label: {
                        Label("Atualizar", systemImage: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                }

                let recentList = claude.filteredRecent
                if recentList.isEmpty {
                    Text("Nenhuma sessão recente nos últimos 7 dias.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    ForEach(recentList) { item in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(item.source.color)
                                .frame(width: 6, height: 6)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(item.projectName)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    Text(item.source.label)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(item.source.color)

                                    if let model = item.model {
                                        Text("· \(model)")
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.48))
                                            .lineLimit(1)
                                    }

                                    if let cost = item.costUSD, cost > 0 {
                                        Text("· \(ClaudeFormatting.formatCost(cost))")
                                            .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                                            .foregroundStyle(Color.white.opacity(0.48))
                                    }
                                }

                                Text(item.displayTitle)
                                    .font(.system(size: 10, weight: .regular))
                                    .foregroundStyle(Color.white.opacity(0.64))
                                    .lineLimit(1)
                            }
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                            Text(ClaudeFormatting.formatRelativeTime(item.lastActivityAt, now: claude.now))
                                .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.42))

                            if item.source == .antigravity {
                                Button {
                                    claude.focusAntigravity()
                                } label: {
                                    Text("Abrir")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(AgentSessionSource.antigravity.color, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    claude.resumeRecent(item)
                                } label: {
                                    Text("Retomar")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(buttonFg)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(buttonBg, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                claude.openInFinder(cwd: item.cwd)
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.68))
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.06), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Abrir pasta no Finder (\(item.cwd))")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.white.opacity(0.06), lineWidth: 0.75)
                        )
                    }
                }
            }
            .padding(.bottom, 6)
        }
    }

    // MARK: - Subtab 3: Uso & Impacto

    private var usageAnalyticsTab: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 10) {
                usageControlsStrip

                if let usage = claude.localUsage {
                    let periodStats = usage.breakdown(for: claude.usagePeriod, filter: claude.sourceFilter)
                    let fiveH = usage.fiveHourBreakdown(filter: claude.sourceFilter)

                    heroKPIRow(periodStats: periodStats, fiveH: fiveH)

                    if claude.sourceFilter != .antigravity {
                        rateLimitsCard
                    }

                    dailyUsageChartCard(usage: usage)

                    let models = usage.topModels(for: claude.sourceFilter, period: claude.usagePeriod)
                    if !models.isEmpty {
                        topModelsStrip(models)
                    }

                    environmentalImpactSection(periodStats: periodStats)
                } else {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.65)
                        Text("Lendo histórico local de Claude e Gemini…")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.65))
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(.bottom, 10)
        }
        .onAppear {
            claude.refreshLocalUsage(force: true)
        }
    }

    private var usageControlsStrip: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(AgentUsagePeriod.allCases) { period in
                    let isSelected = claude.usagePeriod == period
                    Button {
                        withAnimation(settings.sizeSpring) {
                            claude.usagePeriod = period
                            claude.selectedChartDayId = nil
                        }
                    } label: {
                        Text(period.pillTitle)
                            .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? .white : Color.white.opacity(0.56))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(isSelected ? Color.white.opacity(0.14) : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.white.opacity(0.06), in: Capsule())

            Spacer(minLength: 4)

            if claude.isRefreshingUsage {
                Text("Atualizando…")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))
            } else if let usage = claude.localUsage {
                Text("Atualizado \(ClaudeFormatting.formatRelativeTime(usage.updatedAt, now: claude.now))")
                    .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.45))
                    .lineLimit(1)
            }

            Button {
                claude.refreshLocalUsage(force: true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Recalcular uso agora")
        }
    }

    private func heroKPIRow(periodStats: AgentTokenBreakdown, fiveH: AgentTokenBreakdown) -> some View {
        let splitSubtitle: String = {
            if let u = claude.localUsage, claude.sourceFilter == .all {
                let c = u.breakdown(for: claude.usagePeriod, filter: .claude).totalTokens
                let a = u.breakdown(for: claude.usagePeriod, filter: .antigravity).totalTokens
                return "Claude \(ClaudeFormatting.formatTokens(c)) • Gem \(ClaudeFormatting.formatTokens(a))"
            }
            return "\(ClaudeFormatting.formatTokens(periodStats.billableTokens)) novos • \(ClaudeFormatting.formatTokens(periodStats.cacheReadTokens)) cache"
        }()

        let thirdTitle: String
        let thirdValue: String
        let thirdSubtitle: String
        let thirdColor: Color

        if claude.usagePeriod == .allTime, let u = claude.localUsage {
            let days = u.activeDays(for: claude.sourceFilter)
            thirdTitle = "Dias ativos"
            thirdValue = "\(days) \(days == 1 ? "dia" : "dias")"
            if let first = u.firstActivityDate(for: claude.sourceFilter) {
                thirdSubtitle = "desde \(Self.shortMonthYear(first))"
            } else {
                thirdSubtitle = "histórico local"
            }
            thirdColor = emerald
        } else {
            thirdTitle = "Últimas 5h"
            thirdValue = ClaudeFormatting.formatTokens(fiveH.totalTokens)
            if claude.sourceFilter != .antigravity && periodStats.costUSD > 0 {
                thirdSubtitle = "~\(ClaudeFormatting.formatCost(periodStats.costUSD)) em \(claude.usagePeriod.shortLabel)"
            } else {
                thirdSubtitle = "\(fiveH.messages) turnos em 5h"
            }
            thirdColor = emerald
        }

        return HStack(spacing: 7) {
            kpiCard(
                title: "Tokens (\(claude.usagePeriod.shortLabel))",
                value: ClaudeFormatting.formatTokens(periodStats.totalTokens),
                subtitle: splitSubtitle,
                accentColor: claude.sourceFilter == .antigravity ? AgentSessionSource.antigravity.color : accent
            )

            kpiCard(
                title: "Atividade",
                value: "\(ClaudeFormatting.formatCompactCount(periodStats.messages)) turnos",
                subtitle: "\(ClaudeFormatting.formatCompactCount(periodStats.sessions)) \(periodStats.sessions == 1 ? "sessão" : "sessões")",
                accentColor: aqua
            )

            kpiCard(
                title: thirdTitle,
                value: thirdValue,
                subtitle: thirdSubtitle,
                accentColor: thirdColor
            )
        }
    }

    private func kpiCard(title: String, value: String, subtitle: String, accentColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.52))
                .lineLimit(1)

            Text(value)
                .font(.system(size: 14.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.system(size: 8.5, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(accentColor.opacity(0.88))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 0.75)
        )
    }

    private var rateLimitsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let rl = claude.rateLimits,
               rl.fiveHourPct != nil || rl.sevenDayPct != nil || rl.spendLimitPct != nil {
                HStack {
                    Text("Limites do Claude Code")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.65))
                    Spacer()
                    Text(ClaudeFormatting.formatRelativeTime(rl.updatedAt, now: claude.now))
                        .font(.system(size: 8.5, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.42))
                }

                HStack(spacing: 10) {
                    if let pct = rl.fiveHourPct {
                        limitBar(title: "Janela 5h", pct: pct, resetDate: rl.fiveHourReset)
                    }
                    if let pct = rl.sevenDayPct {
                        limitBar(title: "Janela 7d", pct: pct, resetDate: rl.sevenDayReset)
                    }
                    if let pct = rl.spendLimitPct {
                        let extra: String? = {
                            if let u = rl.spendUsedUSD, let l = rl.spendLimitUSD {
                                return "\(ClaudeFormatting.formatCost(u))/\(ClaudeFormatting.formatCost(l))"
                            }
                            return nil
                        }()
                        limitBar(title: "Extra", pct: pct, resetDate: rl.spendLimitReset, subtitle: extra)
                    }
                }
            } else if !claude.statuslineConfigured {
                HStack(spacing: 8) {
                    Image(systemName: "gauge.with.dots.needle.33percent")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(amber)
                    Text("Limites 5h / 7d inativos (statusline desconectado)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        claude.installStandaloneHooks()
                    } label: {
                        Text("Ativar agora")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(amber, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.white.opacity(0.35))
                        .frame(width: 5, height: 5)
                    Text("Aguardando próximo turno no Claude Code para ler os limites 5h e 7d.")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 0.75)
        )
    }

    private func limitBar(title: String, pct: Double, resetDate: Date?, subtitle: String? = nil) -> some View {
        let clamped = max(0, min(100, pct))
        let tint: Color = clamped >= 85 ? coral : (clamped >= 60 ? amber : barTint)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 8.5, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.52))
                }
                Spacer()
                if let resetDate, resetDate > claude.now {
                    Text("zera \(ClaudeFormatting.formatTimeUntil(resetDate, now: claude.now))")
                        .font(.system(size: 8.5, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.46))
                }
                Text("\(Int(clamped.rounded()))%")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(3, geo.size.width * CGFloat(clamped / 100.0)))
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Daily Token Chart (Claude Code Style)

    private func dailyUsageChartCard(usage: ClaudeLocalPlanUsage) -> some View {
        let isAllTime = claude.usagePeriod == .allTime
        let usingMonthly = isAllTime && !usage.monthlyHistory.isEmpty
        let dayCount = claude.usagePeriod == .thirtyDays ? 30 : 14
        let buckets = usingMonthly ? usage.monthlyHistory : Array(usage.dailyHistory.suffix(dayCount))
        let filter = claude.sourceFilter
        let values = buckets.map { $0.tokens(for: filter) }
        let peak = max(values.max() ?? 0, 1)
        let activeSum = values.reduce(0, +)
        let activeBuckets = values.filter { $0 > 0 }.count
        let avg = activeBuckets > 0 ? (activeSum / activeBuckets) : 0
        let streak = usage.currentStreak(for: filter)

        let selectedBucket = claude.selectedChartDayId.flatMap { selId in
            buckets.first(where: { $0.id == selId })
        }

        let headerRightText: String = {
            if let d = selectedBucket {
                let tok = d.tokens(for: filter)
                let msgs = d.messages(for: filter)
                let label = usingMonthly ? Self.shortMonthYear(d.date) : Self.shortDayTitle(d.date)
                return msgs > 0
                    ? "\(label) • \(ClaudeFormatting.formatTokens(tok)) • \(ClaudeFormatting.formatCompactCount(msgs)) turnos"
                    : "\(label) • \(ClaudeFormatting.formatTokens(tok))"
            }
            let unit = usingMonthly ? "mês" : "dia"
            return "Média \(ClaudeFormatting.formatTokens(avg))/\(unit) • Pico \(ClaudeFormatting.formatTokens(values.max() ?? 0))"
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(usingMonthly ? "Uso mensal" : "Uso diário")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)

                Text(usingMonthly ? "All time" : "\(buckets.count)d")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.60))
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Color.white.opacity(0.08), in: Capsule())

                Spacer(minLength: 4)

                Text(headerRightText)
                    .font(.system(size: 9.5, weight: selectedBucket != nil ? .semibold : .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(selectedBucket != nil ? .white.opacity(0.92) : Color.white.opacity(0.55))
                    .lineLimit(1)
            }

            let chartHeight: CGFloat = 86
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    chartGridLine(label: ClaudeFormatting.formatTokens(peak))
                    Spacer()
                    chartGridLine(label: ClaudeFormatting.formatTokens(peak / 2))
                    Spacer()
                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(height: 0.75)
                }
                .frame(height: chartHeight)

                HStack(alignment: .bottom, spacing: buckets.count > 20 ? 3 : 5) {
                    ForEach(buckets) { bucket in
                        let isSelected = claude.selectedChartDayId == bucket.id
                        let isDimmed = (claude.selectedChartDayId != nil && !isSelected)
                        dailyBarColumn(
                            day: bucket,
                            filter: filter,
                            peak: peak,
                            chartHeight: chartHeight,
                            cornerRadius: buckets.count > 20 ? 2.5 : 4,
                            isSelected: isSelected,
                            isDimmed: isDimmed
                        )
                    }
                }
                .padding(.trailing, 26)
                .frame(height: chartHeight, alignment: .bottom)
            }

            // X-axis ticks
            HStack(spacing: 0) {
                ForEach(Array(buckets.enumerated()), id: \.element.id) { idx, bucket in
                    let isLast = (idx == buckets.count - 1)
                    let showLabel = usingMonthly
                        ? shouldShowMonthXAxisLabel(index: idx, total: buckets.count)
                        : shouldShowXAxisLabel(index: idx, total: buckets.count)
                    let tickText = showLabel
                        ? (usingMonthly ? Self.shortMonthAxisLabel(bucket.date) : Self.xAxisLabel(bucket.date, isLast: isLast))
                        : ""
                    Text(tickText)
                        .font(.system(size: 8.5, weight: isLast ? .bold : .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(isLast ? Color.white.opacity(0.82) : Color.white.opacity(0.42))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.trailing, 26)

            // Footer: Legend + Origin / Streak
            HStack(spacing: 10) {
                if filter == .all || filter == .claude {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(AgentSessionSource.claudeCode.color)
                            .frame(width: 7, height: 7)
                        Text("Claude")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.60))
                    }
                }
                if filter == .all || filter == .antigravity {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(AgentSessionSource.antigravity.color)
                            .frame(width: 7, height: 7)
                        Text("Gemini")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.60))
                    }
                }

                Spacer()

                if isAllTime, let first = usage.firstActivityDate(for: filter) {
                    Text("Desde \(Self.shortMonthYear(first))")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.48))
                }

                HStack(spacing: 3) {
                    if streak > 0 {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(amber)
                    }
                    Text("Sequência: \(streak)d")
                        .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(streak > 0 ? Color.white.opacity(0.78) : Color.white.opacity(0.45))
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 0.75)
        )
    }

    private func chartGridLine(label: String) -> some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 0.75)
            Text(label)
                .font(.system(size: 7.5, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.36))
                .frame(width: 24, alignment: .trailing)
        }
    }

    private func dailyBarColumn(
        day: DailyTokenUsage,
        filter: AgentSourceFilter,
        peak: Int,
        chartHeight: CGFloat,
        cornerRadius: CGFloat,
        isSelected: Bool,
        isDimmed: Bool
    ) -> some View {
        let total = day.tokens(for: filter)
        let barTotalHeight: CGFloat = total > 0
            ? max(4, (CGFloat(total) / CGFloat(peak)) * (chartHeight - 4))
            : 2

        let claudePart: CGFloat = {
            switch filter {
            case .claude: return barTotalHeight
            case .antigravity: return 0
            case .all:
                guard total > 0 else { return 0 }
                return barTotalHeight * (CGFloat(day.claudeTokens) / CGFloat(total))
            }
        }()

        let agyPart: CGFloat = {
            switch filter {
            case .claude: return 0
            case .antigravity: return barTotalHeight
            case .all:
                guard total > 0 else { return 0 }
                return max(0, barTotalHeight - claudePart)
            }
        }()

        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            if total == 0 {
                Capsule()
                    .fill(Color.white.opacity(0.11))
                    .frame(height: 2)
            } else {
                VStack(spacing: 0) {
                    if agyPart > 0 {
                        Rectangle()
                            .fill(AgentSessionSource.antigravity.color)
                            .frame(height: agyPart)
                    }
                    if claudePart > 0 {
                        Rectangle()
                            .fill(AgentSessionSource.claudeCode.color)
                            .frame(height: claudePart)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(isSelected ? 0.65 : 0), lineWidth: 1)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: chartHeight)
        .contentShape(Rectangle())
        .opacity(isDimmed ? 0.42 : 1.0)
        .onHover { hovering in
            if hovering {
                claude.selectedChartDayId = day.id
            } else if claude.selectedChartDayId == day.id {
                claude.selectedChartDayId = nil
            }
        }
        .onTapGesture {
            if claude.selectedChartDayId == day.id {
                claude.selectedChartDayId = nil
            } else {
                claude.selectedChartDayId = day.id
            }
        }
    }

    private func shouldShowXAxisLabel(index: Int, total: Int) -> Bool {
        if index == 0 || index == total - 1 { return true }
        if total <= 14 {
            return index % 3 == 0 && (total - 1 - index) >= 2
        } else {
            return index % 6 == 0 && (total - 1 - index) >= 3
        }
    }

    private static func xAxisLabel(_ date: Date, isLast: Bool) -> String {
        if isLast { return "Hoje" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "pt_BR")
        df.dateFormat = "dd"
        return df.string(from: date)
    }

    private func shouldShowMonthXAxisLabel(index: Int, total: Int) -> Bool {
        if total <= 10 { return true }
        if index == 0 || index == total - 1 { return true }
        return index % 2 == 0 && (total - 1 - index) >= 2
    }

    private static func shortMonthAxisLabel(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "pt_BR")
        df.dateFormat = "MMM"
        return df.string(from: date).replacingOccurrences(of: ".", with: "").lowercased()
    }

    private static func shortMonthYear(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "pt_BR")
        df.dateFormat = "MMM yy"
        return df.string(from: date).replacingOccurrences(of: ".", with: "").lowercased()
    }

    private static func shortDayTitle(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Hoje" }
        if Calendar.current.isDateInYesterday(date) { return "Ontem" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "pt_BR")
        df.dateFormat = "dd MMM"
        return df.string(from: date)
    }

    private func topModelsStrip(_ models: [ClaudeModelUsage]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("Modelos:")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.50))

                ForEach(models) { item in
                    HStack(spacing: 4) {
                        Text(item.name)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Text(ClaudeFormatting.formatTokens(item.tokens))
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(item.name.lowercased().contains("gemini") ? AgentSessionSource.antigravity.color : accent)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.06), in: Capsule())
                }
            }
        }
    }

    // MARK: - Environmental & Real-World Equivalents (Scroll down section)

    private func environmentalImpactSection(periodStats: AgentTokenBreakdown) -> some View {
        let impact = AgentEnvironmentalImpact.estimate(from: periodStats)
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Equivalência dos seus tokens")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(claude.usagePeriod.label)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.60))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.07), in: Capsule())
            }

            LazyVGrid(columns: columns, spacing: 8) {
                impactCard(
                    icon: "drop.fill",
                    title: "Água consumida",
                    value: impact.waterValueText,
                    equivalence: impact.waterEquivalenceText,
                    tint: waterBlue
                )

                impactCard(
                    icon: "leaf.fill",
                    title: "Pegada de CO₂",
                    value: impact.co2ValueText,
                    equivalence: impact.co2EquivalenceText,
                    tint: emerald
                )

                impactCard(
                    icon: "bolt.fill",
                    title: "Energia estimada",
                    value: impact.energyValueText,
                    equivalence: impact.energyEquivalenceText,
                    tint: amber
                )

                impactCard(
                    icon: "book.closed.fill",
                    title: "Volume de leitura",
                    value: impact.readingValueText,
                    equivalence: impact.readingEquivalenceText,
                    tint: lavender
                )
            }

            Text("Estimativa média em datacenter (input, output e cache ponderados).")
                .font(.system(size: 8.5, weight: .regular))
                .foregroundStyle(Color.white.opacity(0.42))
                .padding(.top, 1)
        }
    }

    private func impactCard(
        icon: String,
        title: String,
        value: String,
        equivalence: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 18, height: 18)
                    .background(tint.opacity(0.14), in: Circle())

                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(equivalence)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(tint.opacity(0.90))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(tint.opacity(0.18), lineWidth: 0.75)
        )
    }
}

// MARK: - Calm Animated Indicators (Zero @State, TimelineView + Canvas)

private struct AgentCalmWorkingRing: View {
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let radius: CGFloat = 5.0
                let track = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                ctx.stroke(Path(ellipseIn: track), with: .color(color.opacity(0.22)), lineWidth: 1.5)

                let startRad = t * 3.8
                var arc = Path()
                arc.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .radians(startRad),
                    endAngle: .radians(startRad + 2.2),
                    clockwise: false
                )
                ctx.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
            .frame(width: 14, height: 14)
        }
    }
}

private struct AgentCalmPulseDot: View {
    let color: Color
    let urgent: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = (t / (urgent ? 1.4 : 2.0)).truncatingRemainder(dividingBy: 1.0)
            Canvas { ctx, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let ringR = 3.0 + phase * 4.0
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(color.opacity((1.0 - phase) * 0.65)),
                    lineWidth: 1.2
                )
                let coreR: CGFloat = 3.1
                ctx.fill(
                    Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
                    with: .color(color)
                )
            }
            .frame(width: 14, height: 14)
        }
    }
}
