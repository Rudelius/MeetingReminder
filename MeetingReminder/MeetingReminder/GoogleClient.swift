import Foundation
import Combine
import AuthenticationServices
import AppKit

// MARK: - Configuration
let GOOGLE_CLIENT_ID = "YOUR_CLIENT_ID.apps.googleusercontent.com"
let GOOGLE_REDIRECT_URI = "com.googleusercontent.apps.YOUR_CLIENT_ID:/oauth2redirect"

class GoogleClient: NSObject, ObservableObject {
    @Published var isAuthenticated = false
    @Published var errorMessage: String?
    
    private let authURL = "https://accounts.google.com/o/oauth2/v2/auth"
    private let tokenURL = "https://oauth2.googleapis.com/token"
    private let scope = "https://www.googleapis.com/auth/calendar.readonly"
    
    private var accessToken: String?
    private var refreshToken: String?
    
    override init() {
        super.init()
        loadTokens()
    }
    
    private func loadTokens() {
        accessToken = KeychainHelper.standard.readString(account: "accessToken")
        refreshToken = KeychainHelper.standard.readString(account: "refreshToken")
        
        if accessToken != nil {
            isAuthenticated = true
        }
    }
    
    // MARK: - Authentication
    
    func signIn() {
        guard let url = URL(string: "\(authURL)?client_id=\(GOOGLE_CLIENT_ID)&redirect_uri=\(GOOGLE_REDIRECT_URI)&response_type=code&scope=\(scope)&access_type=offline&prompt=consent") else { return }
        
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: String(GOOGLE_REDIRECT_URI.split(separator: ":").first ?? "")) { callbackURL, error in
            if let error = error {
                DispatchQueue.main.async { self.errorMessage = "Auth error: \(error.localizedDescription)" }
                return
            }
            
            guard let callbackURL = callbackURL,
                  let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: true),
                  let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                DispatchQueue.main.async { self.errorMessage = "No code found in callback" }
                return
            }
            
            self.exchangeCodeForToken(code: code)
        }
        
        session.presentationContextProvider = self
        session.start()
    }
    
    private func exchangeCodeForToken(code: String) {
        guard let url = URL(string: tokenURL) else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let bodyParams = "code=\(code)&client_id=\(GOOGLE_CLIENT_ID)&redirect_uri=\(GOOGLE_REDIRECT_URI)&grant_type=authorization_code"
        request.httpBody = bodyParams.data(using: .utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        print("Swapping code for token...")
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data = data, error == nil else {
                print("Network error swapping token: \(error?.localizedDescription ?? "Unknown")")
                return
            }
            
            do {
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let token = json["access_token"] as? String {
                    
                    let refresh = json["refresh_token"] as? String
                    
                    DispatchQueue.main.async {
                        self.saveTokens(access: token, refresh: refresh)
                        self.isAuthenticated = true
                        print("Successfully authenticated!")
                    }
                } else {
                    print("Failed to parse token response: \(String(data: data, encoding: .utf8) ?? "")")
                }
            }
            catch {
                print("Token parsing error: \(error)")
            }
        }.resume()
    }
    
    private func saveTokens(access: String, refresh: String?) {
        self.accessToken = access
        KeychainHelper.standard.save(access, account: "accessToken")
        
        if let refresh = refresh {
            self.refreshToken = refresh
            KeychainHelper.standard.save(refresh, account: "refreshToken")
        }
    }
    
    func signOut() {
        accessToken = nil
        refreshToken = nil
        isAuthenticated = false
        KeychainHelper.standard.delete(account: "accessToken")
        KeychainHelper.standard.delete(account: "refreshToken")
    }
    
    // MARK: - Token Refresh
    
    private func refreshAccessToken(completion: @escaping (Bool) -> Void) {
        guard let refresh = refreshToken, let url = URL(string: tokenURL) else {
            completion(false)
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let bodyParams = "client_id=\(GOOGLE_CLIENT_ID)&refresh_token=\(refresh)&grant_type=refresh_token"
        request.httpBody = bodyParams.data(using: .utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        print("Refreshing token...")
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            guard let data = data, error == nil else {
                completion(false)
                return
            }
            
            do {
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let newToken = json["access_token"] as? String {
                    DispatchQueue.main.async {
                        self.accessToken = newToken
                        KeychainHelper.standard.save(newToken, account: "accessToken")
                        print("Token refreshed!")
                        completion(true)
                    }
                } else {
                    print("Refresh failed: \(String(data: data, encoding: .utf8) ?? "")")
                    completion(false)
                }
            } catch {
                completion(false)
            }
        }.resume()
    }
    
    // MARK: - API Calls
    
    func fetchCalendarList(retry: Bool = true, completion: @escaping (Result<[GoogleCalendarListEntry], Error>) -> Void) {
        guard let token = accessToken else {
            completion(.failure(NSError(domain: "GoogleClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])))
            return
        }
        
        let urlString = "https://www.googleapis.com/calendar/v3/users/me/calendarList"
        guard let url = URL(string: urlString) else {
            completion(.failure(NSError(domain: "GoogleClient", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid URL"])))
            return
        }
        
        var request = URLRequest(url: url)
        request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 401 {
                if retry {
                    self.refreshAccessToken { success in
                        if success {
                            self.fetchCalendarList(retry: false, completion: completion)
                        } else {
                            DispatchQueue.main.async { self.signOut() }
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        completion(.failure(NSError(domain: "GoogleClient", code: 401, userInfo: [NSLocalizedDescriptionKey: "Authentication failed"])))
                    }
                }
                return
            }
            
            if let error = error {
                print("Calendar List API Error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
                return
            }
            
            guard let data = data else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "GoogleClient", code: -3, userInfo: [NSLocalizedDescriptionKey: "No data received"])))
                }
                return
            }
            
            DispatchQueue.main.async {
                do {
                    let response = try JSONDecoder().decode(GoogleCalendarListResponse.self, from: data)
                    print("DEBUG: Found \(response.items.count) calendars")
                    completion(.success(response.items))
                } catch {
                    print("Calendar List JSON Error: \(error)")
                    completion(.failure(error))
                }
            }
        }.resume()
    }
    
    func fetchUpcomingEvents(retry: Bool = true, completion: @escaping (Result<[GoogleEvent], Error>) -> Void) {
        guard let token = accessToken else {
            completion(.failure(NSError(domain: "GoogleClient", code: -1, userInfo: [NSLocalizedDescriptionKey: "Not authenticated"])))
            return
        }
        
        // Get selected calendars from settings, default to primary
        let selectedCalendars = AppSettings.shared.selectedCalendarIds
        let calendarIds = selectedCalendars.isEmpty ? ["primary"] : Array(selectedCalendars)
        
        let now = ISO8601DateFormatter().string(from: Date())
        var allEvents: [GoogleEvent] = []
        var networkError: Error?
        let group = DispatchGroup()
        
        for calendarId in calendarIds {
            group.enter()
            let encodedId = calendarId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? calendarId
            let urlString = "https://www.googleapis.com/calendar/v3/calendars/\(encodedId)/events?timeMin=\(now)&singleEvents=true&orderBy=startTime&maxResults=10"
            
            guard let url = URL(string: urlString) else {
                group.leave()
                continue
            }
            
            var request = URLRequest(url: url)
            request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            
            URLSession.shared.dataTask(with: request) { data, response, error in
                defer { group.leave() }
                
                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 401 {
                    if retry {
                        self.refreshAccessToken { success in
                            if success {
                                self.fetchUpcomingEvents(retry: false, completion: completion)
                            } else {
                                DispatchQueue.main.async { self.signOut() }
                            }
                        }
                    }
                    return
                }
                
                if let error = error {
                    networkError = error
                    print("Network error fetching calendar \(calendarId): \(error.localizedDescription)")
                    return
                }
                
                guard let data = data else {
                    networkError = NSError(domain: "GoogleClient", code: -2, userInfo: [NSLocalizedDescriptionKey: "No data received"])
                    return
                }
                
                DispatchQueue.main.async {
                    do {
                        let response = try JSONDecoder().decode(GoogleEventListResponse.self, from: data)
                        allEvents.append(contentsOf: response.items)
                    } catch {
                        print("JSON Error for calendar \(calendarId): \(error)")
                    }
                }
            }.resume()
        }
        
        group.notify(queue: .main) {
            // If we had a network error and got no events, report failure
            if let error = networkError, allEvents.isEmpty {
                completion(.failure(error))
                return
            }
            
            // Sort all events by start time
            let sorted = allEvents.sorted {
                ($0.start?.dateValue ?? Date.distantFuture) < ($1.start?.dateValue ?? Date.distantFuture)
            }
            print("DEBUG: API returned \(sorted.count) events from \(calendarIds.count) calendars")
            completion(.success(sorted))
        }
    }
}

extension GoogleClient: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        if let window = NSApp.windows.first {
            return window
        }
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: false)
        window.center()
        return window
    }
}
