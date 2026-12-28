import AVKit
import SwiftUI

struct VideoPlayerSheet: View {
    let title: String
    let fileURL: URL
    let palette: AppPalette
    let l10n: L10n
    let onDismiss: () -> Void

    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let player = player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(l10n.actionClose) {
                        player?.pause()
                        onDismiss()
                    }
                }
            }
        }
        .onAppear {
            let avPlayer = AVPlayer(url: fileURL)
            self.player = avPlayer
            avPlayer.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}
