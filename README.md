# MeetingReminder

A lightweight macOS menu bar app that helps you never miss a meeting. It connects to your Google Calendar and shows upcoming meetings with countdown timers, configurable alerts, and fullscreen notifications.

Hack by @jrudelius

![macOS](https://img.shields.io/badge/macOS-26%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/License-Internal-lightgrey)

## Screenshots

**Displays meetings in the menu bar**
<p align="center">
  <img src="screenshots/menu-bar.png" width="400" alt="Menu Bar Dropdown">
</p>

**Customizable**
<p align="center">
  <img src="screenshots/settings.png" width="400" alt="Settings Window">
</p>

**Full screen alerts ensure that you are never late**
<p align="center">
  <img src="screenshots/fullscreen-alert.png" width="600" alt="Fullscreen Alert">
</p>

## Features

- **Menu Bar Countdown** – Shows time remaining until your next meeting with customizable icons
- **Smart Alerts** – Configurable notifications at 15, 10, 5, 1, and 0 minutes before meetings
- **Fullscreen Warnings** – Impossible-to-miss popup for 1-minute and "now" alerts with live countdown
- **Join Meeting Button** – One-click to join Google Meet calls directly from the alert
- **Multi-Calendar Support** – Select which Google calendars to monitor
- **Snooze Mode** – Temporarily disable all alerts with ⌘S
- **Offline Detection** – Automatically retries when network connection is restored
- **Wake from Sleep** – Immediately refreshes after your Mac wakes up
- **Liquid Glass UI** – Modern translucent design following macOS design language
- **Keychan Integration** - OAuth tokens are stored in the system keychain

## Requirements

- **macOS 26 (Tahoe)** or later
- A Google account with Google Calendar

## Installation

### Building from Source

1. Clone the repository:
   ```bash
   git clone git@github.com:Rudelius/MeetingReminder.git
   cd MeetingReminder
   ```

2. Open the Xcode project:
   ```bash
   open MeetingReminder/MeetingReminder.xcodeproj
   ```

3. Build and run (⌘R)

### Google OAuth Setup

The app uses OAuth 2.0 to authenticate with Google Calendar. You need to provide your own OAuth credentials:

To set up OAuth:

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project or select an existing one
3. Enable the **Google Calendar API**
4. Create OAuth 2.0 credentials (**iOS app type** - this avoids needing a client secret)
5. Set the Bundle ID to match your app's bundle identifier
6. The redirect URI will be: `com.googleusercontent.apps.YOUR_CLIENT_ID:/oauth2redirect`
7. Update `GOOGLE_CLIENT_ID` and `GOOGLE_REDIRECT_URI` in `GoogleClient.swift`

## Usage

### First Launch

1. Click the menu bar icon
2. Select **Sign In with Google**
3. Authorize calendar access in the browser
4. The app will start monitoring your calendars

### Menu Bar States
These are the possible states of the menu bar.

| State | Description |
|-------|-------------|
| **Sign In** | Not signed in |
| **Done** | Done for today / No meetings |
| **Upcoming** | Upcoming meeting (shows countdown) |
| **Urgent** | Meeting starting in < 5 minutes (countdown with seconds) |
| **In Progress** | Meeting currently happening |
| **Snoozed** | Alerts temporarily disabled |
| **Offline** | Network error (retrying) |

### Keyboard Shortcuts
After clicking on the menu bar item, keyboard shortcuts can be used.

| Shortcut | Action |
|----------|--------|
| ⌘R | Refresh calendar |
| ⌘S | Toggle snooze mode |
| ⌘G | Open Google Calendar |
| ⌘, | Open settings |
| ⌘Q | Quit |

### Settings

- **General** – Start at login, show meeting name in menu bar, play sounds
- **Calendars** – Select which calendars to monitor
- **Events** – Include declined, tentative, or solo events
- **Reminders** – Toggle individual reminder thresholds (15/10/5/1/0 min), hide fullscreen during events, mute reminders during events

## Project Structure

```
MeetingReminder/
├── MeetingReminderApp.swift  # Main app delegate, menu bar, alerts
├── GoogleClient.swift         # OAuth and Calendar API integration
├── KeychainHelper.swift       # Secure token storage
├── Settings.swift             # AppSettings singleton
├── SettingsView.swift         # SwiftUI settings window
├── Models.swift               # Google Calendar data models
└── Assets.xcassets/           # App icon and menu bar state icons
```

## Development

### Debug Mode

In debug builds, a **Debug** menu is available with options to simulate meetings at various time intervals for testing alerts.

### Adding Custom Icons

Menu bar icons are template images that automatically adapt to light/dark mode. To add or modify:

1. Create a 32x32 PNG with black shapes on transparent background
2. Add to `Assets.xcassets/StateXXX.imageset/icon.png`
3. Ensure `Contents.json` has `"template-rendering-intent": "template"`

## Known Limitations

- Only supports Google Calendar (no Outlook/iCal)
- Only supports one Google account at a time
- Requires network connection to fetch events

## Author

Developed by **Johan Rudelius**

© 2025

