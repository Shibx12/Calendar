import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var service: TimelineStore
    @ObservedObject private var preferences: Preferences
    @StateObject private var loginItemManager = LoginItemManager()
    @State private var contentHeight: CGFloat = 0
    let maximumHeight: CGFloat
    let onSelectCalendar: () -> Void
    let onContentHeightChange: (CGFloat) -> Void

    init(
        service: TimelineStore,
        maximumHeight: CGFloat,
        onSelectCalendar: @escaping () -> Void,
        onContentHeightChange: @escaping (CGFloat) -> Void
    ) {
        self.service = service
        self.maximumHeight = maximumHeight
        preferences = service.preferences
        self.onSelectCalendar = onSelectCalendar
        self.onContentHeightChange = onContentHeightChange
    }

    var body: some View {
        VStack(spacing: 0) {
            // Decide from the screen limit, never the panel's animated height.
            // Swapping containers at the last animation frame shifts the content.
            if contentHeight + AppLayout.pageFooterHeight > maximumHeight {
                ScrollView { settingsContent }
                    .scrollIndicators(.hidden)
            } else {
                settingsContent
            }

            PagePositionIndicator(showingSettings: true, onSwitchPage: onSelectCalendar)
                .frame(maxWidth: .infinity)
                .frame(height: AppLayout.pageFooterHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            loginItemManager.refresh()
        }
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            calendarsSection
            generalSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .fixedSize(horizontal: false, vertical: true)
        .onContentHeightChange { height in
            if abs(contentHeight - height) >= 1 { contentHeight = height }
            onContentHeightChange(height + AppLayout.pageFooterHeight)
        }
    }

    private var calendarsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionLabel(L10n.text("settings.calendars"))
                .padding(.horizontal, 2)

            SettingsGroup {
                ForEach(Array(service.calendars.enumerated()), id: \.element.id) { index, calendar in
                    Button {
                        toggle(calendar.id)
                    } label: {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(nsColor: calendar.color.nsColor))
                                .frame(width: 8, height: 8)
                                .accessibilityHidden(true)

                            Text(calendar.title)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .opacity(isSelected(calendar.id) ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SurfaceButtonStyle(showsHoverHighlight: false))
                    .accessibilityLabel(calendar.title)
                    .accessibilityValue(
                        isSelected(calendar.id)
                            ? L10n.text("settings.selected")
                            : L10n.text("settings.not_selected")
                    )

                    if index < service.calendars.count - 1 {
                        SettingsDivider(leadingInset: 30)
                    }
                }
            }
        }
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionLabel(L10n.text("settings.general"))
                .padding(.horizontal, 2)

            SettingsGroup {
                HStack(spacing: 12) {
                    Text(L10n.text("settings.display_range"))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    HStack(spacing: 4) {
                        Button {
                            preferences.displayRangeDays -= 1
                        } label: {
                            Image(systemName: "minus")
                                .frame(width: 24, height: 28)
                                .contentShape(Rectangle())
                        }
                        .disabled(preferences.displayRangeDays <= Preferences.allowedDisplayDays.lowerBound)
                        .accessibilityLabel(L10n.text("settings.decrease_range"))

                        Text("\(preferences.displayRangeDays) \(L10n.text(preferences.displayRangeDays == 1 ? "settings.day" : "settings.days"))")
                            .monospacedDigit()
                            .frame(minWidth: 48)

                        Button {
                            preferences.displayRangeDays += 1
                        } label: {
                            Image(systemName: "plus")
                                .frame(width: 24, height: 28)
                                .contentShape(Rectangle())
                        }
                        .disabled(preferences.displayRangeDays >= Preferences.allowedDisplayDays.upperBound)
                        .accessibilityLabel(L10n.text("settings.increase_range"))
                    }
                    .font(.body)
                    .foregroundStyle(.primary)
                    .buttonStyle(SurfaceButtonStyle())
                }
                .frame(maxWidth: .infinity, minHeight: 38)
                .padding(.horizontal, 12)

                SettingsDivider(leadingInset: 12)

                SettingsToggleRow(
                    title: L10n.text("settings.show_current_event"),
                    isOn: $preferences.showsCurrentEvent
                )

                SettingsDivider(leadingInset: 12)

                SettingsToggleRow(
                    title: L10n.text("settings.show_all_day_events"),
                    isOn: $preferences.showsAllDayEvents
                )

                SettingsDivider(leadingInset: 12)

                RefreshCalendarsRow(service: service)

                SettingsDivider(leadingInset: 12)

                SettingsToggleRow(
                    title: L10n.text("settings.launch_at_login"),
                    isOn: Binding(
                        get: { loginItemManager.isEnabled },
                        set: { loginItemManager.setEnabled($0) }
                    )
                )
            }

            if let error = loginItemManager.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if loginItemManager.requiresApproval {
                Text(L10n.text("settings.login_approval"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let error = service.lastErrorMessage {
                Text(L10n.format("settings.refresh_error", error))
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func isSelected(_ id: String) -> Bool {
        preferences.isCalendarSelected(id)
    }

    private func toggle(_ id: String) {
        preferences.toggleCalendar(id, availableIDs: service.calendars.map(\.id))
    }
}

private struct SettingsSectionLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct SettingsToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 38)
        .padding(.horizontal, 12)
    }
}

private struct SettingsGroup<Content: View>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.038))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(contrast == .increased ? 0.25 : 0), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct RefreshCalendarsRow: View {
    @ObservedObject var service: TimelineStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: RefreshPhase = .idle
    @State private var rotation = 0.0

    var body: some View {
        Button {
            guard phase == .idle, !service.isRefreshing else { return }
            // Start feedback on the click, even when the fetch completes in one frame.
            phase = .spinning
            service.refresh()
        } label: {
            HStack(spacing: 10) {
                Text(L10n.text("action.refresh_calendar"))
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                refreshIcon
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(SurfaceButtonStyle())
        .accessibilityValue(statusText)
        .help(statusText)
        .onAppear {
            if service.isRefreshing { phase = .spinning }
        }
        .onChange(of: service.isRefreshing) { refreshing in
            if refreshing { phase = .spinning }
        }
        .task(id: phase) {
            do {
                switch phase {
                case .idle:
                    break
                case .spinning:
                    // Finish each revolution before showing the outcome. This
                    // avoids both abrupt stops and resetting the arrow backwards.
                    repeat {
                        if !reduceMotion {
                            withAnimation(.linear(duration: 0.7)) { rotation += 360 }
                        }
                        try await Task.sleep(for: .milliseconds(700))
                    } while service.isRefreshing
                    try Task.checkCancellation()
                    let succeeded = service.access == .granted && service.lastErrorMessage == nil
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        phase = succeeded ? .success : .failure
                    }
                case .success, .failure:
                    try await Task.sleep(for: .milliseconds(850))
                    try Task.checkCancellation()
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        phase = .idle
                    }
                }
            } catch {
                // View removal or a newer refresh cancels the previous feedback.
            }
        }
    }

    private var refreshIcon: some View {
        ZStack {
            Image(systemName: "arrow.clockwise")
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(reduceMotion ? 0 : rotation))
                .opacity(phase == .idle || phase == .spinning ? 1 : 0)

            Image(systemName: "checkmark")
                .foregroundStyle(.secondary)
                .opacity(phase == .success ? 1 : 0)
                .scaleEffect(reduceMotion || phase == .success ? 1 : 0.8)

            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.secondary)
                .opacity(phase == .failure ? 1 : 0)
                .scaleEffect(reduceMotion || phase == .failure ? 1 : 0.8)
        }
        .font(.body.weight(.medium))
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }

    private var statusText: String {
        switch phase {
        case .idle: return L10n.text("action.refresh_calendar")
        case .spinning: return L10n.text("settings.refreshing")
        case .success: return L10n.text("settings.refresh_success")
        case .failure: return L10n.text("settings.refresh_failed")
        }
    }

    private enum RefreshPhase {
        case idle, spinning, success, failure
    }
}

private struct SettingsDivider: View {
    @Environment(\.colorSchemeContrast) private var contrast
    var leadingInset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(contrast == .increased ? 0.25 : 0.07))
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
    }
}
