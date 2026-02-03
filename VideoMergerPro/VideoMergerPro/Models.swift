import Foundation
import UniformTypeIdentifiers

struct MediaItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var url: URL
    var name: String
    var duration: Double // Seconds
    var isLooping: Bool = false
    
    // Helper để lấy định dạng hiển thị thời gian
    var durationString: String {
        let result = Int(duration)
        let m = result / 60
        let s = result % 60
        return String(format: "%02d:%02d", m, s)
    }
}

struct Project: Identifiable, Codable {
    var id = UUID()
    var name: String
    var videoItems: [MediaItem] = []
    var audioItems: [MediaItem] = []
    var targetDurationString: String = "00:05:00" // Default HH:mm:ss
    var isAudioFadeIn: Bool = false
    var outputURL: URL?
    var dateCreated: Date = Date()
}