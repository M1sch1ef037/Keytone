import Foundation
import AVFoundation

let packs = ["cherrymx-black-pbt","cherrymx-blue-pbt","cherrymx-brown-pbt","cherrymx-red-pbt","topre-purple-hybrid-pbt","eg-crystal-purple","eg-oreo","rainy75"]
let titles = ["Cherry MX Black","Cherry MX Blue","Cherry MX Brown","Cherry MX Red","Topre","Crystal Purple","Oreo","Rainy 75"]
let special = ["esc","tab","backspace","enter","shift","space","keyup"]
let mouseBase = 104

struct SoundFailure: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

func loadBank() throws {
    for (i,key) in (packs + ["mouse"]).enumerated() {
        let url = Bundle.main.resourceURL!.appendingPathComponent("Sounds/" + key)
        let data = try Data(contentsOf: url.appendingPathExtension("json"))
        let map = try JSONSerialization.jsonObject(with: data) as! [String:Any]
        let file = try AVAudioFile(forReading: url.appendingPathExtension("wav"))
        let fmt = file.processingFormat
        guard fmt.channelCount == 1, fmt.sampleRate == 24000,
              let pcm = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(file.length))
        else { throw SoundFailure("Неверный формат " + key) }
        try file.read(into: pcm)
        let clips = key == "mouse" ? ["down","up","tick"].compactMap { map[$0] as? [Double] } :
            (map["alpha"] as? [[Double]] ?? []) + special.compactMap { map[$0] as? [Double] }
        guard clips.count == (key == "mouse" ? 3 : 13) else { throw SoundFailure("Неполный набор " + key) }
        for (j,pair) in clips.enumerated() {
            let start = Int((pair[0] * fmt.sampleRate).rounded())
            let len = min(Int(pcm.frameLength)-start, Int((pair[1]*fmt.sampleRate).rounded()))
            guard start >= 0, len > 0, storeClip(Int32(i*13+j), pcm.floatChannelData![0]+start, Int32(len)) == 1
            else { throw SoundFailure("Ошибка фрагмента " + key) }
        }
    }
}

final class SoundEngine {
    let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var lastSound = 0.0
    var error: ((String)->Void)?
    var live = false
    func configure() throws {
        try loadBank()
        let stereo = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        let source = AVAudioSourceNode(format: stereo) { _, _, frames, list in
            renderClips(list, frames)
            return noErr
        }
        node = source
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: stereo)
        live = true
    }
    func play(_ id: Int, gain: Double, pan: Double) {
        guard live, gain > 0 else { return }
        if !engine.isRunning {
            do { try engine.start(); error?("") }
            catch { self.error?("Проверьте устройство вывода звука"); return }
        }
        lastSound = ProcessInfo.processInfo.systemUptime
        triggerClip(Int32(id), Float(gain) * Float.random(in: 0.81...0.9), Float(pan), Float.random(in: 0.97...1.03))
    }
    func idle() {
        if engine.isRunning && ProcessInfo.processInfo.systemUptime - lastSound > 12 { engine.pause() }
    }
}

let positions: [Int:Double] = {
    let rows = [
        [53,122,120,99,118,96,97,98,100,101,109,103,111,117],
        [50,18,19,20,21,23,22,26,28,25,29,27,24,51,115],
        [48,12,13,14,15,17,16,32,34,31,35,33,30,42,116],
        [57,0,1,2,3,5,4,38,40,37,41,39,36,121],
        [56,6,7,8,9,11,45,46,43,47,44,60,126,119],
        [59,58,55,49,54,61,62,123,125,124]
    ]
    let pans = [
        [-66,-52,-44,-35,-26,-13,-4,4,13,26,35,44,52,66],
        [-66,-57,-48,-39,-31,-22,-13,-4,4,13,22,31,39,52,66],
        [-63,-52,-44,-35,-26,-17,-9,0,9,18,26,35,44,55,66],
        [-62,-50,-42,-33,-24,-15,-7,2,11,20,28,37,51,66],
        [-60,-46,-37,-28,-20,-11,-2,7,15,24,33,45,57,66],
        [-65,-54,-43,-10,22,31,39,48,57,66]
    ]
    return Dictionary(uniqueKeysWithValues: zip(rows.flatMap{$0},pans.flatMap{$0}).map{($0,Double($1)/100)})
}()

func sampleIndex(_ code: Int, up: Bool) -> Int {
    if up { return 12 }
    switch code {
    case 53,122,120,99,118,96,97,98,100,101,109,103,111: return 6
    case 48: return 7
    case 51,117: return 8
    case 36,76: return 9
    case 54...63: return 10
    case 49: return 11
    default: return Int.random(in: 0..<6)
    }
}
