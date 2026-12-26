import AppKit
import CoreAudio
import Combine

struct Preferences: Codable {
    var normalizeTap: Bool? // Optional for settings saved before 1.1.
    var enabled = true
    var pack = 0
    var keys = true, clicks = true, wheel = true, stereo = true, release = true
    var keyLevel = 0.72, clickLevel = 0.48, wheelLevel = 0.32
    var mic = true, music = false, fullscreen = false, mirror = false
}

// Tap-to-click can send both edges almost together. Space only the audio.
func tapDelay(down: Double?, now: Double, enabled: Bool) -> Double {
    guard enabled, let down, now >= down else { return 0 }
    return max(0, 0.090 - (now - down))
}

private func readNumber(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32 {
    var address = AudioObjectPropertyAddress(mSelector:selector, mScope:kAudioObjectPropertyScopeGlobal, mElement:0)
    var size: UInt32 = 4, value: UInt32 = 0
    guard AudioObjectGetPropertyData(device,&address,0,nil,&size,&value) == noErr else { return 0 }
    return value
}

func audioPause(_ prefs: Preferences) -> String {
    guard prefs.mic || prefs.music else { return "" }
    var a = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList, mScope:kAudioObjectPropertyScopeGlobal, mElement:0)
    var size: UInt32 = 0
    let system = AudioObjectID(kAudioObjectSystemObject)
    guard AudioObjectGetPropertyDataSize(system,&a,0,nil,&size) == noErr, size > 0 else { return "" }
    var ids = [AudioObjectID](repeating:0,count:Int(size)/4)
    guard AudioObjectGetPropertyData(system,&a,0,nil,&size,&ids) == noErr else { return "" }
    var output = false
    for id in ids.prefix(Int(size)/4) {
        let pid = readNumber(id,kAudioProcessPropertyPID)
        if pid == 0 || pid == UInt32(getpid()) { continue }
        if prefs.mic && readNumber(id,kAudioProcessPropertyIsRunningInput) != 0 { return "Микрофон занят" }
        if prefs.music && readNumber(id,kAudioProcessPropertyIsRunningOutput) != 0 { output = true }
    }
    return output ? "Звук в другом приложении" : ""
}

func displayPause(_ prefs: Preferences) -> String {
    if prefs.mirror && NSScreen.screens.contains(where: { CGDisplayIsInMirrorSet($0.cgID) != 0 }) { return "Дублирование экрана" }
    guard prefs.fullscreen, let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
          let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else { return "" }
    for win in windows where (win[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier && (win[kCGWindowLayer as String] as? Int) == 0 {
        if let bounds = win[kCGWindowBounds as String] as? NSDictionary,
           let rect = CGRect(dictionaryRepresentation:bounds),
           NSScreen.screens.contains(where:{rect.contains(CGDisplayBounds($0.cgID).insetBy(dx:2,dy:2))}) { return "На весь экран" }
    }
    return ""
}
extension NSScreen {
    var cgID: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}

private func tapCallback(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent, _ info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if let info {
        let model = Unmanaged<Model>.fromOpaque(info).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            model.reconnect()
        } else { model.receive(type,event) }
    }
    return Unmanaged.passUnretained(event)
}

final class Model: ObservableObject {
    @Published var prefs: Preferences {
        didSet {
            if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data,forKey:"settings-v1") }
            if !prefs.enabled { held.removeAll() }
            changed?()
        }
    }
    @Published var connected = false
    @Published var reason = ""
    @Published var fault = ""
    @Published var asked = UserDefaults.standard.bool(forKey:"asked")
    @Published var page = false
    let sound = SoundEngine()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var lastTick = 0.0
    private var mouseDownTimes: [Int:Double] = [:]
    private var scheduledUps: [Int:DispatchWorkItem] = [:]
    private var held = Set<Int>()
    private var generation = 0
    var changed: (()->Void)?
    var previewOnly = false
    var local = false
    var status: String {
        if !fault.isEmpty { return fault }
        if !prefs.enabled { return "Звук выключен" }
        if !connected { return "Звук только в этом окне" }
        if !reason.isEmpty { return "Пауза · " + reason }
        return "Работает во всех приложениях"
    }
    init() {
        let stored = UserDefaults.standard.data(forKey:"settings-v1") ?? Data()
        prefs = (try? JSONDecoder().decode(Preferences.self,from:stored)) ?? Preferences()
        if !packs.indices.contains(prefs.pack) { prefs.pack = 0 }
        sound.error = { [weak self] msg in self?.fault = msg }
        do { try sound.configure() } catch { fault = "Ошибка загрузки звуков" }
    }
    func update() {
        sound.idle()
        if !previewOnly {
            let allowed = CGPreflightListenEventAccess()
            if allowed && tap == nil && prefs.enabled { connect() }
            if (!allowed || !prefs.enabled) && tap != nil { disconnect() }
        }
        let audio = connected && prefs.enabled ? audioPause(prefs) : ""
        let next = audio.isEmpty && connected ? displayPause(prefs) : audio
        if next != reason { held.removeAll(); reason = next; changed?() }
    }
    func authorize() {
        if CGPreflightListenEventAccess() { update(); if connected { return } }
        if !asked {
            asked = true
            UserDefaults.standard.set(true,forKey:"asked")
            if CGRequestListenEventAccess() { update(); return }
        }
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }
    func connect() {
        let types: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.leftMouseDown,.leftMouseUp,.rightMouseDown,.rightMouseUp,.otherMouseDown,.otherMouseUp,.scrollWheel]
        let mask = types.reduce(CGEventMask(0)){ $0 | (CGEventMask(1) << $1.rawValue) }
        guard let port = CGEvent.tapCreate(tap:.cgSessionEventTap,place:.tailAppendEventTap,options:.listenOnly,eventsOfInterest:mask,callback:tapCallback,userInfo:Unmanaged.passUnretained(self).toOpaque()),
              let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault,port,0) else { return }
        tap = port
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(),src,.commonModes)
        reconnect()
        held.removeAll()
        connected = true
        changed?()
    }
    func reconnect() {
        held.removeAll()
        if let tap { CGEvent.tapEnable(tap:tap,enable:true) }
    }
    func disconnect() {
        scheduledUps.values.forEach { $0.cancel() }
        scheduledUps.removeAll()
        mouseDownTimes.removeAll()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        held.removeAll()
        connected = false
        changed?()
    }
    func key(_ code:Int, up:Bool, preview:Bool = false) {
        if !preview && (!prefs.keys || (up && !prefs.release)) { return }
        let pan = prefs.stereo ? positions[code] ?? (code >= 65 && code <= 92 ? 0.65 : 0) : 0
        sound.play(prefs.pack*13 + sampleIndex(code,up:up),gain:prefs.keyLevel * (up ? 0.55 : 1),pan:pan)
    }
    func mouse(_ index:Int) {
        sound.play(mouseBase + index, gain:index == 2 ? prefs.wheelLevel * 0.75 : prefs.clickLevel * 0.7,pan:prefs.stereo ? 0.45 : 0)
    }
    private func click(button:Int,down:Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if down {
            if let pending = scheduledUps.removeValue(forKey:button) {
                pending.cancel()
                mouse(1)
            }
            mouseDownTimes[button] = now
            mouse(0)
            return
        }
        let delay = tapDelay(down:mouseDownTimes.removeValue(forKey:button),now:now,
                             enabled:(prefs.normalizeTap ?? true) && (button == 0 || button == 1))
        guard delay > 0 else { mouse(1); return }
        let release = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scheduledUps[button] = nil
            if self.prefs.enabled && self.prefs.clicks && self.reason.isEmpty { self.mouse(1) }
        }
        scheduledUps[button] = release
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:release)
    }
    func receive(_ type:CGEventType,_ event:CGEvent) {
        guard prefs.enabled, reason.isEmpty else { return }
        switch type {
        case .keyDown,.keyUp,.flagsChanged:
            guard prefs.keys, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            if type == .flagsChanged {
                guard (54...63).contains(code) else { return }
                let up = held.remove(code) != nil
                if !up { held.insert(code) }
                key(code,up:up)
            } else { key(code,up:type == .keyUp) }
        case .leftMouseDown,.rightMouseDown,.otherMouseDown,.leftMouseUp,.rightMouseUp,.otherMouseUp:
            guard prefs.clicks,!local else { return }
            click(button:Int(event.getIntegerValueField(.mouseEventButtonNumber)),
                  down:[CGEventType.leftMouseDown,.rightMouseDown,.otherMouseDown].contains(type))
        case .scrollWheel:
            let now = ProcessInfo.processInfo.systemUptime
            guard prefs.wheel,now-lastTick > 0.055,event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else { return }
            lastTick = now
            mouse(2)
        default: break
        }
    }
    func preview(_ index:Int) {
        prefs.pack = index
        generation += 1
        let ticket = generation
        for (j,code) in [0,38,49,36].enumerated() {
            for up in [false,true] {
                DispatchQueue.main.asyncAfter(deadline:.now()+Double(j)*0.154+(up ? 0.085 : 0)) { [weak self] in
                    guard let self, self.generation == ticket, self.prefs.enabled, self.reason.isEmpty, !up || self.prefs.release else { return }
                    self.key(code,up:up,preview:true)
                }
            }
        }
    }
}
