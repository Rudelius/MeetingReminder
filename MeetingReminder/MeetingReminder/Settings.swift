import Foundation
import Combine
import AppKit
import ServiceManagement

class AppSettings: ObservableObject {
    static let shared = AppSettings()
    
    private let selectedCalendarsKey = "selectedCalendarIds"
    private let soundEnabledKey = "soundEnabled"
    private let includeDeclinedEventsKey = "includeDeclinedEvents"
    private let includeTentativeEventsKey = "includeTentativeEvents"
    private let includeSoloEventsKey = "includeSoloEvents"
    private let showMeetingInfoInMenuBarKey = "showMeetingInfoInMenuBar"
    private let showMeetingNameInMenuBarKey = "showMeetingNameInMenuBar"
    private let show15MinReminderKey = "show15MinReminder"
    private let show10MinReminderKey = "show10MinReminder"
    private let show5MinReminderKey = "show5MinReminder"
    private let show1MinReminderKey = "show1MinReminder"
    private let show0MinReminderKey = "show0MinReminder"
    private let hideFullscreenDuringEventsKey = "hideFullscreenDuringEvents"
    private let muteRemindersDuringEventsKey = "muteRemindersDuringEvents"
    
    @Published var selectedCalendarIds: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(selectedCalendarIds), forKey: selectedCalendarsKey)
        }
    }
    
    @Published var soundEnabled: Bool {
        didSet {
            UserDefaults.standard.set(soundEnabled, forKey: soundEnabledKey)
        }
    }
    
    @Published var launchAtLogin: Bool {
        didSet {
            setLaunchAtLogin(launchAtLogin)
        }
    }
    
    @Published var includeDeclinedEvents: Bool {
        didSet {
            UserDefaults.standard.set(includeDeclinedEvents, forKey: includeDeclinedEventsKey)
        }
    }
    
    @Published var includeTentativeEvents: Bool {
        didSet {
            UserDefaults.standard.set(includeTentativeEvents, forKey: includeTentativeEventsKey)
        }
    }
    
    @Published var includeSoloEvents: Bool {
        didSet {
            UserDefaults.standard.set(includeSoloEvents, forKey: includeSoloEventsKey)
        }
    }
    
    @Published var showMeetingInfoInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showMeetingInfoInMenuBar, forKey: showMeetingInfoInMenuBarKey)
            // Turn off meeting name display when meeting info is hidden
            if !showMeetingInfoInMenuBar {
                showMeetingNameInMenuBar = false
            }
        }
    }
    
    @Published var showMeetingNameInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(showMeetingNameInMenuBar, forKey: showMeetingNameInMenuBarKey)
        }
    }
    
    @Published var show15MinReminder: Bool {
        didSet {
            UserDefaults.standard.set(show15MinReminder, forKey: show15MinReminderKey)
        }
    }
    
    @Published var show10MinReminder: Bool {
        didSet {
            UserDefaults.standard.set(show10MinReminder, forKey: show10MinReminderKey)
        }
    }
    
    @Published var show5MinReminder: Bool {
        didSet {
            UserDefaults.standard.set(show5MinReminder, forKey: show5MinReminderKey)
        }
    }
    
    @Published var show1MinReminder: Bool {
        didSet {
            UserDefaults.standard.set(show1MinReminder, forKey: show1MinReminderKey)
        }
    }
    
    @Published var show0MinReminder: Bool {
        didSet {
            UserDefaults.standard.set(show0MinReminder, forKey: show0MinReminderKey)
        }
    }
    
    @Published var hideFullscreenDuringEvents: Bool {
        didSet {
            UserDefaults.standard.set(hideFullscreenDuringEvents, forKey: hideFullscreenDuringEventsKey)
        }
    }
    
    @Published var muteRemindersDuringEvents: Bool {
        didSet {
            UserDefaults.standard.set(muteRemindersDuringEvents, forKey: muteRemindersDuringEventsKey)
            // Turn off fullscreen setting when all reminders are muted (it's irrelevant)
            if muteRemindersDuringEvents {
                hideFullscreenDuringEvents = false
            }
        }
    }
    
    private init() {
        let savedCalendars = UserDefaults.standard.stringArray(forKey: selectedCalendarsKey) ?? []
        self.selectedCalendarIds = Set(savedCalendars)
        self.soundEnabled = UserDefaults.standard.object(forKey: soundEnabledKey) as? Bool ?? true
        self.includeDeclinedEvents = UserDefaults.standard.object(forKey: includeDeclinedEventsKey) as? Bool ?? false
        self.includeTentativeEvents = UserDefaults.standard.object(forKey: includeTentativeEventsKey) as? Bool ?? false
        self.includeSoloEvents = UserDefaults.standard.object(forKey: includeSoloEventsKey) as? Bool ?? true
        self.showMeetingInfoInMenuBar = UserDefaults.standard.object(forKey: showMeetingInfoInMenuBarKey) as? Bool ?? true
        self.showMeetingNameInMenuBar = UserDefaults.standard.object(forKey: showMeetingNameInMenuBarKey) as? Bool ?? true
        
        // Reminder settings (15min defaults to false, others default to true for existing behavior)
        self.show15MinReminder = UserDefaults.standard.object(forKey: show15MinReminderKey) as? Bool ?? false
        self.show10MinReminder = UserDefaults.standard.object(forKey: show10MinReminderKey) as? Bool ?? true
        self.show5MinReminder = UserDefaults.standard.object(forKey: show5MinReminderKey) as? Bool ?? true
        self.show1MinReminder = UserDefaults.standard.object(forKey: show1MinReminderKey) as? Bool ?? true
        self.show0MinReminder = UserDefaults.standard.object(forKey: show0MinReminderKey) as? Bool ?? true
        
        // In-event reminder behavior
        self.hideFullscreenDuringEvents = UserDefaults.standard.object(forKey: hideFullscreenDuringEventsKey) as? Bool ?? true
        self.muteRemindersDuringEvents = UserDefaults.standard.object(forKey: muteRemindersDuringEventsKey) as? Bool ?? false
        
        // Check current launch at login status
        if #available(macOS 13.0, *) {
            self.launchAtLogin = SMAppService.mainApp.status == .enabled
        } else {
            self.launchAtLogin = false
        }
    }
    
    private func setLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("Failed to \(enabled ? "enable" : "disable") launch at login: \(error)")
            }
        }
    }
    
    func toggleCalendar(_ id: String) {
        if selectedCalendarIds.contains(id) {
            selectedCalendarIds.remove(id)
        } else {
            selectedCalendarIds.insert(id)
        }
    }
    
    func playAlertSound() {
        guard soundEnabled else { return }
        
        // Try to play custom sound file first (supports: aiff, wav, mp3, m4a, caf)
        // Add your sound file to the project and name it "alert" with appropriate extension
        let supportedExtensions = ["aiff", "wav", "mp3", "m4a", "caf"]
        
        for ext in supportedExtensions {
            if let soundURL = Bundle.main.url(forResource: "alert", withExtension: ext) {
                if let sound = NSSound(contentsOf: soundURL, byReference: true) {
                    sound.play()
                    return
                }
            }
        }
        
        // Fallback to system sound if no custom sound found
        NSSound.beep()
    }
}

