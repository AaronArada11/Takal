import SwiftData
import SwiftUI
import UIKit
import UserNotifications

public struct MealRemindersView: View {
    @Environment(AppContainer.self) private var container
    @Query private var profiles: [UserProfileRecord]

    @State private var settings: MealReminderSettings = MealReminderSettings()
    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var statusMessage: String?
    @State private var isSendingTest = false

    public init() {}

    private var profile: UserProfileRecord? {
        profiles.first
    }

    public var body: some View {
        Form {
            if authStatus == .denied {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Notifications are turned off", systemImage: "bell.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TakalColors.inkPrimary)

                        Text("Enable notifications for Takal in iOS Settings to receive eating reminders.")
                            .font(.caption)
                            .foregroundStyle(TakalColors.inkSecondary)

                        Button("Open iOS Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TakalColors.accentPrimary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Toggle(isOn: Binding(
                    get: { settings.isEnabled },
                    set: { newValue in
                        Task { await toggleMasterReminders(newValue) }
                    }
                )) {
                    Label("Meal Reminders", systemImage: "bell.badge.fill")
                }
                .tint(TakalColors.accentPrimary)
                .accessibilityIdentifier("reminders.masterToggle")
            } footer: {
                Text("Reminders show your planned dish and macros, skip meals you already logged, and skip days outside \(profile?.plannedDaysSummary ?? "your planned days").")
            }

            if settings.isEnabled {
                Section("Meal Times") {
                    ForEach(MealSlot.allCases) { slot in
                        let slotConfig = settings.config(for: slot)
                        HStack {
                            Toggle(isOn: Binding(
                                get: { slotConfig.enabled },
                                set: { enabled in
                                    var updated = settings.config(for: slot)
                                    updated.enabled = enabled
                                    settings.setConfig(updated, for: slot)
                                    persistAndReschedule()
                                }
                            )) {
                                Label(slot.displayName, systemImage: slot.symbolName)
                            }
                            .tint(TakalColors.accentPrimary)

                            if slotConfig.enabled {
                                DatePicker(
                                    "",
                                    selection: Binding(
                                        get: { settings.config(for: slot).dateForPicker() },
                                        set: { newDate in
                                            var updated = settings.config(for: slot)
                                            updated.update(from: newDate)
                                            settings.setConfig(updated, for: slot)
                                            persistAndReschedule()
                                        }
                                    ),
                                    displayedComponents: .hourAndMinute
                                )
                                .labelsHidden()
                                .fixedSize()
                            }
                        }
                    }
                }

                Section {
                    HStack {
                        Toggle(isOn: Binding(
                            get: { settings.eveningProteinCheckEnabled },
                            set: { enabled in
                                settings.eveningProteinCheckEnabled = enabled
                                persistAndReschedule()
                            }
                        )) {
                            Label("Protein Check-In", systemImage: "bolt.heart.fill")
                        }
                        .tint(TakalColors.accentPrimary)

                        if settings.eveningProteinCheckEnabled {
                            DatePicker(
                                "",
                                selection: Binding(
                                    get: { settings.eveningCheckDateForPicker },
                                    set: { newDate in
                                        settings.updateEveningCheckTime(from: newDate)
                                        persistAndReschedule()
                                    }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                } header: {
                    Text("Daily Check-In")
                } footer: {
                    Text("Only notifies if you still have more than \(Int(MealReminderIdentifiers.eveningProteinThresholdG))g of protein remaining.")
                }

                Section("Actions") {
                    Text("Press and hold a reminder notification to Log It, Snooze 15 min, or Swap Meal without opening the app.")
                        .font(.caption)
                        .foregroundStyle(TakalColors.inkSecondary)

                    Button {
                        Task { await sendTestNotification() }
                    } label: {
                        HStack {
                            Label("Send Test Reminder (3s)", systemImage: "paperplane.fill")
                            Spacer()
                            if isSendingTest {
                                ProgressView()
                            }
                        }
                    }
                    .foregroundStyle(TakalColors.accentPrimary)
                    .disabled(isSendingTest || authStatus == .denied)
                    .accessibilityIdentifier("reminders.sendTestButton")
                }
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(TakalColors.inkSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(TakalColors.canvas.ignoresSafeArea())
        .navigationTitle("Meal Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            settings = container.reminderScheduler.loadSettings()
            authStatus = await container.reminderScheduler.authorizationStatus()
        }
    }

    private func toggleMasterReminders(_ enabled: Bool) async {
        statusMessage = nil
        if enabled {
            let current = await container.reminderScheduler.authorizationStatus()
            if current == .notDetermined {
                let granted = await container.reminderScheduler.requestAuthorization()
                authStatus = granted ? .authorized : .denied
                guard granted else {
                    settings.isEnabled = false
                    persistAndReschedule()
                    statusMessage = "Notification permission was declined."
                    return
                }
            } else if current == .denied {
                authStatus = .denied
                settings.isEnabled = false
                persistAndReschedule()
                return
            } else {
                authStatus = current
            }
        }

        settings.isEnabled = enabled
        persistAndReschedule()
        statusMessage = enabled ? "Reminders scheduled for your planned meals." : "Meal reminders turned off."
    }

    private func persistAndReschedule() {
        container.updateReminderSettings(settings)
    }

    private func sendTestNotification() async {
        isSendingTest = true
        defer { isSendingTest = false }
        statusMessage = nil
        do {
            try await container.reminderScheduler.sendTestReminder(delaySeconds: 3)
            statusMessage = "Test reminder scheduled. Background the app or wait 3 seconds."
        } catch {
            statusMessage = "Could not schedule test reminder: \(error.localizedDescription)"
        }
    }
}
