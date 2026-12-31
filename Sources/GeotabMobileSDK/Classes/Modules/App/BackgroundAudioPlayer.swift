import AVFoundation
import CoreLocation

protocol BackgroundAudioPlayback: AnyObject {
    var isPlaying: Bool { get }
    func play() -> Bool
    func pause()
}

extension AVAudioPlayer: BackgroundAudioPlayback {}

class BackgroundAudioPlayer: NSObject, BackgroundAudioPlaying {
    private lazy var audioPlayer = makeAudioPlayer()
    private weak var appModule: AppModule?
    private weak var audioSession: AVAudioSession?
    private let audioQueue: DispatchQueue
    private let makeAudioPlayer: () -> (any BackgroundAudioPlayback)?
    
    init(appModule: AppModule,
         audioQueue: DispatchQueue = DispatchQueue(label: "com.geotab.mobile.sdk.backgroundAudio", qos: .utility),
         makeAudioPlayer: @escaping () -> (any BackgroundAudioPlayback)? = BackgroundAudioPlayer.makeDefaultAudioPlayer) {
        self.appModule = appModule
        self.audioQueue = audioQueue
        self.makeAudioPlayer = makeAudioPlayer
    }

    private static func makeDefaultAudioPlayer() -> (any BackgroundAudioPlayback)? {
        guard let beepURL = Bundle.module.url(forResource: "appbeep", withExtension: "wav"),
              let audioPlayer = try? AVAudioPlayer(contentsOf: beepURL, fileTypeHint: AVFileType.wav.rawValue) else {
            return nil
        }
        audioPlayer.volume = 0
        audioPlayer.numberOfLoops = -1
        return audioPlayer
    }
    
    private func configureAudioSession() throws {
        
        guard audioPlayer != nil else {
            throw GeotabDriveErrors.AppModuleError(error: "init Audio Player failed")
        }
        
        audioSession = AVAudioSession.sharedInstance()
        try audioSession?.setActive(false)
        try audioSession?.setCategory(AVAudioSession.Category.playback, options: AVAudioSession.CategoryOptions.mixWithOthers)  // AVAudioSessionCategoryPlayback
        try audioSession?.setActive(true)
        
        NotificationCenter.default.addObserver(self, selector: #selector(audioSessionInterrupt), name: AVAudioSession.interruptionNotification, object: nil)
    }
    
    @objc
    func audioSessionInterrupt() {
        guard let audioPlayer else {
            appModule?.fireBackgroundFailureEvent(error: "Keep alive initialization failed")
            return
        }
        appModule?.fireBackgroundChangedEvent(background: true)
        audioQueue.async {
            _ = audioPlayer.play()
        }
    }
    
    func play() -> Bool {
        let keepAliveMode = DriveSdkConfig.backgroundAudioKeepAliveMode
        guard keepAliveMode == .always ||
                (keepAliveMode == .whenNecessary && !CLLocationManager.isAuthorizedForAlways()) else {
            try? audioSession?.setActive(false)
            return true
        }
        
        guard let audioPlayer else {
            appModule?.fireBackgroundFailureEvent(error: "Keep alive initialization failed")
            return false
        }
        
        if audioSession == nil {
            do {
                try configureAudioSession()
            } catch {
                var errorDescription = "Keep alive initialization failed"
                if let geotabError = error as? GeotabDriveErrors,
                   let desc = geotabError.errorDescription {
                    errorDescription = desc
                }
                appModule?.fireBackgroundFailureEvent(error: errorDescription)
                return false
            }
        }
        return audioPlayer.play()
    }

    var isPlaying: Bool {
        guard let audioPlayer else {
            return false
        }
        return audioPlayer.isPlaying
    }
    
    func stop() {
        audioPlayer?.pause()
    }
}
