import AVFoundation
import Foundation
import MediaPlayer
import UIKit

/// Native iOS Focus & Music Audio Engine:
/// 1. Offline generative Ambient soundscapes (`rain`, `brown`, `drone`) via
///    `AVAudioEngine` + `AVAudioSourceNode` (safe explicit PCM format, mixes cleanly underneath music).
/// 2. Full Spotify-Style Lock Screen & Dynamic Island Media Player via `AVPlayer` +
///    primary `.playback` `AVAudioSession` + `MPNowPlayingInfoCenter` (real album cover artwork,
///    duration, live scrubber elapsed time) + `MPRemoteCommandCenter` (Play/Pause/Next/Prev/Seek).
/// 3. Full interruption (phone call) & route-change (AirPods unplug) handling + auto-advance on track end.
final class DotaroAudioEngine {
  static let shared = DotaroAudioEngine()

  var onStreamStateChanged: ((String) -> Void)?
  var onRemoteCommand: ((String) -> Void)?
  var onPositionUpdate: ((Double, Double) -> Void)?

  private var audioEngine: AVAudioEngine?
  private var sourceNode: AVAudioSourceNode?
  private var activeAmbientMode: String?
  private var ambientVolume: Float = 0.55

  private var streamPlayer: AVPlayer?
  private var itemStatusObservation: NSKeyValueObservation?
  private var timeControlObservation: NSKeyValueObservation?
  private var endObserver: NSObjectProtocol?
  private var timeObserverToken: Any?
  private var artworkTask: URLSessionDataTask?
  private var streamVolume: Float = 0.72
  private var currentStreamTitle: String = "Dotaro Radio"
  private var currentStreamArtist: String = "Dotaro Focus Studio"
  private var currentStreamDuration: Double = 0.0
  private var currentStreamIsLive: Bool = true
  private var currentArtwork: MPMediaItemArtwork?
  private var currentHasQueue: Bool = false
  private var currentArtworkUrl: String?
  private var hasStartedPlayingCurrentItem: Bool = false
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
      guard let self = self, self.streamPlayer != nil else { return .commandFailed }
      self.resumeStream()
      return .success
    }

    cc.pauseCommand.isEnabled = true
    cc.pauseCommand.addTarget { [weak self] _ in
      guard let self = self, self.streamPlayer != nil else { return .commandFailed }
      self.pauseStream()
      return .success
    }

    cc.togglePlayPauseCommand.isEnabled = true
    cc.togglePlayPauseCommand.addTarget { [weak self] _ in
      guard let self = self, let player = self.streamPlayer else { return .commandFailed }
      if player.timeControlStatus == .playing {
        self.pauseStream()
      } else {
        self.resumeStream()
      }
      return .success
    }

    cc.stopCommand.isEnabled = true
    cc.stopCommand.addTarget { [weak self] _ in
      self?.stopStream()
      self?.onStreamStateChanged?("stopped")
      return .success
    }

    cc.nextTrackCommand.isEnabled = true
    cc.nextTrackCommand.addTarget { [weak self] _ in
      guard let self = self else { return .commandFailed }
      self.onRemoteCommand?("next")
      return .success
    }

    cc.previousTrackCommand.isEnabled = true
    cc.previousTrackCommand.addTarget { [weak self] _ in
      guard let self = self else { return .commandFailed }
      self.onRemoteCommand?("previous")
      return .success
    }

    cc.changePlaybackPositionCommand.isEnabled = true
    cc.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let self = self,
            let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self.seekStream(seconds: posEvent.positionTime)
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
        configureAudioSession(primaryMusic: wasStreamPlayingBeforeInterrupt)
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
      if let player = streamPlayer, player.timeControlStatus == .playing {
        pauseStream()
      }
    }
  }

  /// Primary `.playback` (no `.mixWithOthers`) is REQUIRED by iOS to show the
  /// full Spotify-style Lock Screen Media Card + Dynamic Island Now Playing pill!
  /// When only offline Ambient is active (no music), `.mixWithOthers` lets Rain/Drone
  /// blend cleanly underneath external apps.
  private func configureAudioSession(primaryMusic: Bool) {
    do {
      let session = AVAudioSession.sharedInstance()
      if primaryMusic {
        try session.setCategory(.playback, mode: .default, options: [])
      } else {
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      }
      try session.setActive(true)
    } catch {
      // Non-fatal on simulator / restricted audio route
    }
  }

  private func nextRandom() -> Double {
    rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
    let bits = (rngState >> 33) & 0x7FFFFFFF
    return (Double(bits) / Double(0x7FFFFFFF)) * 2.0 - 1.0
  }

  func startAmbient(mode: String, volume: Double, forcePrimaryMusic: Bool = false) {
    ambientVolume = Float(max(0.0, min(1.0, volume)))
    if activeAmbientMode == mode, let engine = audioEngine, engine.isRunning {
      engine.mainMixerNode.outputVolume = ambientVolume * 0.24
      return
    }
    stopAmbient()
    configureAudioSession(primaryMusic: forcePrimaryMusic || streamPlayer != nil)

    let engine = AVAudioEngine()
    let hwFormat = engine.outputNode.outputFormat(forBus: 0)
    let sampleRate = hwFormat.sampleRate > 8000 ? hwFormat.sampleRate : 44100.0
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
    if streamPlayer == nil {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
  }

  private func currentElapsedSeconds() -> Double {
    guard let player = streamPlayer else { return 0.0 }
    let sec = CMTimeGetSeconds(player.currentTime())
    return sec.isFinite && sec > 0 ? sec : 0.0
  }

  private func resolvedDurationSeconds() -> Double {
    if let item = streamPlayer?.currentItem {
      let d = CMTimeGetSeconds(item.duration)
      if d.isFinite && d > 1.0 {
        return d
      }
    }
    return currentStreamDuration > 1.0 ? currentStreamDuration : 0.0
  }

  private func updateNowPlaying(rate: Double) {
    let duration = resolvedDurationSeconds()
    let elapsed = currentElapsedSeconds()
    let isLive = currentStreamIsLive && duration <= 1.0

    var info: [String: Any] = [
      MPMediaItemPropertyTitle: currentStreamTitle,
      MPMediaItemPropertyArtist: currentStreamArtist,
      MPNowPlayingInfoPropertyIsLiveStream: isLive,
      MPNowPlayingInfoPropertyPlaybackRate: rate
    ]
    if !isLive && duration > 1.0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    if let art = currentArtwork {
      info[MPMediaItemPropertyArtwork] = art
    }

    let cc = MPRemoteCommandCenter.shared()
    cc.nextTrackCommand.isEnabled = currentHasQueue
    cc.previousTrackCommand.isEnabled = currentHasQueue
    cc.changePlaybackPositionCommand.isEnabled = !isLive && duration > 1.0

    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func loadBundledDotaroLogo() -> UIImage? {
    if let resPath = Bundle.main.resourcePath {
      let flutterAsset = (resPath as NSString)
        .appendingPathComponent("Frameworks/App.framework/flutter_assets/assets/clay/app_icon.png")
      if let img = UIImage(contentsOfFile: flutterAsset) {
        return img
      }
    }
    if let appBundle = Bundle(identifier: "io.flutter.flutter.app"),
       let assetPath = appBundle.path(forResource: "flutter_assets/assets/clay/app_icon", ofType: "png"),
       let img = UIImage(contentsOfFile: assetPath) {
      return img
    }
    return UIImage(named: "AppIcon")
  }

  private func loadArtworkAsync(urlString: String?) {
    artworkTask?.cancel()
    artworkTask = nil
    currentArtwork = nil
    currentArtworkUrl = urlString

    // Crisp fallback Dotaro 3D logo artwork from Flutter asset bundle so Lock Screen
    // card ALWAYS displays real Dotaro artwork for built-in 24/7 Radio channels!
    if let fallbackImg = loadBundledDotaroLogo() {
      currentArtwork = MPMediaItemArtwork(boundsSize: fallbackImg.size) { _ in fallbackImg }
    }

    guard let raw = urlString, !raw.isEmpty, let url = URL(string: raw) else {
      updateNowPlaying(rate: streamPlayer?.timeControlStatus == .playing ? 1.0 : 0.0)
      return
    }

    let expectedUrl = raw
    let request = URLRequest(url: url, timeoutInterval: 8.0)
    let task = URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
      guard let self = self,
            self.currentArtworkUrl == expectedUrl,
            let bytes = data,
            let image = UIImage(data: bytes) else {
        return
      }
      DispatchQueue.main.async {
        guard self.currentArtworkUrl == expectedUrl else { return }
        self.currentArtwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        let rate = self.streamPlayer?.timeControlStatus == .playing ? 1.0 : 0.0
        self.updateNowPlaying(rate: rate)
      }
    }
    artworkTask = task
    task.resume()
  }

  func playStream(
    urlString: String,
    title: String,
    artist: String,
    artworkUrl: String?,
    durationSeconds: Double,
    hasQueue: Bool,
    authHeader: String?,
    volume: Double
  ) -> Bool {
    stopStream()
    configureAudioSession(primaryMusic: true)
    // Restart offline ambient cleanly with forcePrimaryMusic: true so AVAudioSession
    // keeps primary .playback (required for iOS Lock Screen & Dynamic Island Now Playing!).
    if let mode = activeAmbientMode {
      startAmbient(mode: mode, volume: Double(ambientVolume), forcePrimaryMusic: true)
    }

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

    currentStreamTitle = title.isEmpty ? "Dotaro Audio" : title
    currentStreamArtist = artist.isEmpty ? "Dotaro Focus Studio" : artist
    currentStreamDuration = max(0.0, durationSeconds)
    currentStreamIsLive = !mediaUrl.isFileURL && durationSeconds <= 1.0
    currentHasQueue = hasQueue
    hasStartedPlayingCurrentItem = false

    let item: AVPlayerItem
    if !mediaUrl.isFileURL {
      var headers = [
        "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
      ]
      if let auth = authHeader, !auth.isEmpty {
        headers["Authorization"] = auth
      }
      let asset = AVURLAsset(url: mediaUrl, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
      item = AVPlayerItem(asset: asset)
    } else {
      item = AVPlayerItem(url: mediaUrl)
    }
    let player = AVPlayer(playerItem: item)
    player.volume = streamVolume

    itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
      DispatchQueue.main.async {
        guard let self = self, self.streamPlayer?.currentItem === observed else { return }
        if observed.status == .failed {
          self.updateNowPlaying(rate: 0.0)
          self.onStreamStateChanged?("error")
        } else if observed.status == .readyToPlay {
          let rate = self.streamPlayer?.timeControlStatus == .playing ? 1.0 : 0.0
          self.updateNowPlaying(rate: rate)
        }
      }
    }

    timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
      DispatchQueue.main.async {
        guard let self = self, self.streamPlayer === observed else { return }
        switch observed.timeControlStatus {
        case .playing:
          self.hasStartedPlayingCurrentItem = true
          self.updateNowPlaying(rate: 1.0)
          self.onStreamStateChanged?("playing")
        case .waitingToPlayAtSpecifiedRate:
          self.onStreamStateChanged?("buffering")
        case .paused:
          if observed.currentItem?.status == .failed {
            self.onStreamStateChanged?("error")
          } else if self.hasStartedPlayingCurrentItem {
            self.updateNowPlaying(rate: 0.0)
            self.onStreamStateChanged?("paused")
          }
        @unknown default:
          break
        }
      }
    }

    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime,
      object: item,
      queue: .main
    ) { [weak self] _ in
      guard let self = self else { return }
      self.updateNowPlaying(rate: 0.0)
      self.onStreamStateChanged?("ended")
    }

    let interval = CMTime(seconds: 1.0, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
    timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
      guard let self = self, let p = self.streamPlayer else { return }
      let elapsed = self.currentElapsedSeconds()
      let dur = self.resolvedDurationSeconds()
      if p.timeControlStatus == .playing {
        self.updateNowPlaying(rate: 1.0)
      }
      self.onPositionUpdate?(elapsed, dur)
    }

    streamPlayer = player
    loadArtworkAsync(urlString: artworkUrl)
    player.play()
    // Publish initial metadata paused (rate 0.0) while buffering so Lock Screen scrubber
    // does not tick ahead before AVPlayer actually transitions to .playing.
    updateNowPlaying(rate: 0.0)
    return true
  }

  func pauseStream() {
    streamPlayer?.pause()
    updateNowPlaying(rate: 0.0)
    onStreamStateChanged?("paused")
  }

  func resumeStream() {
    guard let player = streamPlayer else { return }
    configureAudioSession(primaryMusic: true)
    player.play()
    updateNowPlaying(rate: 1.0)
    onStreamStateChanged?("playing")
  }

  func seekStream(seconds: Double) {
    guard let player = streamPlayer else { return }
    let clamped = max(0.0, seconds)
    let cm = CMTime(seconds: clamped, preferredTimescale: 600)
    player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
      guard let self = self else { return }
      let rate = player.timeControlStatus == .playing ? 1.0 : 0.0
      self.updateNowPlaying(rate: rate)
      self.onPositionUpdate?(clamped, self.resolvedDurationSeconds())
    }
  }

  func setStreamVolume(_ volume: Double) {
    streamVolume = Float(max(0.0, min(1.0, volume)))
    streamPlayer?.volume = streamVolume
  }

  func stopStream() {
    artworkTask?.cancel()
    artworkTask = nil
    currentArtworkUrl = nil
    currentArtwork = nil
    hasStartedPlayingCurrentItem = false
    if let token = timeObserverToken, let p = streamPlayer {
      p.removeTimeObserver(token)
    }
    timeObserverToken = nil
    if let obs = endObserver {
      NotificationCenter.default.removeObserver(obs)
      endObserver = nil
    }
    itemStatusObservation?.invalidate()
    itemStatusObservation = nil
    timeControlObservation?.invalidate()
    timeControlObservation = nil
    streamPlayer?.pause()
    streamPlayer = nil
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    // If offline ambient is still running, return audio session to gentle mixWithOthers mode;
    // otherwise politely release audio focus so other apps (Spotify/Podcasts) can resume cleanly!
    if activeAmbientMode != nil {
      configureAudioSession(primaryMusic: false)
    } else {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
  }
}
