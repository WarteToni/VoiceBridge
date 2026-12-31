import AppKit
import Foundation

@MainActor
public enum SoundFeedback {
    public enum Cue {
        case listenStart
        case translated
        case rescueNeeded
    }

    public static func play(_ cue: Cue, enabled: Bool) {
        guard enabled else { return }
        let name: NSSound.Name
        let volume: Float
        switch cue {
        case .listenStart:
            name = NSSound.Name("Tink")
            volume = 0.16
        case .translated:
            name = NSSound.Name("Pop")
            volume = 0.18
        case .rescueNeeded:
            name = NSSound.Name("Basso")
            volume = 0.14
        }

        if let sound = NSSound(named: name)?.copy() as? NSSound {
            sound.volume = volume
            sound.play()
        }
    }
}
