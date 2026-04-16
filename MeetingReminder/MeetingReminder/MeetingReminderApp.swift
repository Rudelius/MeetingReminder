//
//  MeetingReminderApp.swift
//  MeetingReminder
//
//  Created by Johan Rudelius on 2025-12-17.
//

import SwiftUI
import UserNotifications
import Combine

@main
struct MeetingReminderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var statusItem: NSStatusItem?
    var timer: Timer?
    let googleClient = GoogleClient()
    var upcomingEvents: [GoogleEvent] = []
    
    // Debug helper
    var fakeEvents: [GoogleEvent] = []
    
    // Non-blocking warning window
    var warningWindow: NSWindow?
    
    // Settings window
    var settingsWindow: NSWindow?
    
    // Track notification authorization status
    var notificationsAuthorized = true
    
    // Snooze mode - disables all alerts
    var isSnoozed = false
    
    // Network error state - shows offline status
    var hasNetworkError = false
    
    // Manual refresh flag - for showing feedback notifications
    var isManualRefresh = false
    
    // Settings change subscriptions
    private var cancellables = Set<AnyCancellable>()
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Request notification permission
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            DispatchQueue.main.async {
                self.notificationsAuthorized = granted
                if !granted {
                    self.showNotificationPermissionAlert()
                }
                self.updateMenu()
            }
        }
        UNUserNotificationCenter.current().delegate = self
        
        DispatchQueue.main.async {
            self.setupMenuBar()
            self.startMonitoring()
        }
        
        // Listen for system wake to force refresh
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        
        // Subscribe to settings changes that affect event filtering
        let settings = AppSettings.shared
        
        settings.$includeDeclinedEvents
            .dropFirst()
            .sink { [weak self] _ in self?.refreshForSettingsChange() }
            .store(in: &cancellables)
        
        settings.$includeTentativeEvents
            .dropFirst()
            .sink { [weak self] _ in self?.refreshForSettingsChange() }
            .store(in: &cancellables)
        
        settings.$includeSoloEvents
            .dropFirst()
            .sink { [weak self] _ in self?.refreshForSettingsChange() }
            .store(in: &cancellables)
        
        settings.$selectedCalendarIds
            .dropFirst()
            .sink { [weak self] _ in self?.refreshForSettingsChange() }
            .store(in: &cancellables)
    }
    
    func debugLog(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        print("[\(formatter.string(from: Date()))] \(message)")
    }
    
    @objc func handleWake() {
        debugLog("System wake - forcing refresh")
        lastFetchTime = nil
        checkUpcomingMeetings()
    }
    
    func refreshForSettingsChange() {
        debugLog("Settings changed - forcing refresh")
        lastFetchTime = nil
        checkUpcomingMeetings()
    }
    
    func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationsAuthorized = settings.authorizationStatus == .authorized
            }
        }
    }
    
    func showNotificationPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Notifications Disabled"
        alert.informativeText = "MeetingReminder needs notification permissions to alert you about upcoming meetings. Would you like to open System Settings to enable them?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        
        if alert.runModal() == .alertFirstButtonReturn {
            openNotificationSettings()
        }
    }
    
    func openNotificationSettings() {
        // Open System Settings to Notifications pane for this app
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // This is not technically needed for ASWebAuthenticationSession but good practice for custom schemes
        // For ASWebAuthenticationSession, the system handles the callback internally IF the scheme matches.
        // However, if we were using a manual flow, we'd handle it here.
    }

    
    func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateMenuBarTitle() // Initial state
        updateMenu()
    }
    
    func updateMenu() {
        print("DEBUG: Updating Menu with \(upcomingEvents.count) events")
        let menu = NSMenu()
        
        if googleClient.isAuthenticated || !fakeEvents.isEmpty {
            // Header with today's date
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "EEEE, MMMM d"
            let todayString = dateFormatter.string(from: Date())
            
            let headerItem = NSMenuItem(title: todayString, action: nil, keyEquivalent: "")
            headerItem.isEnabled = false
            menu.addItem(headerItem)
            
            if upcomingEvents.isEmpty {
                let noMeetingsItem = NSMenuItem(title: "Done for today", action: nil, keyEquivalent: "")
                noMeetingsItem.isEnabled = false
                menu.addItem(noMeetingsItem)
            } else {
                let now = Date()
                
                for event in upcomingEvents {
                    let title = event.summary ?? "Meeting"
                    let truncatedTitle = title.count > 35 ? String(title.prefix(35)) + "..." : title
                    
                    var timeStr = "--:--"
                    var statusIcon = "calendar"
                    
                    if let start = event.start?.dateValue, let end = event.end?.dateValue {
                        let timeFormatter = DateFormatter()
                        timeFormatter.dateFormat = "HH:mm"
                        timeStr = timeFormatter.string(from: start)
                        
                        // Determine event status
                        if now >= start && now < end {
                            statusIcon = "circle.fill" // In progress
                        } else if now >= end {
                            statusIcon = "checkmark.circle" // Completed
                        } else {
                            statusIcon = "circle" // Upcoming
                        }
                    }
                    
                    let menuItem = NSMenuItem(title: "\(timeStr) - \(truncatedTitle)", action: nil, keyEquivalent: "")
                    menuItem.image = NSImage(systemSymbolName: statusIcon, accessibilityDescription: nil)
                    menuItem.isEnabled = false
                    menu.addItem(menuItem)
                }

                // Add "Join Call" button if there's a joinable meeting
                if let joinableMeeting = upcomingEvents.first(where: { event in
                    guard event.meetingLink != nil else { return false }
                    if let start = event.start?.dateValue, let end = event.end?.dateValue {
                        return (now >= start && now < end) || start > now
                    }
                    return false
                }), let link = joinableMeeting.meetingLink {
                    menu.addItem(NSMenuItem.separator())
                    let joinItem = NSMenuItem(title: "Join Call", action: #selector(openMeetingLink(_:)), keyEquivalent: "j")
                    joinItem.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil)
                    joinItem.representedObject = link
                    menu.addItem(joinItem)
                }
            }
            menu.addItem(NSMenuItem.separator())
            
            let openCalendarItem = NSMenuItem(title: "Open Google Calendar", action: #selector(openGoogleCalendar), keyEquivalent: "g")
            openCalendarItem.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)
            menu.addItem(openCalendarItem)
            
            let refreshItem = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r")
            refreshItem.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
            menu.addItem(refreshItem)
            
            // Snooze toggle
            let snoozeItem = NSMenuItem(title: isSnoozed ? "Resume Alerts" : "Snooze Alerts", action: #selector(toggleSnooze), keyEquivalent: "s")
            snoozeItem.image = NSImage(systemSymbolName: isSnoozed ? "bell.fill" : "moon.zzz.fill", accessibilityDescription: nil)
            menu.addItem(snoozeItem)
            
            let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
            settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
            menu.addItem(settingsItem)
            
            menu.addItem(NSMenuItem.separator())
            
            let signOutItem = NSMenuItem(title: "Sign Out", action: #selector(signOut), keyEquivalent: "")
            signOutItem.image = NSImage(systemSymbolName: "rectangle.portrait.and.arrow.right", accessibilityDescription: nil)
            menu.addItem(signOutItem)
        } else {
            let signInItem = NSMenuItem(title: "Sign In with Google...", action: #selector(signIn), keyEquivalent: "s")
            signInItem.image = NSImage(systemSymbolName: "person.crop.circle.badge.plus", accessibilityDescription: nil)
            menu.addItem(signInItem)
        }
        
        menu.addItem(NSMenuItem.separator())
        
        // DEBUG MENU
        #if DEBUG
        let debugMenu = NSMenu()
        debugMenu.addItem(NSMenuItem(title: "Simulate in 1h", action: #selector(debugAdd1h), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem(title: "Simulate in 10m", action: #selector(debugAdd10m), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem(title: "Simulate in 5m", action: #selector(debugAdd5m), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem(title: "Simulate in 1m", action: #selector(debugAdd1m), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem(title: "Simulate NOW", action: #selector(debugAddNow), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem(title: "Simulate Back-to-Back", action: #selector(debugAddBackToBack), keyEquivalent: ""))
        debugMenu.addItem(NSMenuItem.separator())
        debugMenu.addItem(NSMenuItem(title: "Clear Test Data", action: #selector(debugClear), keyEquivalent: ""))
        
        let debugItem = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
        debugItem.image = NSImage(systemSymbolName: "ladybug", accessibilityDescription: nil)
        debugItem.submenu = debugMenu
        menu.addItem(debugItem)
        
        menu.addItem(NSMenuItem.separator())
        #endif
        
        // Only show notification prompt if not authorized
        if !notificationsAuthorized {
            let notificationSettingsItem = NSMenuItem(title: "Enable Notifications...", action: #selector(openNotificationSettingsAction), keyEquivalent: "")
            notificationSettingsItem.image = NSImage(systemSymbolName: "bell.badge.fill", accessibilityDescription: nil)
            menu.addItem(notificationSettingsItem)
        }
        
        let aboutItem = NSMenuItem(title: "About MeetingReminder", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        menu.addItem(aboutItem)
        
        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(quitItem)
        
        // Force re-assign
        statusItem?.menu = nil
        statusItem?.menu = menu
    }
    
    func startMonitoring() {
            // Always tick every second for responsive UI updates
            // API calls are throttled separately via lastFetchTime
            timer?.invalidate()
            timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
            // Add to common run loop modes so it fires even when menus are open
            if let timer = timer {
                RunLoop.main.add(timer, forMode: .common)
            }
            
            // Watch for auth changes to update menu
            let cancellable = googleClient.$isAuthenticated.sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.updateMenu()
                    self?.tick()
                }
            }
            // Keep reference alive (simple way for this snippet)
            objc_setAssociatedObject(self, "authObserver", cancellable, .OBJC_ASSOCIATION_RETAIN)
        }

        func checkUpcomingMeetings() {
            tick()
        }

        // Last fetch timestamp
        var lastFetchTime: Date?

        func tick() {
            let now = Date()
            if lastFetchTime == nil || now.timeIntervalSince(lastFetchTime!) > 60 {
                 // Check notification status periodically
                 checkNotificationStatus()
                 
                 if !fakeEvents.isEmpty {
                     lastFetchTime = now
                     hasNetworkError = false
                     processEvents(fakeEvents, shouldUpdateMenu: true)
                 } else if googleClient.isAuthenticated {
                     googleClient.fetchUpcomingEvents { [weak self] result in
                         switch result {
                        case .success(let events):
                            self?.lastFetchTime = Date()
                            self?.hasNetworkError = false
                            self?.processEvents(events, shouldUpdateMenu: true)
                            if self?.isManualRefresh == true {
                                self?.showRefreshNotification(success: true)
                                self?.isManualRefresh = false
                            }
                        case .failure(let error):
                            self?.debugLog("Failed to fetch events: \(error.localizedDescription)")
                            self?.hasNetworkError = true
                            if self?.isManualRefresh == true {
                                self?.showRefreshNotification(success: false)
                                self?.isManualRefresh = false
                            }
                            // Don't update lastFetchTime so we retry on next tick
                            self?.updateMenuBarTitle()
                            self?.updateMenu()
                        }
                     }
                 }
            } else {
                 // Just update UI with existing data (for countdown)
                 processEvents(upcomingEvents, shouldUpdateMenu: false) // Reuse existing list
            }
        }

        func processEvents(_ events: [GoogleEvent], shouldUpdateMenu: Bool) {
            // print("DEBUG: Processing \(events.count) events (Update Menu: \(shouldUpdateMenu))")

            // Filter out finished events and sort
            let validEvents = events.filter { event in
                // Filter out Working Locations and OOO
                if let type = event.eventType, ["workingLocation", "outOfOffice"].contains(type) {
                    return false
                }

                guard let end = event.end?.dateValue else {
                    return false
                }

                if end <= Date() {
                    return false
                }
                
                // Filter based on user's response status
                // Only show events the user has accepted (or created themselves with no attendees)
                if let attendees = event.attendees,
                   let selfAttendee = attendees.first(where: { $0.self_ == true }) {
                    let status = selfAttendee.responseStatus ?? "needsAction"
                    
                    switch status {
                    case "accepted":
                        break // Always show accepted events
                    case "declined":
                        if !AppSettings.shared.includeDeclinedEvents { return false }
                    case "tentative":
                        if !AppSettings.shared.includeTentativeEvents { return false }
                    case "needsAction":
                        // Not responded yet - treat like tentative (hidden by default)
                        if !AppSettings.shared.includeTentativeEvents { return false }
                    default:
                        break
                    }
                }
                
                // Filter out solo events (no other participants) if setting disabled
                if !AppSettings.shared.includeSoloEvents {
                    let otherAttendees = event.attendees?.filter { $0.self_ != true } ?? []
                    if otherAttendees.isEmpty {
                        return false
                    }
                }

                return true
            }.sorted {
                ($0.start?.dateValue ?? Date.distantFuture) < ($1.start?.dateValue ?? Date.distantFuture)
            }

            // Filter to today's events for the menu
            let todaysEvents = validEvents.filter { event in
                guard let start = event.start?.dateValue else { return false }
                return Calendar.current.isDateInToday(start)
            }
            
            self.upcomingEvents = todaysEvents
            self.updateMenuBarTitle()

            if shouldUpdateMenu {
                self.updateMenu()
            }

            // Check if user is currently in a meeting (affects alerts for OTHER upcoming meetings)
            let now = Date()
            let isCurrentlyInMeeting = upcomingEvents.first.map { event in
                guard let start = event.start?.dateValue, let end = event.end?.dateValue else { return false }
                return now >= start && now < end
            } ?? false

            // Find next event to alert about
            // Include recently-started events (within alertTriggerWindow) for "meeting started" alerts
            let nextEventForAlerts = upcomingEvents.first { event in
                guard let start = event.start?.dateValue else { return false }
                return start.timeIntervalSince(now) > -alertTriggerWindow
            }

            if let event = nextEventForAlerts {
                checkAlerts(for: event, isCurrentlyInMeeting: isCurrentlyInMeeting)
            }
        }

        // Alerts trigger within this window of each threshold (in seconds)
        let alertTriggerWindow: Double = 3.0

        // Tracks which threshold was last alerted for each event, to avoid duplicate alerts
        var alertedThresholds: [String: Int] = [:]

        func checkAlerts(for event: GoogleEvent, isCurrentlyInMeeting: Bool) {
            guard !isSnoozed else { return }

            // Don't alert about upcoming meetings if user is in a meeting and has muting enabled
            if isCurrentlyInMeeting && AppSettings.shared.muteRemindersDuringEvents {
                return
            }

            guard let start = event.start?.dateValue else { return }
            let timeUntilStart = start.timeIntervalSince(Date())  // Positive = future, Negative = started

            let lastThreshold = alertedThresholds[event.id]

            // Thresholds in seconds before meeting start
            // Each alert fires when timeUntilStart falls within (threshold - window, threshold]
            let thresholds: [(seconds: Int, enabled: Bool)] = [
                (900, AppSettings.shared.show15MinReminder),
                (600, AppSettings.shared.show10MinReminder),
                (300, AppSettings.shared.show5MinReminder),
                (60, AppSettings.shared.show1MinReminder),
                (0, AppSettings.shared.show0MinReminder)  // "Meeting started" alert
            ]

            for (threshold, enabled) in thresholds {
                guard enabled else { continue }

                // Check if time falls into the trigger window ending at this threshold
                let thresholdTime = Double(threshold)
                let isInTriggerWindow = timeUntilStart <= thresholdTime &&
                                        timeUntilStart > thresholdTime - alertTriggerWindow

                if isInTriggerWindow && lastThreshold != threshold {
                    let minutesUntil = threshold / 60

                    // Fullscreen visibility:
                    // - Threshold 0: Always show — this IS the meeting that's starting
                    // - Other thresholds: Hide if in another meeting and setting enabled
                    let hideFullscreen = threshold != 0 &&
                                         isCurrentlyInMeeting &&
                                         AppSettings.shared.hideFullscreenDuringEvents

                    showAlert(for: event, minutesUntil: minutesUntil, hideFullscreen: hideFullscreen)
                    alertedThresholds[event.id] = threshold
                    return
                }
            }

            // Clear alert history once past all threshold windows
            if timeUntilStart < -alertTriggerWindow {
                alertedThresholds.removeValue(forKey: event.id)
            }
        }

        func setMenuBar(icon: String, text: String) {
            if let image = NSImage(named: icon) {
                image.isTemplate = true
                image.size = NSSize(width: 16, height: 16)
                statusItem?.button?.image = image
                statusItem?.button?.imagePosition = .imageLeft
                statusItem?.button?.title = " \(text)"
             } else {
                // Fallback if image not found
                statusItem?.button?.image = nil
                statusItem?.button?.title = text
             }
        }

        func updateMenuBarTitle() {
            // Show snoozed state if active
            if isSnoozed {
                setMenuBar(icon: "StateSnoozed", text: "Snoozed")
                return
            }
            
            // Show offline state if network error
            if hasNetworkError {
                setMenuBar(icon: "StateOffline", text: "Offline")
                return
            }
            
            guard googleClient.isAuthenticated || !fakeEvents.isEmpty else {
                setMenuBar(icon: "StateSignIn", text: "Sign In")
                return
            }
            
            // Check if meeting info should be hidden from menu bar
            let showMeetingInfo = AppSettings.shared.showMeetingInfoInMenuBar

            guard let event = upcomingEvents.first, let start = event.start?.dateValue, let end = event.end?.dateValue else {
                setMenuBar(icon: "StateDone", text: showMeetingInfo ? "Done for today" : "")
                return
            }

            let now = Date()
            let isTomorrow = !Calendar.current.isDate(start, inSameDayAs: now)
            
            // If meeting info is hidden, just show the appropriate icon
            if !showMeetingInfo {
                if now >= start && now < end {
                    setMenuBar(icon: "StateInProgress", text: "")
                } else if isTomorrow {
                    setMenuBar(icon: "StateDone", text: "")
                } else {
                    let timeInterval = start.timeIntervalSince(now)
                    let minutes = Int(ceil(timeInterval / 60.0))
                    if minutes < 5 {
                        setMenuBar(icon: "StateUrgent", text: "")
                    } else {
                        setMenuBar(icon: "StateUpcoming", text: "")
                    }
                }
                return
            }
            
            let showName = AppSettings.shared.showMeetingNameInMenuBar
            let fullMeetingName = event.summary ?? "Meeting"
            // Truncate meeting name to 20 characters
            let meetingName = fullMeetingName.count > 20 ? String(fullMeetingName.prefix(20)) + "…" : fullMeetingName
            
            // Helper to format text with optional meeting name
            func formatText(_ timeText: String) -> String {
                if showName {
                    return "\(timeText) - \(meetingName)"
                } else {
                    return timeText
                }
            }
            
            // Helper to format minutes as "Xh Ym" or "Xm"
            func formatDuration(_ minutes: Int) -> String {
                if minutes > 60 {
                    let hours = minutes / 60
                    let mins = minutes % 60
                    return "\(hours)h \(mins)m"
                } else {
                    return "\(minutes)m"
                }
            }

            // Check if meeting is IN PROGRESS
            if now >= start && now < end {
                // Time remaining until END
                let timeInterval = end.timeIntervalSince(now)
                let minutesLeft = Int(timeInterval / 60)

                if minutesLeft < 5 {
                    let mins = Int(timeInterval) / 60
                    let secs = Int(timeInterval) % 60
                    let secStr = String(format: "%02d", secs)
                    setMenuBar(icon: "StateInProgress", text: formatText("\(mins):\(secStr)"))
                } else {
                    setMenuBar(icon: "StateInProgress", text: formatText(formatDuration(minutesLeft)))
                }
                return
            }

            // ... Normal Upcoming Logic ...
            let timeInterval = start.timeIntervalSince(now)
            let minutes = Int(ceil(timeInterval / 60.0))

            // Title formatting
            let timeString = formatDuration(minutes)

            if minutes < 0 {
                 // Should be caught by "In Progress" block above, but if end time is missing or weird:
                setMenuBar(icon: "StateInProgress", text: formatText("Now"))
            } else if minutes < 5 {
                // COUNTDOWN MODE: 4:19
                let mins = Int(timeInterval) / 60
                let secs = Int(timeInterval) % 60
                let secStr = String(format: "%02d", secs)
                setMenuBar(icon: "StateUrgent", text: formatText("\(mins):\(secStr)"))
            } else if isTomorrow {
                setMenuBar(icon: "StateDone", text: "Done for today")
            } else {
                setMenuBar(icon: "StateUpcoming", text: formatText(timeString))
            }
        }
        
        func showRefreshNotification(success: Bool) {
            let content = UNMutableNotificationContent()
            if success {
                content.title = "Calendar Updated"
                content.body = "Your calendar has been synced"
            } else {
                content.title = "Refresh Failed"
                content.body = "Could not connect to Google Calendar"
            }
            let request = UNNotificationRequest(identifier: "refresh-\(UUID().uuidString)", content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }

        func showAlert(for event: GoogleEvent, minutesUntil: Int, hideFullscreen: Bool = false) {
            let content = UNMutableNotificationContent()
            let meetingName = event.summary ?? "Meeting"
            
            if minutesUntil <= 0 {
                content.title = "Meeting Starting Now"
                content.body = meetingName
            } else if minutesUntil == 1 {
                content.title = "Meeting in 1 minute"
                content.body = meetingName
            } else {
                content.title = "Meeting in \(minutesUntil) minutes"
                content.body = meetingName
            }
            
            // System notification sound (quiet)
            content.sound = .default

            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)

            if minutesUntil <= 1 && !hideFullscreen {
                showFullScreenWarning(for: event, minutesUntil: minutesUntil)
            }
        }

        func showFullScreenWarning(for event: GoogleEvent, minutesUntil: Int) {
            // Play alert sound for fullscreen warnings
            AppSettings.shared.playAlertSound()
            
            DispatchQueue.main.async { [weak self] in
                // Dismiss any existing warning window safely
                if let existingWindow = self?.warningWindow as? WarningWindow {
                    self?.warningWindow = nil
                    existingWindow.stopCountdown()
                    existingWindow.dismissAction = nil
                    existingWindow.contentView = nil
                    existingWindow.orderOut(nil)
                }
                
                guard let screen = NSScreen.main else { return }
                let screenFrame = screen.frame
                
                let meetingName = event.summary ?? "Upcoming meeting"
                let meetingStart = event.start?.dateValue
                
                // Build time info string
                var timeInfo = ""
                if let start = meetingStart {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "HH:mm"
                    let startTime = formatter.string(from: start)
                    
                    if let end = event.end?.dateValue {
                        let endTime = formatter.string(from: end)
                        let durationMinutes = Int(end.timeIntervalSince(start) / 60)
                        timeInfo = "\(startTime) – \(endTime) (\(durationMinutes) min)"
                    } else {
                        timeInfo = "Starts at \(startTime)"
                    }
                }
                
                // Create fullscreen borderless window with keyboard handling
                let window = WarningWindow(
                    contentRect: screenFrame,
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.dismissAction = { [weak self] in
                    self?.dismissWarningWindow()
                }
                window.level = .screenSaver  // Above everything
                window.isOpaque = false
                window.backgroundColor = NSColor.black.withAlphaComponent(0.7)  // More translucent for Liquid Glass
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                
                // Build content view
                let contentView = NSView(frame: screenFrame)
                
                // Center card container
                let cardWidth: CGFloat = 500
                let cardHeight: CGFloat = 400
                let cardX = (screenFrame.width - cardWidth) / 2
                let cardY = (screenFrame.height - cardHeight) / 2
                
                // Use NSVisualEffectView for Liquid Glass effect
                let cardView = NSVisualEffectView(frame: NSRect(x: cardX, y: cardY, width: cardWidth, height: cardHeight))
                cardView.material = .hudWindow  // Glass-like material
                cardView.blendingMode = .behindWindow
                cardView.state = .active
                cardView.wantsLayer = true
                cardView.layer?.cornerRadius = 24
                cardView.layer?.masksToBounds = true
                
                // Add subtle shadow for depth
                let shadowView = NSView(frame: NSRect(x: cardX - 2, y: cardY - 2, width: cardWidth + 4, height: cardHeight + 4))
                shadowView.wantsLayer = true
                shadowView.layer?.shadowColor = NSColor.black.cgColor
                shadowView.layer?.shadowOpacity = 0.4
                shadowView.layer?.shadowRadius = 30
                shadowView.layer?.shadowOffset = CGSize(width: 0, height: -5)
                contentView.addSubview(shadowView)
                
                contentView.addSubview(cardView)
                
                // Calculate initial countdown display from meeting start time
                let timeUntilStart = meetingStart.map { $0.timeIntervalSince(Date()) } ?? 0
                let initialTitle: String
                let initialCountdown: String
                let initialColor: NSColor

                if timeUntilStart <= 0 {
                    // Meeting has started - show elapsed time
                    initialTitle = "Meeting Started"
                    let secondsElapsed = Int(abs(timeUntilStart))
                    initialCountdown = String(format: "+%d:%02d", secondsElapsed / 60, secondsElapsed % 60)
                    initialColor = .systemRed
                } else {
                    // Meeting upcoming - show countdown (ceil so 0.1s displays as "0:01")
                    let secondsRemaining = Int(ceil(timeUntilStart))
                    initialTitle = "Meeting Starting In"
                    if secondsRemaining < 60 {
                        initialCountdown = String(format: "0:%02d", secondsRemaining)
                    } else {
                        initialCountdown = String(format: "%d:%02d", secondsRemaining / 60, secondsRemaining % 60)
                    }
                    initialColor = secondsRemaining <= 10 ? .systemRed : .labelColor
                }
                
                // Title label
                let titleLabel = NSTextField(labelWithString: initialTitle)
                titleLabel.font = NSFont.systemFont(ofSize: 24, weight: .medium)
                titleLabel.textColor = .secondaryLabelColor
                titleLabel.alignment = .center
                titleLabel.frame = NSRect(x: 20, y: 330, width: cardWidth - 40, height: 32)
                cardView.addSubview(titleLabel)
                window.titleLabel = titleLabel

                // Live countdown label (large) - calculated from actual time
                let countdownLabel = NSTextField(labelWithString: initialCountdown)
                countdownLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 72, weight: .bold)
                countdownLabel.textColor = initialColor
                countdownLabel.alignment = .center
                countdownLabel.frame = NSRect(x: 20, y: 250, width: cardWidth - 40, height: 80)
                cardView.addSubview(countdownLabel)
                window.countdownLabel = countdownLabel

                // Meeting name label
                let nameLabel = NSTextField(labelWithString: meetingName)
                nameLabel.font = NSFont.systemFont(ofSize: 22, weight: .medium)
                nameLabel.textColor = .labelColor
                nameLabel.alignment = .center
                nameLabel.frame = NSRect(x: 20, y: 205, width: cardWidth - 40, height: 30)
                cardView.addSubview(nameLabel)

                // Time info label
                if !timeInfo.isEmpty {
                    let timeLabel = NSTextField(labelWithString: timeInfo)
                    timeLabel.font = NSFont.systemFont(ofSize: 16)
                    timeLabel.textColor = .tertiaryLabelColor
                    timeLabel.alignment = .center
                    timeLabel.frame = NSRect(x: 20, y: 170, width: cardWidth - 40, height: 24)
                    cardView.addSubview(timeLabel)
                }

                // Attendees display (two rows, dynamically fitted)
                let otherAttendees = (event.attendees ?? []).filter { $0.self_ != true }
                if !otherAttendees.isEmpty {
                    // Sort by status: accepted first, then tentative/needsAction, then declined
                    let sortedAttendees = otherAttendees.sorted { a, b in
                        let statusOrder = ["accepted": 0, "tentative": 1, "needsAction": 1, "declined": 2]
                        let aOrder = statusOrder[a.responseStatus ?? "needsAction"] ?? 1
                        let bOrder = statusOrder[b.responseStatus ?? "needsAction"] ?? 1
                        return aOrder < bOrder
                    }

                    let attendeeFont = NSFont.systemFont(ofSize: 14)
                    let separator = ", "
                    let labelWidth = cardWidth - 40
                    let maxWidth = labelWidth - 20  // Small margin for safety
                    let textColor = NSColor.tertiaryLabelColor  // Same as time info label

                    // Helper to format attendee name with status indicator
                    func formatAttendee(_ attendee: GoogleAttendee) -> NSAttributedString {
                        let email = attendee.email ?? "Unknown"
                        let displayName = email.components(separatedBy: "@").first?
                            .replacingOccurrences(of: ".", with: " ")
                            .capitalized ?? email

                        let status = attendee.responseStatus ?? "needsAction"

                        switch status {
                        case "declined":
                            return NSAttributedString(string: displayName, attributes: [
                                .font: attendeeFont,
                                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                .foregroundColor: textColor
                            ])
                        case "tentative", "needsAction":
                            return NSAttributedString(string: "\(displayName) (?)", attributes: [
                                .font: attendeeFont,
                                .foregroundColor: textColor
                            ])
                        default:
                            return NSAttributedString(string: displayName, attributes: [
                                .font: attendeeFont,
                                .foregroundColor: textColor
                            ])
                        }
                    }

                    // Measure text width using the same context as rendering
                    func measureWidth(_ attrString: NSAttributedString) -> CGFloat {
                        let size = attrString.boundingRect(
                            with: NSSize(width: CGFloat.greatestFiniteMagnitude, height: 18),
                            options: [.usesLineFragmentOrigin, .usesFontLeading]
                        )
                        return ceil(size.width)
                    }

                    // Build two lines, fitting as many names as possible
                    var line1Names: [NSAttributedString] = []
                    var line2Names: [NSAttributedString] = []
                    var currentLine = 1
                    var currentLineWidth: CGFloat = 0
                    var remainingAttendees = 0

                    let separatorAttr = NSAttributedString(string: separator, attributes: [.font: attendeeFont])
                    let separatorWidth = measureWidth(separatorAttr)

                    for (index, attendee) in sortedAttendees.enumerated() {
                        let formattedName = formatAttendee(attendee)
                        let nameWidth = measureWidth(formattedName)
                        let prefixWidth = (currentLine == 1 ? line1Names : line2Names).isEmpty ? 0 : separatorWidth

                        // Check if "+N more" would be needed after this
                        let remaining = sortedAttendees.count - index - 1
                        let moreText = remaining > 0 ? " +\(remaining) more" : ""
                        let moreAttr = NSAttributedString(string: moreText, attributes: [.font: attendeeFont])
                        let moreWidth = measureWidth(moreAttr)

                        if currentLineWidth + prefixWidth + nameWidth + moreWidth <= maxWidth {
                            if currentLine == 1 {
                                line1Names.append(formattedName)
                            } else {
                                line2Names.append(formattedName)
                            }
                            currentLineWidth += prefixWidth + nameWidth
                        } else if currentLine == 1 {
                            // Move to line 2
                            currentLine = 2
                            currentLineWidth = nameWidth
                            line2Names.append(formattedName)
                        } else {
                            // No more room
                            remainingAttendees = sortedAttendees.count - index
                            break
                        }
                    }

                    // Centered paragraph style for labels
                    let centeredStyle = NSMutableParagraphStyle()
                    centeredStyle.alignment = .center

                    // Helper to join names with separators
                    func joinNames(_ names: [NSAttributedString]) -> NSMutableAttributedString {
                        let result = NSMutableAttributedString()
                        for (i, name) in names.enumerated() {
                            if i > 0 {
                                result.append(NSAttributedString(string: separator, attributes: [
                                    .font: attendeeFont,
                                    .foregroundColor: textColor
                                ]))
                            }
                            result.append(name)
                        }
                        result.addAttribute(.paragraphStyle, value: centeredStyle, range: NSRange(location: 0, length: result.length))
                        return result
                    }

                    // Create line 1 label
                    if !line1Names.isEmpty {
                        let line1String = joinNames(line1Names)
                        let line1Label = NSTextField(labelWithAttributedString: line1String)
                        line1Label.alignment = .center
                        line1Label.lineBreakMode = .byTruncatingTail
                        line1Label.frame = NSRect(x: 20, y: 135, width: labelWidth, height: 18)
                        cardView.addSubview(line1Label)
                    }

                    // Create line 2 label (if needed)
                    if !line2Names.isEmpty || remainingAttendees > 0 {
                        let line2String = joinNames(line2Names)
                        if remainingAttendees > 0 {
                            line2String.append(NSAttributedString(string: " +\(remainingAttendees) more", attributes: [
                                .font: attendeeFont,
                                .foregroundColor: textColor
                            ]))
                            line2String.addAttribute(.paragraphStyle, value: centeredStyle, range: NSRange(location: 0, length: line2String.length))
                        }
                        let line2Label = NSTextField(labelWithAttributedString: line2String)
                        line2Label.alignment = .center
                        line2Label.lineBreakMode = .byTruncatingTail
                        line2Label.frame = NSRect(x: 20, y: 115, width: labelWidth, height: 18)
                        cardView.addSubview(line2Label)
                    }
                }
                
                // Store meeting link on window
                window.meetingLink = event.meetingLink
                
                let buttonHeight: CGFloat = 50
                let buttonY: CGFloat = 35
                let buttonGap: CGFloat = 14
                
                // Create glass-styled button with translucent background
                func createGlassButton(title: String, iconName: String?, x: CGFloat, width: CGFloat, tintColor: NSColor, isAccent: Bool, target: AnyObject?, action: Selector) -> NSView {
                    // Container view for the glass button
                    let containerView = NSView(frame: NSRect(x: x, y: buttonY, width: width, height: buttonHeight))
                    
                    // Glass background using NSVisualEffectView
                    let glassBackground = NSVisualEffectView(frame: containerView.bounds)
                    glassBackground.material = isAccent ? .selection : .menu
                    glassBackground.blendingMode = .withinWindow
                    glassBackground.state = .active
                    glassBackground.wantsLayer = true
                    glassBackground.layer?.cornerRadius = 12
                    glassBackground.layer?.masksToBounds = true
                    
                    // Add subtle border for glass effect
                    glassBackground.layer?.borderWidth = 0.5
                    glassBackground.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
                    
                    // Add color tint overlay for accent buttons
                    if isAccent {
                        let tintOverlay = NSView(frame: containerView.bounds)
                        tintOverlay.wantsLayer = true
                        tintOverlay.layer?.backgroundColor = tintColor.withAlphaComponent(0.6).cgColor
                        tintOverlay.layer?.cornerRadius = 12
                        glassBackground.addSubview(tintOverlay)
                    }
                    
                    containerView.addSubview(glassBackground)
                    
                    // The actual button on top
                    let btn = NSButton(frame: containerView.bounds)
                    btn.target = target
                    btn.action = action
                    btn.bezelStyle = .regularSquare
                    btn.isBordered = false
                    btn.wantsLayer = true
                    btn.layer?.backgroundColor = NSColor.clear.cgColor
                    
                    // Build attributed string with icon + text
                    let attrString = NSMutableAttributedString()
                    
                    if let iconName = iconName {
                        let config = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
                        if let icon = NSImage(systemSymbolName: iconName, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                            let attachment = NSTextAttachment()
                            attachment.image = icon
                            let iconString = NSAttributedString(attachment: attachment)
                            attrString.append(iconString)
                            attrString.append(NSAttributedString(string: "  ")) // spacing
                        }
                    }
                    
                    let textAttrs: [NSAttributedString.Key: Any] = [
                        .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
                        .foregroundColor: NSColor.white
                    ]
                    attrString.append(NSAttributedString(string: title, attributes: textAttrs))
                    
                    // Apply white color to the icon as well
                    attrString.addAttribute(.foregroundColor, value: NSColor.white, range: NSRange(location: 0, length: attrString.length))
                    
                    btn.attributedTitle = attrString
                    btn.alignment = .center
                    
                    containerView.addSubview(btn)
                    
                    return containerView
                }
                
                if event.meetingLink != nil {
                    // Two buttons side by side with glass styling
                    let buttonWidth: CGFloat = 175
                    let totalWidth = buttonWidth * 2 + buttonGap
                    let startX = (cardWidth - totalWidth) / 2
                    
                    let joinButton = createGlassButton(title: "Join Call", iconName: "video.fill", x: startX, width: buttonWidth, tintColor: .controlAccentColor, isAccent: true, target: window, action: #selector(WarningWindow.openMeetingLink))
                    cardView.addSubview(joinButton)
                    
                    let dismissButton = createGlassButton(title: "Dismiss", iconName: "xmark", x: startX + buttonWidth + buttonGap, width: buttonWidth, tintColor: .systemGray, isAccent: false, target: window, action: #selector(WarningWindow.performDismiss))
                    cardView.addSubview(dismissButton)
                } else {
                    // Single centered dismiss button with glass styling
                    let buttonWidth: CGFloat = 200
                    let dismissButton = createGlassButton(title: "Dismiss", iconName: "xmark", x: (cardWidth - buttonWidth) / 2, width: buttonWidth, tintColor: .systemGray, isAccent: false, target: window, action: #selector(WarningWindow.performDismiss))
                    cardView.addSubview(dismissButton)
                }
                
                // Keyboard shortcut hint
                let hintLabel = NSTextField(labelWithString: "Press Escape or Return to dismiss")
                hintLabel.font = NSFont.systemFont(ofSize: 12)
                hintLabel.textColor = NSColor.white.withAlphaComponent(0.5)
                hintLabel.alignment = .center
                hintLabel.frame = NSRect(x: 0, y: cardY - 40, width: screenFrame.width, height: 20)
                contentView.addSubview(hintLabel)
                
                window.contentView = contentView
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                
                // Start live countdown if we have a start time
                if let start = meetingStart {
                    window.startCountdown(meetingStart: start)
                }
                
                self?.warningWindow = window
            }
        }
        
        @objc func dismissWarningWindow() {
            guard let window = warningWindow as? WarningWindow else { return }
            warningWindow = nil           // Clear reference first
            window.stopCountdown()        // Stop the countdown timer
            window.dismissAction = nil    // Clear callback to break retain cycles
            window.contentView = nil      // Clear content to release button references
            window.orderOut(nil)          // Hide window
        }

        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            completionHandler([.banner, .sound, .badge])
        }

        @objc func signIn() { googleClient.signIn() }
        @objc func signOut() { googleClient.signOut(); updateMenuBarTitle(); updateMenu() }
        @objc func refresh() { 
            debugLog("Manual refresh triggered")
            isManualRefresh = true
            lastFetchTime = nil
            checkUpcomingMeetings() 
        }
        
        @objc func toggleSnooze() {
            isSnoozed.toggle()
            updateMenuBarTitle()
            updateMenu()
        }
        
        @objc func quit() { NSApp.terminate(nil) }
        @objc func openGoogleCalendar() {
            if let url = URL(string: "https://calendar.google.com/calendar/") {
                NSWorkspace.shared.open(url)
            }
        }

        @objc func openMeetingLink(_ sender: NSMenuItem) {
            guard let link = sender.representedObject as? String,
                  let url = URL(string: link) else { return }
            NSWorkspace.shared.open(url)
        }
        
        @objc func openNotificationSettingsAction() {
            openNotificationSettings()
        }
        
        @objc func showAbout() {
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
            
            let alert = NSAlert()
            alert.messageText = "MeetingReminder"
            alert.informativeText = "Version \(version) (\(build))\n\nA simple menu bar app to help you never miss a meeting.\n\nDeveloped by Johan Rudelius\n© 2025"
            alert.alertStyle = .informational
            alert.icon = NSApp.applicationIconImage
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
        
        @objc func openSettings() {
            // If settings window exists and is visible, bring it to front
            if let window = settingsWindow, NSApp.windows.contains(window) {
                // Recreate the SettingsView to ensure fresh load
                let settingsView = SettingsView(googleClient: googleClient)
                    .background(.clear)
                let hostingController = NSHostingController(rootView: settingsView)
                
                // Update the hosting view in the existing visual effect view
                if let visualEffectView = window.contentView as? NSVisualEffectView {
                    // Remove old subviews
                    visualEffectView.subviews.forEach { $0.removeFromSuperview() }
                    
                    // Add new hosting view
                    hostingController.view.frame = visualEffectView.bounds
                    hostingController.view.autoresizingMask = [.width, .height]
                    hostingController.view.wantsLayer = true
                    hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
                    visualEffectView.addSubview(hostingController.view)
                }
                
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
                return
            }
            
            // Clear stale reference
            settingsWindow = nil
            
            // Create new settings window with glass background
            let settingsView = SettingsView(googleClient: googleClient)
                .background(.clear) // Ensure SwiftUI view is transparent
            let hostingController = NSHostingController(rootView: settingsView)
            
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 700),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = ""
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.isReleasedWhenClosed = false  // Prevent deallocation issues
            window.isMovableByWindowBackground = true
            
            // Create visual effect view as the background
            let visualEffectView = NSVisualEffectView(frame: window.contentView!.bounds)
            visualEffectView.autoresizingMask = [.width, .height]
            visualEffectView.blendingMode = .behindWindow
            visualEffectView.material = .hudWindow
            visualEffectView.state = .active
            
            // Add the hosting view on top of the visual effect
            hostingController.view.frame = visualEffectView.bounds
            hostingController.view.autoresizingMask = [.width, .height]
            hostingController.view.wantsLayer = true
            hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
            
            visualEffectView.addSubview(hostingController.view)
            window.contentView = visualEffectView
            
            // Hide the titlebar separator line
            window.titlebarSeparatorStyle = .none
            
            window.center()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            
            settingsWindow = window
        }

        // DEBUG ACTIONS
        #if DEBUG
        func createFakeEvent(secondsFromNow: Int, durationSeconds: Int = 60, name: String = "Test Meeting") -> GoogleEvent {
            let start = Date().addingTimeInterval(TimeInterval(secondsFromNow))
            let end = start.addingTimeInterval(TimeInterval(durationSeconds))

            let iso = ISO8601DateFormatter()
            
            // Include fake attendees for testing (various response statuses)
            let fakeAttendees = [
                GoogleAttendee(email: "you@example.com", responseStatus: "accepted", self_: true),
                GoogleAttendee(email: "alice.johnson@company.com", responseStatus: "accepted", self_: false),
                GoogleAttendee(email: "bob.smith@company.com", responseStatus: "accepted", self_: false),
                GoogleAttendee(email: "carol.williams@company.com", responseStatus: "tentative", self_: false),
                GoogleAttendee(email: "david.brown@company.com", responseStatus: "declined", self_: false),
                GoogleAttendee(email: "emma.davis@company.com", responseStatus: "accepted", self_: false),
                GoogleAttendee(email: "frank.miller@company.com", responseStatus: "needsAction", self_: false),
                GoogleAttendee(email: "grace.wilson@company.com", responseStatus: "accepted", self_: false),
                GoogleAttendee(email: "henry.taylor@company.com", responseStatus: "declined", self_: false),
                GoogleAttendee(email: "isabella.martinez-rodriguez@company.com", responseStatus: "accepted", self_: false),
                GoogleAttendee(email: "jack.lee@company.com", responseStatus: "tentative", self_: false)
            ]
            
            return GoogleEvent(
                id: UUID().uuidString,
                summary: name,
                start: GoogleEventDateTime(dateTime: iso.string(from: start), date: nil),
                end: GoogleEventDateTime(dateTime: iso.string(from: end), date: nil),
                status: "confirmed",
                htmlLink: nil,
                hangoutLink: "https://meet.google.com/abc-defg-hij",
                eventType: "default",
                attendees: fakeAttendees
            )
        }

        @objc func debugAddNow() {
            // Starts in 2 sec - 0-minute alert triggers when countdown hits 0
            fakeEvents = [createFakeEvent(secondsFromNow: 2)]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugAdd1m() {
            // Starts in 62 sec - 1-minute alert triggers when countdown hits 60 seconds
            fakeEvents = [createFakeEvent(secondsFromNow: 62)]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugAdd5m() {
            // Starts in 302 sec - 5-minute alert triggers when countdown hits 300 seconds
            fakeEvents = [createFakeEvent(secondsFromNow: 302)]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugAdd10m() {
            // Starts in 602 sec - 10-minute alert triggers when countdown hits 600 seconds
            fakeEvents = [createFakeEvent(secondsFromNow: 602)]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugAdd1h() {
            // Starts in 1 hour + 2 sec (3602 sec)
            fakeEvents = [createFakeEvent(secondsFromNow: 3602)]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugAddBackToBack() {
            // 2-min meeting followed by 1-min meeting: first starts in 2 sec, second starts when first ends
            let event1 = createFakeEvent(secondsFromNow: 2, durationSeconds: 120, name: "Meeting 1")
            let event2 = createFakeEvent(secondsFromNow: 122, durationSeconds: 60, name: "Meeting 2")
            fakeEvents = [event1, event2]
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        @objc func debugClear() {
            fakeEvents = []
            lastFetchTime = nil
            alertedThresholds.removeAll()
            checkUpcomingMeetings()
        }
        #endif
    }

// Custom window that handles keyboard events for dismissal and live countdown
class WarningWindow: NSWindow {
    var dismissAction: (() -> Void)?
    var countdownTimer: Timer?
    var autoDismissTimer: Timer?
    var screenChangeObserver: NSObjectProtocol?
    var meetingStartDate: Date?
    var countdownLabel: NSTextField?
    var titleLabel: NSTextField?
    var meetingLink: String?
    
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    
    @objc func openMeetingLink() {
        guard let link = meetingLink, let url = URL(string: link) else { return }
        NSWorkspace.shared.open(url)
        performDismiss() // Dismiss after opening link
    }
    
    func startCountdown(meetingStart: Date) {
        meetingStartDate = meetingStart
        updateCountdown() // Initial update immediately

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateCountdown()
        }
        // Ensure timer runs even during UI operations
        if let timer = countdownTimer {
            RunLoop.main.add(timer, forMode: .common)
        }

        // Auto-dismiss after 5 minutes
        autoDismissTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: false) { [weak self] _ in
            self?.performDismiss()
        }
        if let timer = autoDismissTimer {
            RunLoop.main.add(timer, forMode: .common)
        }

        // Listen for screen configuration changes (dismiss on change)
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreenChange()
        }
    }
    
    func updateCountdown() {
        guard let start = meetingStartDate else { return }
        let timeUntilStart = start.timeIntervalSince(Date())

        if timeUntilStart <= 0 {
            // Meeting has started - show elapsed time
            countdownLabel?.textColor = .systemRed
            titleLabel?.stringValue = "Meeting Started"
            let secondsElapsed = Int(abs(timeUntilStart))
            countdownLabel?.stringValue = String(format: "+%d:%02d", secondsElapsed / 60, secondsElapsed % 60)
        } else {
            // Meeting upcoming - show countdown (ceil so 0.1s displays as "0:01")
            let secondsRemaining = Int(ceil(timeUntilStart))
            countdownLabel?.textColor = secondsRemaining <= 10 ? .systemRed : .labelColor
            titleLabel?.stringValue = "Meeting Starting In"
            if secondsRemaining < 60 {
                countdownLabel?.stringValue = String(format: "0:%02d", secondsRemaining)
            } else {
                countdownLabel?.stringValue = String(format: "%d:%02d", secondsRemaining / 60, secondsRemaining % 60)
            }
        }
    }

    func handleScreenChange() {
        // Screen configuration changed - dismiss the popup
        // This handles cases like display connect/disconnect, resolution change, etc.
        performDismiss()
    }

    func stopCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil

        autoDismissTimer?.invalidate()
        autoDismissTimer = nil

        if let observer = screenChangeObserver {
            NotificationCenter.default.removeObserver(observer)
            screenChangeObserver = nil
        }
    }
    
    @objc func performDismiss() {
        stopCountdown()
        // Defer to next run loop to avoid closing while event is being processed
        DispatchQueue.main.async { [weak self] in
            self?.dismissAction?()
        }
    }
    
    override func keyDown(with event: NSEvent) {
        // Escape (53) or Return (36)
        if event.keyCode == 53 || event.keyCode == 36 {
            performDismiss()
        } else {
            super.keyDown(with: event)
        }
    }
    
    // Handle Escape via cancel operation
    override func cancelOperation(_ sender: Any?) {
        performDismiss()
    }
    }

    import Combine // Needed for sink
