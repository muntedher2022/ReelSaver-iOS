import AVFoundation
import Foundation

/// Native AVFoundation passthrough muxer combining adaptive H.264 video + AAC audio into a single MP4.
enum AvFoundationMuxer {
    static func mux(videoURL: URL, audioURL: URL, outputURL: URL) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)

        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
        guard let sourceVideo = videoTracks.first, let sourceAudio = audioTracks.first else {
            throw AppError.storageError
        }

        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let preferredTransform = try await sourceVideo.load(.preferredTransform)

        guard let compVideo = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ),
        let compAudio = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw AppError.storageError
        }

        let videoRange = CMTimeRange(start: .zero, duration: videoDuration)
        let audioRange = CMTimeRange(start: .zero, duration: min(videoDuration, audioDuration))

        try compVideo.insertTimeRange(videoRange, of: sourceVideo, at: .zero)
        compVideo.preferredTransform = preferredTransform
        try compAudio.insertTimeRange(audioRange, of: sourceAudio, at: .zero)

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        guard let exporter = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetPassthrough
        ) else {
            throw AppError.storageError
        }

        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true

        await exporter.export()
        if exporter.status != .completed {
            throw exporter.error ?? AppError.storageError
        }
    }
}
