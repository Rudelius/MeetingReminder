import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var googleClient: GoogleClient
    @State private var calendars: [GoogleCalendarListEntry] = []
    @State private var isLoading = true
    @State private var loadError: String? = nil
    @State private var loadStartTime: Date? = nil
    
    var body: some View {
        // Main content with scroll - background handled by window's NSVisualEffectView
        ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Header inside scroll
                    Text("Settings")
                        .font(.system(size: 28, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 36)
                        .padding(.bottom, 16)
                    
                    // General Section
                    SettingsSection(title: "General") {
                    SettingsRow {
                        HStack {
                            Image(systemName: "sunrise")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Start at login")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.launchAtLogin)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: settings.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Play sound for reminders")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.soundEnabled)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "menubar.rectangle")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Show event info in menu bar")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.showMeetingInfoInMenuBar)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "textformat")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Show event name in menu bar")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.showMeetingNameInMenuBar)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                        .opacity(settings.showMeetingInfoInMenuBar ? 1.0 : 0.5)
                    }
                    .disabled(!settings.showMeetingInfoInMenuBar)
                }
                
                // Events Section
                SettingsSection(title: "Events") {
                    SettingsRow {
                        HStack {
                            Image(systemName: "xmark.circle")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Include declined events")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.includeDeclinedEvents)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "questionmark.circle")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Include tentative/unresponded events")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.includeTentativeEvents)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "person.fill")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Include solo events")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.includeSoloEvents)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                }
                
                // Reminders Section
                SettingsSection(title: "Reminders") {
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("15 minute reminder")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.show15MinReminder)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("10 minute reminder")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.show10MinReminder)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("5 minute reminder")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.show5MinReminder)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell.fill")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("1 minute reminder (fullscreen)")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.show1MinReminder)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell.fill")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Event started (fullscreen)")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.show0MinReminder)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                }
                
                // In-Call Section
                SettingsSection(title: "In-Call") {
                    SettingsRow {
                        HStack {
                            Image(systemName: "bell.slash")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Mute all reminders during events")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.muteRemindersDuringEvents)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                        .padding(.horizontal, 16)
                    
                    SettingsRow {
                        HStack {
                            Image(systemName: "rectangle.on.rectangle.slash")
                                .foregroundColor(.secondary)
                                .frame(width: 24)
                            
                            Text("Hide fullscreen alerts during events")
                            
                            Spacer()
                            
                            Toggle("", isOn: $settings.hideFullscreenDuringEvents)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                        .opacity(settings.muteRemindersDuringEvents ? 0.5 : 1.0)
                    }
                    .disabled(settings.muteRemindersDuringEvents)
                }
                
                // Calendar Section
                SettingsSection(title: "Calendars") {
                    if isLoading {
                        SettingsRow {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .frame(width: 16, height: 16)
                                Text("Loading calendars...")
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .frame(minHeight: 20)
                        }
                    } else if loadError != nil {
                        SettingsRow {
                            HStack(spacing: 8) {
                                Text("Failed to load calendars")
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Retry") {
                                    loadCalendars()
                                }
                                .buttonStyle(.borderless)
                                .foregroundColor(.accentColor)
                            }
                            .frame(minHeight: 20)
                        }
                    } else if calendars.isEmpty {
                        SettingsRow {
                            HStack(spacing: 8) {
                                Text("No calendars found")
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .frame(minHeight: 20)
                        }
                    } else {
                        ForEach(calendars, id: \.id) { calendar in
                            SettingsRow {
                                CalendarRowView(
                                    calendar: calendar,
                                    isSelected: settings.selectedCalendarIds.contains(calendar.id),
                                    onToggle: { settings.toggleCalendar(calendar.id) }
                                )
                            }
                            
                            if calendar.id != calendars.last?.id {
                                Divider()
                                    .padding(.leading, 40)
                            }
                        }
                    }
                } // End of Calendars section
                    
                    // Bottom spacing for gradient fade
                    Spacer()
                        .frame(height: 30)
                }
                .padding(.horizontal, 24)
            } // End of ScrollView
            // Fade mask applied to ScrollView content
            .mask(
                VStack(spacing: 0) {
                    // Top fade
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 50)
                    
                    // Middle fully visible
                    Rectangle()
                        .fill(.black)
                    
                    // Bottom fade
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 50)
                }
            )
        .frame(width: 420, height: 700)
        .onAppear {
            // Reset state and reload each time settings opens
            calendars = []
            loadError = nil
            isLoading = true
            loadCalendars()
        }
    }
    
    private func loadCalendars() {
        isLoading = true
        loadError = nil
        loadStartTime = Date()
        
        googleClient.fetchCalendarList { result in
            // Ensure minimum loading time of 0.5s to prevent flickering
            let minLoadTime: TimeInterval = 0.5
            let elapsed = Date().timeIntervalSince(self.loadStartTime ?? Date())
            let delay = max(0, minLoadTime - elapsed)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                self.isLoading = false
                
                switch result {
                case .success(let calendars):
                    self.calendars = calendars.sorted { 
                        if $0.primary == true { return true }
                        if $1.primary == true { return false }
                        return $0.summary < $1.summary
                    }
                    
                    if settings.selectedCalendarIds.isEmpty {
                        if let primary = calendars.first(where: { $0.primary == true }) {
                            settings.selectedCalendarIds.insert(primary.id)
                        }
                    }
                case .failure(let error):
                    self.loadError = "Failed to load calendars"
                    print("Calendar load error: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Settings Section

struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content
    
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white)
                .padding(.leading, 4)
            
            VStack(spacing: 0) {
                content
            }
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 2)
        }
        .padding(.bottom, 20)
    }
}

// MARK: - Settings Row

struct SettingsRow<Content: View>: View {
    let content: Content
    
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    
    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }
}

// MARK: - Calendar Row

struct CalendarRowView: View {
    let calendar: GoogleCalendarListEntry
    let isSelected: Bool
    let onToggle: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20))
                .foregroundColor(isSelected ? .accentColor : .secondary)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(calendar.summary)
                    .lineLimit(1)
                
                if calendar.primary == true {
                    Text("Primary")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { onToggle() }
    }
}
