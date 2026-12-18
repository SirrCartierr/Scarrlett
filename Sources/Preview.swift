import AVFoundation

enum PreviewSong {
  static let info = SongInfo(
    title: "After Rain", artist: "Scarrlett", album: "Studio preview", duration: 40)
  static let lines = Line.parse(
    """
    [00:00.00]<00:00.00>Meet <00:00.60>me <00:01.20>by <00:01.65>the <00:02.10>river
    [00:04.00]<00:04.00>When <00:04.50>the <00:05.00>city <00:06.10>turns <00:07.00>blue
    [00:08.00]<00:08.00>All <00:08.60>the <00:09.00>lights <00:10.00>are <00:10.55>floating
    [00:12.00]<00:12.00>Like <00:12.60>little <00:13.50>moons <00:14.40>around <00:15.00>you
    [00:16.00]<00:16.00>After <00:17.00>rain, <00:18.00>after <00:19.00>rain
    [00:20.00]<00:20.00>We <00:20.50>can <00:21.00>take <00:21.50>the <00:22.00>long <00:22.65>way <00:23.20>home
    [00:24.00]<00:24.00>I <00:24.50>could <00:25.00>stay <00:26.00>here <00:26.65>forever
    [00:28.00]<00:28.00>Let <00:28.60>the <00:29.00>last <00:29.90>train <00:30.90>go
    [00:32.00]<00:32.00>After <00:33.00>rain, <00:34.00>after <00:35.00>rain
    [00:36.00]<00:36.00>Take <00:36.50>the <00:37.00>long <00:38.00>way <00:39.00>home
    """)
  // Generate a small, original stereo electric-piano loop entirely on device.
  static func audio() throws -> Data {
    let rate = 24000
    let count = rate * 40
    var samples = [Float](repeating: 0, count: count)
    let chords = [
      [41, 57, 60, 64, 67], [40, 55, 59, 62, 67], [38, 53, 57, 60, 64], [36, 52, 55, 59, 62],
      [41, 57, 60, 64, 67],
      [43, 55, 59, 62, 69], [45, 55, 60, 64, 71], [40, 55, 59, 62, 67], [41, 57, 60, 64, 67],
      [36, 55, 60, 64, 67],
    ]
    for (bar, notes) in chords.enumerated() {
      for (beat, n) in [0, 1, 3, 2, 4, 3, 2, 3].enumerated() {
        let hz = 440 * pow(2.0, Double(notes[n] - 69) / 12)
        let start = bar * 4 * rate + beat * rate / 2
        let amp = n == 0 ? 0.34 : (beat % 2 == 0 ? 0.165 : 0.114)
        let decay = exp(-(n == 0 ? 0.85 : 1.6) / Double(rate))
        let step = 2 * Double.pi * hz / Double(rate)
        var envelope = amp
        for j in 0..<min(rate * 4, count - start) {
          let x = step * Double(j)
          let tone = sin(x) + 0.18 * sin(2.003 * x) + 0.1 * sin(3.001 * x)
          let edge = min(1.0, Double(min(j, count - start - j, rate * 4 - j)) / 650)
          samples[start + j] += Float(envelope * edge * tone)
          envelope *= decay
        }
      }
    }
    let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 2)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
    buffer.frameLength = buffer.frameCapacity
    for i in 0..<count {
      let fade = min(1, Float(count - i) / 24000)
      buffer.floatChannelData![0][i] = samples[i] * fade
      buffer.floatChannelData![1][i] =
        (samples[i] * 0.84 + (i > 6000 ? samples[i - 6000] * 0.19 : 0)) * fade
    }
    do {
      let file = try AVAudioFile(
        forWriting: url,
        settings: [
          AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2,
          AVLinearPCMBitDepthKey: 16,
        ])
      try file.write(from: buffer)
    }
    return try Data(contentsOf: url)
  }
}
