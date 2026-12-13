import Foundation
import Combine
import UIKit

public struct CloudSyncPayload: Codable {
    public var updatedAt: TimeInterval
    public var deviceName: String
    public var tasks: [TaskItem]
    public var dayHighlights: [DayHighlight]
    public var courseBlocks: [CourseBlock]
    public var categories: [TaskCategory]

    enum CodingKeys: String, CodingKey {
        case updatedAt, deviceName, tasks, dayHighlights, courseBlocks, categories
    }

    public init(
        updatedAt: TimeInterval,
        deviceName: String,
        tasks: [TaskItem],
        dayHighlights: [DayHighlight],
        courseBlocks: [CourseBlock],
        categories: [TaskCategory]
    ) {
        self.updatedAt = updatedAt
        self.deviceName = deviceName
        self.tasks = tasks
        self.dayHighlights = dayHighlights
        self.courseBlocks = courseBlocks
        self.categories = categories
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try container.decodeIfPresent(TimeInterval.self, forKey: .updatedAt) ?? 0
        deviceName = try container.decodeIfPresent(String.self, forKey: .deviceName) ?? "Unknown"
        tasks = try container.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        dayHighlights = try container.decodeIfPresent([DayHighlight].self, forKey: .dayHighlights) ?? []
        courseBlocks = try container.decodeIfPresent([CourseBlock].self, forKey: .courseBlocks) ?? []
        categories = try container.decodeIfPresent([TaskCategory].self, forKey: .categories) ?? TaskCategory.defaults
    }
}

public enum CloudSyncState: Equatable {
    case idle
    case syncing
    case success(Date)
    case error(String)
}

public class CloudSyncService: ObservableObject {
    public static let shared = CloudSyncService()

    private let dbURLKey = "TodoList_CloudSync_FirebaseURL_v1"
    private let syncCodeKey = "TodoList_CloudSync_RoomCode_v1"
    private let autoSyncKey = "TodoList_CloudSync_AutoEnabled_v1"
    private let lastSyncTimeKey = "TodoList_CloudSync_LastSyncTime_v1"

    @Published public var firebaseURL: String {
        didSet {
            UserDefaults.standard.set(firebaseURL, forKey: dbURLKey)
        }
    }

    @Published public var syncCode: String {
        didSet {
            UserDefaults.standard.set(syncCode, forKey: syncCodeKey)
        }
    }

    @Published public var autoSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoSyncEnabled, forKey: autoSyncKey)
        }
    }

    @Published public var state: CloudSyncState = .idle
    @Published public var lastSyncDate: Date? = nil

    private let webAppBaseURL = "https://skurashkin2-del.github.io/-/"

    private init() {
        self.firebaseURL = UserDefaults.standard.string(forKey: dbURLKey) ?? ""
        self.syncCode = UserDefaults.standard.string(forKey: syncCodeKey) ?? ""
        self.autoSyncEnabled = UserDefaults.standard.object(forKey: autoSyncKey) as? Bool ?? true
        let savedTime = UserDefaults.standard.double(forKey: lastSyncTimeKey)
        if savedTime > 0 {
            self.lastSyncDate = Date(timeIntervalSince1970: savedTime)
            self.state = .success(Date(timeIntervalSince1970: savedTime))
        }
    }

    public var isConfigured: Bool {
        normalizedDatabaseURL != nil && !sanitizedSyncCode.isEmpty
    }

    public var normalizedDatabaseURL: String? {
        var raw = firebaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if !raw.hasPrefix("http://") && !raw.hasPrefix("https://") {
            raw = "https://\(raw)"
        }
        guard let url = URL(string: raw), let host = url.host, !host.isEmpty else {
            return nil
        }
        let scheme = url.scheme ?? "https"
        return "\(scheme)://\(host)"
    }

    public var sanitizedSyncCode: String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = syncCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .unicodeScalars
            .filter { allowed.contains($0) }
        return String(String.UnicodeScalarView(cleaned))
    }

    public var quickPairWebURL: String? {
        guard let db = normalizedDatabaseURL, !sanitizedSyncCode.isEmpty else { return nil }
        var components = URLComponents(string: webAppBaseURL)
        components?.queryItems = [
            URLQueryItem(name: "db", value: db),
            URLQueryItem(name: "code", value: sanitizedSyncCode)
        ]
        return components?.url?.absoluteString
    }

    public func generateNewSyncCode() {
        let chars = "abcdefghjkmnpqrstuvwxyz23456789"
        let part1 = String((0..<4).compactMap { _ in chars.randomElement() })
        let part2 = String((0..<4).compactMap { _ in chars.randomElement() })
        syncCode = "plan-\(part1)-\(part2)"
    }

    private func endpointURL() -> URL? {
        guard let base = normalizedDatabaseURL else { return nil }
        let code = sanitizedSyncCode
        guard !code.isEmpty else { return nil }
        return URL(string: "\(base)/rooms/\(code).json")
    }

    // MARK: - JSON Coding compatible with JavaScript ISO-8601
    private static let isoFormatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, enc in
            var container = enc.singleValueContainer()
            try container.encode(isoFormatterWithFractional.string(from: date))
        }
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let str = try container.decode(String.self)
            if let d = isoFormatterWithFractional.date(from: str) {
                return d
            }
            if let d = isoFormatterStandard.date(from: str) {
                return d
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO8601 date: \(str)")
        }
        return decoder
    }

    // MARK: - Network Push / Pull
    public func push(payload: CloudSyncPayload, completion: ((Result<Date, Error>) -> Void)? = nil) {
        guard let url = endpointURL() else {
            let err = NSError(domain: "CloudSync", code: 400, userInfo: [NSLocalizedDescriptionKey: "Сначала укажи ссылку Firebase и код пары"])
            DispatchQueue.main.async {
                self.state = .error(err.localizedDescription)
                completion?(.failure(err))
            }
            return
        }

        guard let body = try? Self.makeEncoder().encode(payload) else {
            return
        }

        DispatchQueue.main.async {
            self.state = .syncing
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    self.state = .error(error.localizedDescription)
                    completion?(.failure(error))
                }
                return
            }

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let serverMsg = data.flatMap { String(data: $0, encoding: .utf8) } ?? "HTTP \(http.statusCode)"
                let err = NSError(domain: "CloudSync", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Ошибка Firebase (\(http.statusCode)): \(serverMsg)"])
                DispatchQueue.main.async {
                    self.state = .error(err.localizedDescription)
                    completion?(.failure(err))
                }
                return
            }

            let now = Date()
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: self.lastSyncTimeKey)
            DispatchQueue.main.async {
                self.lastSyncDate = now
                self.state = .success(now)
                completion?(.success(now))
            }
        }.resume()
    }

    public func pull(completion: @escaping (Result<CloudSyncPayload?, Error>) -> Void) {
        guard let url = endpointURL() else {
            let err = NSError(domain: "CloudSync", code: 400, userInfo: [NSLocalizedDescriptionKey: "Сначала укажи ссылку Firebase и код пары"])
            DispatchQueue.main.async {
                self.state = .error(err.localizedDescription)
                completion(.failure(err))
            }
            return
        }

        DispatchQueue.main.async {
            self.state = .syncing
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    self.state = .error(error.localizedDescription)
                    completion(.failure(error))
                }
                return
            }

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let serverMsg = data.flatMap { String(data: $0, encoding: .utf8) } ?? "HTTP \(http.statusCode)"
                let err = NSError(domain: "CloudSync", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Ошибка Firebase (\(http.statusCode)): \(serverMsg)"])
                DispatchQueue.main.async {
                    self.state = .error(err.localizedDescription)
                    completion(.failure(err))
                }
                return
            }

            guard let data = data else {
                DispatchQueue.main.async {
                    completion(.success(nil))
                }
                return
            }

            // Firebase returns literal "null" if the room has no data yet
            let rawText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if rawText == "null" || rawText?.isEmpty == true {
                let now = Date()
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: self.lastSyncTimeKey)
                DispatchQueue.main.async {
                    self.lastSyncDate = now
                    self.state = .success(now)
                    completion(.success(nil))
                }
                return
            }

            do {
                let payload = try Self.makeDecoder().decode(CloudSyncPayload.self, from: data)
                let now = Date()
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: self.lastSyncTimeKey)
                DispatchQueue.main.async {
                    self.lastSyncDate = now
                    self.state = .success(now)
                    completion(.success(payload))
                }
            } catch {
                DispatchQueue.main.async {
                    self.state = .error("Ошибка чтения данных: \(error.localizedDescription)")
                    completion(.failure(error))
                }
            }
        }.resume()
    }
}
