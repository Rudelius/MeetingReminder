import Foundation

struct GoogleCalendarListResponse: Codable {
    let items: [GoogleCalendarListEntry]
}

struct GoogleCalendarListEntry: Codable {
    let id: String
    let summary: String
    let primary: Bool?
}

struct GoogleEventListResponse: Codable {
    let items: [GoogleEvent]
}

struct GoogleEvent: Codable {
    let id: String
    let summary: String?
    let start: GoogleEventDateTime?
    let end: GoogleEventDateTime?
    let status: String?
    let htmlLink: String?
    let hangoutLink: String? // Google Meet link
    let eventType: String? // "default", "workingLocation", "outOfOffice", etc.
    let attendees: [GoogleAttendee]?
    
    /// Returns the best meeting link available (Google Meet preferred, falls back to calendar link)
    var meetingLink: String? {
        hangoutLink ?? htmlLink
    }
}

struct GoogleAttendee: Codable {
    let email: String?
    let responseStatus: String?  // "needsAction", "declined", "tentative", "accepted"
    let self_: Bool?  // true if this is the authenticated user
    
    enum CodingKeys: String, CodingKey {
        case email, responseStatus
        case self_ = "self"
    }
}

struct GoogleEventDateTime: Codable {
    let dateTime: String? // ISO 8601
    let date: String?     // YYYY-MM-DD (All day)
    
    var dateValue: Date? {
        if let dateTime = dateTime {
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: dateTime) {
                return date
            }
            // Fallback for fractional seconds
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter.date(from: dateTime)
        }
        // Handle all-day events (simple date parsing)
        if let date = date {
            let simpleFormatter = DateFormatter()
            simpleFormatter.dateFormat = "yyyy-MM-dd"
            return simpleFormatter.date(from: date)
        }
        return nil
    }
}

