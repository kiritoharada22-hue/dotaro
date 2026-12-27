import AVFoundation
import Foundation
import MediaPlayer

/// Native iOS Focus Audio Engine:
/// 1. Offline generative Ambient soundscapes (`rain`, `brown`, `drone`) via
///    `AVAudioEngine` + `AVAudioSourceNode` using explicit safe PCM format (zero 0Hz/0ch crashes).
/// 2. 24/7 Commercial-Free Focus Radio & Direct Stream / Local File player via
///    `AVPlayer` + `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` (real Lock Screen & AirPods controls!).
/// 3. Full `AVAudioSession` interruption (phone calls) & route-change (AirPods unplug) recovery
///    plus real asynchronous playback/error state callbacks back to Flutter.
final class DotaroAudioEngine {
  static let shared = DotaroAudioEngine()

  var onStreamStateChanged: ((String) -> Void)?

  private var audioEngine: AVAudioEngine?
  private var sourceNode: AVAudioSourceNode?
  private var activeAmbientMode: String?
  private var ambientVolume: Float = 0.55

  private var streamPlayer: AVPlayer?
  private var itemStatusObservation: NSKeyValueObservation?
  private var timeControlObservation: NSKeyValueObservation?
  private var streamVolume: Float = 0.72
  private var currentStreamTitle: String = "Dotaro Radio"
  private var currentStreamIsLive: Bool = true
  private var wasAmbientRunningBeforeInterrupt: Bool = false
  private var wasStreamPlayingBeforeInterrupt: Bool = false
  private var observersRegistered: Bool = false

  // Synthesis state protected on render thread
  private var noiseState: Double = 0.0
  private var phase1: Double = 0.0
  private var phase2: Double = 0.0
  private var phase3: Double = 0.0
  private var rngState: UInt64 = 0x5DEECE66D

  private init() {
    registerSessionAndRemoteControls()
  }

  private func registerSessionAndRemoteControls() {
    guard !observersRegistered else { return }
    observersRegistered = true

    NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main
    ) { [weak self] notif in
      self?.handleAudioInterruption(notif)
    }

    NotificationCenter.default.addObserver(
      forName: AVAudioSession.routeChangeNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main
    ) { [weak self] notif in
      self?.handleRouteChange(notif)
    }

    let cc = MPRemoteCommandCenter.shared()
    cc.playCommand.isEnabled = true
    cc.playCommand.addTarget { [weak self] _ in
      guard let self = self, let player = self.streamPlayer else { return .commandFailed }
      self.configureAudioSession()
      player.play()
      self.updateNowPlaying(rate: 1.0)
      self.onStreamStateChanged?("playing")
      return .success
    }

    cc.pauseCommand.isEnabled = true
    cc.pauseCommand.addTarget { [weak self] _ in
      guard let self = self, let player = self.streamPlayer else { return .commandFailed }
      player.pause()
      self.updateNowPlaying(rate: 0.0)
      self.onStreamStateChanged?("paused")
      return .success
    }

    cc.togglePlayPauseCommand.isEnabled = true
    cc.togglePlayPauseCommand.addTarget { [weak self] _ in
      guard let self = self, let player = self.streamPlayer else { return .commandFailed }
      if player.timeControlStatus == .playing {
        player.pause()
        self.updateNowPlaying(rate: 0.0)
        self.onStreamStateChanged?("paused")
      } else {
        self.configureAudioSession()
        player.play()
        self.updateNowPlaying(rate: 1.0)
        self.onStreamStateChanged?("playing")
      }
      return .success
    }

    cc.stopCommand.isEnabled = true
    cc.stopCommand.addTarget { [weak self] _ in
      self?.stopStream()
      self?.onStreamStateChanged?("paused")
      return .success
    }
  }

  private func handleAudioInterruption(_ notif: Notification) {
    guard let info = notif.userInfo,
          let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
      return
    }
    if type == .began {
      wasAmbientRunningBeforeInterrupt = (activeAmbientMode != nil && audioEngine?.isRunning == true)
      wasStreamPlayingBeforeInterrupt = (streamPlayer?.timeControlStatus == .playing)
      audioEngine?.pause()
      streamPlayer?.pause()
      if wasStreamPlayingBeforeInterrupt {
        updateNowPlaying(rate: 0.0)
        onStreamStateChanged?("paused")
      }
    } else if type == .ended {
      let rawOpts = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let opts = AVAudioSession.InterruptionOptions(rawValue: rawOpts)
      if opts.contains(.shouldResume) {
        configureAudioSession()
        if wasAmbientRunningBeforeInterrupt, let mode = activeAmbientMode {
          startAmbient(mode: mode, volume: Double(ambientVolume))
        }
        if wasStreamPlayingBeforeInterrupt, let player = streamPlayer {
          player.play()
          updateNowPlaying(rate: 1.0)
          onStreamStateChanged?("playing")
        }
      }
      wasAmbientRunningBeforeInterrupt = false
      wasStreamPlayingBeforeInterrupt = false
    }
  }

  private func handleRouteChange(_ notif: Notification) {
    guard let info = notif.userInfo,
          let rawReason = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else {
      return
    }
    if reason == .oldDeviceUnavailable {
      // Headphones / AirPods unplugged: pause active radio cleanly per Apple HIG
      if let player = streamPlayer, player.timeControlStatus == .playing {
        player.pause()
        updateNowPlaying(rate: 0.0)
        onStreamStateChanged?("paused")
      }
    }
  }

  private func configureAudioSession() {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      try session.setActive(true)
    } catch {
      // Keep non-fatal on simulator / restricted session
    }
  }

  private func nextRandom() -> Double {
    rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
    let bits = (rngState >> 33) & 0x7FFFFFFF
    return (Double(bits) / Double(0x7FFFFFFF)) * 2.0 - 1.0
  }

  func startAmbient(mode: String, volume: Double) {
    ambientVolume = Float(max(0.0, min(1.0, volume)))
    if activeAmbientMode == mode, let engine = audioEngine, engine.isRunning {
      engine.mainMixerNode.outputVolume = ambientVolume * 0.24
      return
    }
    stopAmbient()
    configureAudioSession()

    let engine = AVAudioEngine()
    let hwFormat = engine.outputNode.outputFormat(forBus: 0)
    let sampleRate = hwFormat.sampleRate > 8000 ? hwFormat.sampleRate : 44100.0
    // Explicit valid stereo float format prevents ObjC NSException crashes when
    // Bluetooth/AirPods briefly report 0 channels or 0 Hz during route handoff!
    guard let safeFormat = AVAudioFormat(
      standardFormatWithSampleRate: sampleRate,
      channels: 2
    ) else {
      return
    }
    let selectedMode = mode

    noiseState = 0.0
    phase1 = 0.0
    phase2 = 0.0
    phase3 = 0.0

    let node = AVAudioSourceNode(format: safeFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
      guard let self = self else { return noErr }
      let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
      let twoPi = 2.0 * Double.pi
      let inc1 = twoPi * 110.0 / sampleRate
      let inc2 = twoPi * 164.81 / sampleRate
      let inc3 = twoPi * 220.0 / sampleRate

      for frame in 0..<Int(frameCount) {
        let sample: Float
        if selectedMode == "drone" {
          let s = 0.45 * sin(self.phase1) + 0.30 * sin(self.phase2) + 0.20 * sin(self.phase3)
          self.phase1 += inc1
          self.phase2 += inc2
          self.phase3 += inc3
          if self.phase1 > twoPi { self.phase1 -= twoPi }
          if self.phase2 > twoPi { self.phase2 -= twoPi }
          if self.phase3 > twoPi { self.phase3 -= twoPi }
          sample = Float(s * 0.55)
        } else if selectedMode == "brown" {
          let white = self.nextRandom()
          self.noiseState = (self.noiseState + 0.02 * white) / 1.02
          sample = Float(max(-1.0, min(1.0, self.noiseState * 3.0)))
        } else {
          // Soft pink-filtered rain texture
          let white = self.nextRandom()
          self.noiseState = 0.86 * self.noiseState + 0.14 * white
          sample = Float(max(-1.0, min(1.0, self.noiseState * 1.15)))
        }

        for buffer in abl {
          guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
          data[frame] = sample
        }
      }
      return noErr
    }

    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: safeFormat)
    engine.mainMixerNode.outputVolume = ambientVolume * 0.24

    do {
      try engine.start()
      audioEngine = engine
      sourceNode = node
      activeAmbientMode = mode
    } catch {
      stopAmbient()
    }
  }

  func setAmbientVolume(_ volume: Double) {
    ambientVolume = Float(max(0.0, min(1.0, volume)))
    audioEngine?.mainMixerNode.outputVolume = ambientVolume * 0.24
  }

  func stopAmbient() {
    if let engine = audioEngine {
      engine.stop()
      if let node = sourceNode {
        engine.detach(node)
      }
    }
    audioEngine = nil
    sourceNode = nil
    activeAmbientMode = nil
  }

  private func updateNowPlaying(rate: Double) {
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: currentStreamTitle,
      MPMediaItemPropertyArtist: "Dotaro Focus Studio",
      MPNowPlayingInfoPropertyIsLiveStream: currentStreamIsLive
    ]
    info[MPNowPlayingInfoPropertyPlaybackRate] = rate
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  func playStream(urlString: String, title: String, volume: Double) -> Bool {
    configureAudioSession()
    stopStream()
    streamVolume = Float(max(0.0, min(1.0, volume)))

    let url: URL?
    if urlString.hasPrefix("/") {
      url = URL(fileURLWithPath: urlString)
    } else {
      url = URL(string: urlString)
    }
    guard let mediaUrl = url else {
      onStreamStateChanged?("error")
      return false
    }

    currentStreamTitle = title
    currentStreamIsLive = !mediaUrl.isFileURL

    let item = AVPlayerItem(url: mediaUrl)
    let player = AVPlayer(playerItem: item)
    player.volume = streamVolume

    itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
      guard let self = self else { return }
      if observed.status == .failed {
        self.updateNowPlaying(rate: 0.0)
        self.onStreamStateChanged?("error")
      }
    }

    timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
      guard let self = self else { return }
      switch observed.timeControlStatus {
      case .playing:
        self.updateNowPlaying(rate: 1.0)
        self.onStreamStateChanged?("playing")
      case .waitingToPlayAtSpecifiedRate:
        self.onStreamStateChanged?("buffering")
      case .paused:
        if observed.currentItem?.status == .failed {
          self.onStreamStateChanged?("error")
        }
      @unknown default:
        break
      }
    }

    player.play()
    streamPlayer = player
    updateNowPlaying(rate: 1.0)
    return true
  }

  func setStreamVolume(_ volume: Double) {
    streamVolume = Float(max(0.0, min(1.0, volume)))
    streamPlayer?.volume = streamVolume
  }

  func stopStream() {
    itemStatusObservation?.invalidate()
    itemStatusObservation = nil
    timeControlObservation?.invalidate()
    timeControlObservation = nil
    streamPlayer?.pause()
    streamPlayer = nil
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }
}
