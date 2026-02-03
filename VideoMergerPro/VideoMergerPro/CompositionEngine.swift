import AVFoundation
import AppKit
import Combine // Đã thêm thư viện thiếu

class CompositionEngine: ObservableObject {
    @Published var exportProgress: Float = 0.0
    @Published var isExporting: Bool = false
    @Published var errorMessage: String?
    
    // Biến lưu session hiện tại để có thể huỷ
    private var currentExportSession: AVAssetExportSession?
    
    func cancelExport() {
        guard let session = currentExportSession else { return }
        session.cancelExport()
        DispatchQueue.main.async {
            self.isExporting = false
            self.exportProgress = 0.0
            self.errorMessage = "Đã huỷ quá trình xuất video."
        }
    }
    
    func calculateTargetDuration(project: Project) -> CMTime {
        func totalDuration(items: [MediaItem]) -> Double {
            items.filter { !$0.isLooping }.reduce(0) { $0 + $1.duration }
        }
        
        let hasVideoLoop = project.videoItems.last?.isLooping ?? false
        let hasAudioLoop = project.audioItems.last?.isLooping ?? false
        
        let userTimeParts = project.targetDurationString.split(separator: ":").map { Double($0) ?? 0 }
        // Fix crash nếu user nhập sai định dạng
        let h = userTimeParts.count > 0 ? userTimeParts[0] : 0
        let m = userTimeParts.count > 1 ? userTimeParts[1] : 0
        let s = userTimeParts.count > 2 ? userTimeParts[2] : 0
        
        let userDurationSeconds = (h * 3600) + (m * 60) + s
        let userDuration = CMTime(seconds: userDurationSeconds, preferredTimescale: 600)
        
        if hasVideoLoop && hasAudioLoop { return userDuration }
        
        let videoTotal = totalDuration(items: project.videoItems)
        let audioTotal = totalDuration(items: project.audioItems)
        
        if hasVideoLoop && !hasAudioLoop { return CMTime(seconds: audioTotal, preferredTimescale: 600) }
        if !hasVideoLoop && hasAudioLoop { return CMTime(seconds: videoTotal, preferredTimescale: 600) }
        
        if project.audioItems.isEmpty { return CMTime(seconds: videoTotal, preferredTimescale: 600) }
        if project.videoItems.isEmpty { return CMTime(seconds: audioTotal, preferredTimescale: 600) }
        
        return CMTime(seconds: min(videoTotal, audioTotal), preferredTimescale: 600)
    }
    
    func exportVideo(project: Project, outputURL: URL) {
        self.isExporting = true
        self.exportProgress = 0.0
        self.errorMessage = nil
        
        let mixComposition = AVMutableComposition()
        let finalDuration = calculateTargetDuration(project: project)
        
        // 1. Setup Video Track
        if let videoTrack = mixComposition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            var currentTime = CMTime.zero
            
            for item in project.videoItems {
                if item.isLooping { continue }
                let asset = AVAsset(url: item.url)
                if let assetTrack = asset.tracks(withMediaType: .video).first {
                    do {
                        try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: asset.duration), of: assetTrack, at: currentTime)
                        currentTime = CMTimeAdd(currentTime, asset.duration)
                    } catch { print("Error video: \(error)") }
                }
            }
            
            if let lastItem = project.videoItems.last, lastItem.isLooping {
                let asset = AVAsset(url: lastItem.url)
                if let assetTrack = asset.tracks(withMediaType: .video).first {
                    while currentTime < finalDuration {
                        let remaining = finalDuration - currentTime
                        let durationToInsert = min(asset.duration, remaining)
                        if durationToInsert.seconds <= 0 { break }
                        do {
                            try videoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: durationToInsert), of: assetTrack, at: currentTime)
                            currentTime = CMTimeAdd(currentTime, durationToInsert)
                        } catch { break }
                    }
                }
            }
        }
        
        // 2. Setup Audio Track
        let audioParams = AVMutableAudioMixInputParameters()
        if let audioTrack = mixComposition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            var currentTime = CMTime.zero
            
            for item in project.audioItems {
                if item.isLooping { continue }
                let asset = AVAsset(url: item.url)
                if let assetTrack = asset.tracks(withMediaType: .audio).first {
                    do {
                        try audioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: asset.duration), of: assetTrack, at: currentTime)
                        currentTime = CMTimeAdd(currentTime, asset.duration)
                    } catch { print("Error audio: \(error)") }
                }
            }
            
            if let lastItem = project.audioItems.last, lastItem.isLooping {
                let asset = AVAsset(url: lastItem.url)
                if let assetTrack = asset.tracks(withMediaType: .audio).first {
                    while currentTime < finalDuration {
                        let remaining = finalDuration - currentTime
                        let durationToInsert = min(asset.duration, remaining)
                        if durationToInsert.seconds <= 0 { break }
                        do {
                            try audioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: durationToInsert), of: assetTrack, at: currentTime)
                            currentTime = CMTimeAdd(currentTime, durationToInsert)
                        } catch { break }
                    }
                }
            }
            
            if project.isAudioFadeIn {
                audioParams.trackID = audioTrack.trackID
                let fadeDuration = CMTime(seconds: 5, preferredTimescale: 600)
                audioParams.setVolumeRamp(fromStartVolume: 0.0, toEndVolume: 1.0, timeRange: CMTimeRange(start: .zero, duration: fadeDuration))
                audioParams.setVolume(1.0, at: fadeDuration)
            }
        }
        
        let audioMix = AVMutableAudioMix()
        if project.isAudioFadeIn {
            audioMix.inputParameters = [audioParams]
        }
        
        // 3. Export
        guard let exportSession = AVAssetExportSession(asset: mixComposition, presetName: AVAssetExportPresetHighestQuality) else {
            self.errorMessage = "Cannot create export session"
            self.isExporting = false
            return
        }
        
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.audioMix = project.isAudioFadeIn ? audioMix : nil
        
        // Gán vào biến global để có thể huỷ
        self.currentExportSession = exportSession
        
        let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            self.exportProgress = exportSession.progress
        }
        
        exportSession.exportAsynchronously {
            timer.invalidate()
            DispatchQueue.main.async {
                // Chỉ xử lý nếu chưa bị huỷ
                if self.isExporting {
                    self.isExporting = false
                    if exportSession.status == .completed {
                        NSWorkspace.shared.activateFileViewerSelecting([outputURL])
                    } else if let err = exportSession.error {
                        self.errorMessage = err.localizedDescription
                    }
                }
            }
        }
    }
}
