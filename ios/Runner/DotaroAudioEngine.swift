import AVFoundation
import Foundation
import MediaPlayer

/// Native iOS Focus Audio Engine:
/// 1. Offline generative Ambient soundscapes (`rain`, `brown`, `drone`) via
///    `AVAudioEngine` + `AVAudioSourceNode` — zero bundled MP3s, zero ads, works offline & screen-off!
/// 2. 24/7 Commercial-Free Focus Radio & Direct Stream / Local File player via
///    `AVPlayer` + `MPNowPlayingInfoCenter` — runs simultaneously with Ambient AND
///    mixes cleanly with external apps (Spotify / YouTube) via `.mixWithOthers`!
final class DotaroAudioEngine {
  static let shared = DotaroAudioEngine()
  private init() {}

  private var audioEngine: AVAudioEngine?
  private var sourceNode: AVAudioSourceNode?
  private var activeAmbientMode: String?
  private var ambientVolume: Float = 0.55

  private var streamPlayer: AVPlayer?
  private var streamVolume: Float = 0.72

  // Synthesis state protected on render thread
  private var noiseState: Double = 0.0
  private var phase1: Double = 0.0
  private var phase2: Double = 0.0
  private var phase3: Double = 0.0
  private var rngState: UInt64 = 0x5DEECE66D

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
    let format = engine.outputNode.outputFormat(forBus: 0)
    let sampleRate = format.sampleRate > 0 ? format.sampleRate : 44100.0
    let selectedMode = mode

    noiseState = 0.0
    phase1 = 0.0
    phase2 = 0.0
    phase3 = 0.0

    let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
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
    engine.connect(node, to: engine.mainMixerNode, format: format)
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
    guard let mediaUrl = url else { return false }

    let player = AVPlayer(url: mediaUrl)
    player.volume = streamVolume
    player.play()
    streamPlayer = player

    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: "Dotaro Focus Studio",
      MPNowPlayingInfoPropertyIsLiveStream: !mediaUrl.isFileURL
    ]
    info[MPNowPlayingInfoPropertyPlaybackRate] = 1.0
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    return true
  }

  func setStreamVolume(_ volume: Double) {
    streamVolume = Float(max(0.0, min(1.0, volume)))
    streamPlayer?.volume = streamVolume
  }

  func stopStream() {
    streamPlayer?.pause()
    streamPlayer = nil
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }
}
