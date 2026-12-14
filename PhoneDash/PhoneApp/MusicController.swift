import UIKit
import MediaPlayer

/// Controls the iPhone's built-in Music app (songs in the library).
/// Must be used on the main thread.
final class MusicController {
    private var player: MPMusicPlayerController {
        return MPMusicPlayerController.systemMusicPlayer
    }

    var authorized: Bool {
        return MPMediaLibrary.authorizationStatus() == .authorized
    }

    func state() -> MusicState {
        let p = player
        let item = authorized ? p.nowPlayingItem : nil
        let duration = item?.playbackDuration ?? 0
        let position = item == nil ? 0 : p.currentPlaybackTime
        return MusicState(
            title: item?.title,
            artist: item?.artist,
            album: item?.albumTitle,
            playing: p.playbackState == .playing,
            duration: duration.isFinite ? duration : 0,      // NaN breaks JSON
            position: position.isFinite ? position : 0,
            itemId: item?.persistentID ?? 0,
            authorized: authorized)
    }

    func artwork() -> Data? {
        guard authorized,
              let art = player.nowPlayingItem?.artwork,
              let image = art.image(at: CGSize(width: 400, height: 400)) else { return nil }
        return image.jpegData(compressionQuality: 0.75)
    }

    func command(_ command: String) {
        let p = player
        switch command {
        case "toggle":
            if p.playbackState == .playing {
                p.pause()
            } else {
                p.play()
            }
        case "next":
            p.skipToNextItem()
        case "prev":
            if p.currentPlaybackTime.isFinite && p.currentPlaybackTime > 3 {
                p.skipToBeginning()
            } else {
                p.skipToPreviousItem()
            }
        case "shuffleAll":
            guard authorized else { return }
            p.setQueue(with: MPMediaQuery.songs())
            p.shuffleMode = .songs
            p.play()
        default:
            break
        }
    }
}
