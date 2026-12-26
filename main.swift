import AppKit
import SwiftUI
import AVFoundation
import Combine

final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var item: NSStatusItem!
    var model: Model!
    var panel: MenuPanel!
    var host: NSHostingView<Panel>!
    var updates: AnyCancellable?
    var anchor: CGFloat = 0
    var display: NSScreen?
    var lastHidden: TimeInterval = -1
    var monitor: Any?
    var clock: Timer?
    func applicationDidFinishLaunching(_ notification: Notification) {
        model = Model()
        if CommandLine.arguments.contains("--audio-test") {
            model.previewOnly = true
            let meter = Meter()
            let engine = model.sound.engine
            engine.mainMixerNode.installTap(onBus:0,bufferSize:1024,format:nil) { buffer,_ in
                guard let channels = buffer.floatChannelData else { return }
                let nonzero = (0..<Int(buffer.frameLength)).contains { abs(channels[0][$0]) > 0.0001 }
                if nonzero { meter.mark() }
            }
            guard let down = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:true),
                  let up = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:false) else { exit(2) }
            model.receive(.keyDown,down)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.09) { self.model.receive(.keyUp,up) }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.24) { self.model.mouse(0) }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.32) { self.model.mouse(1) }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.47) { self.model.mouse(2) }
            DispatchQueue.main.asyncAfter(deadline:.now()+1.1) {
                let success = meter.read()
                print("Live engine:", engine.isRunning, "signal:", success, "output:",engine.outputNode.outputFormat(forBus:0))
                exit(success && engine.isRunning ? 0 : 1)
            }
            return
        }
        if CommandLine.arguments.contains("--test") {
            do { try check(model); exit(0) } catch { print(error); exit(1) }
        }
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        model.changed = { [weak self] in self?.refresh() }
        host = NSHostingView(rootView:Panel(model:model))
        panel = MenuPanel(contentRect:NSRect(origin:.zero,size:host.fittingSize),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.title = "Keytone"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.contentView = host
        host.wantsLayer = true
        host.layer?.cornerRadius = 20
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        host.layer?.borderWidth = 0.75
        host.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        updates = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { if let self, self.panel.isVisible { self.position() } }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.keyUp,.flagsChanged,.scrollWheel]) { [weak self] e in
            if let self, self.panel.isVisible, !self.model.connected, let cg = e.cgEvent {
                self.model.receive(cg.type,cg)
            }
            return e
        }
        model.update()
        refresh()
        clock = Timer.scheduledTimer(withTimeInterval:1.3,repeats:true) { [weak self] _ in self?.model.update() }
        clock?.tolerance = 0.25
        if !UserDefaults.standard.bool(forKey:"welcomed") || CommandLine.arguments.contains("--show") {
            UserDefaults.standard.set(true,forKey:"welcomed")
            DispatchQueue.main.asyncAfter(deadline:.now()+0.3){ self.show() }
        }
    }
    func refresh() {
        let sym = !model.prefs.enabled ? "speaker.slash" : model.reason.isEmpty ? "keyboard" : "pause.circle"
        item.button?.image = NSImage(systemSymbolName:sym,accessibilityDescription:"Keytone")
        item.button?.toolTip = "Keytone · " + model.status
    }
    func position() {
        guard let screen = display ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let top = min(visible.maxY,screen.frame.maxY-NSStatusBar.system.thickness)-6
        let size = host.fittingSize
        let x = min(max(visible.minX+6,anchor-size.width/2),visible.maxX-size.width-6)
        let rect = NSRect(x:x.rounded(),y:max(visible.minY+5,top-size.height).rounded(),width:size.width,height:size.height)
        panel.setFrame(rect,display:true,animate:false)
        panel.invalidateShadow()
    }
    func show() {
        let mouse = NSEvent.mouseLocation
        let win = item.button?.window
        display = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? win?.screen ?? NSScreen.main
        anchor = win?.frame.midX ?? mouse.x
        if let screen = display, mouse.y >= screen.visibleFrame.maxY || !screen.frame.contains(NSPoint(x:anchor,y:screen.frame.midY)) { anchor = mouse.x }
        position()
        NSApp.activate(ignoringOtherApps:true)
        model.local = true
        panel.makeKeyAndOrderFront(nil)
    }
    @objc func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp { model.prefs.enabled.toggle(); model.update(); return }
        if panel.isVisible { panel.orderOut(nil) }
        else if ProcessInfo.processInfo.systemUptime-lastHidden > 0.18 { show() }
    }
    func windowDidResignKey(_ notification:Notification) {
        model.local = false
        lastHidden = ProcessInfo.processInfo.systemUptime
        panel.orderOut(nil)
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        if panel?.isVisible == true { display = item.button?.window?.screen ?? NSScreen.main; position() }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        show()
        return true
    }
    func applicationWillTerminate(_ notification:Notification) { model?.disconnect() }
}

final class Meter: @unchecked Sendable {
    private let lock = NSLock()
    private var signal = false
    func mark() { lock.withLock { signal = true } }
    func read() -> Bool { lock.withLock { signal } }
}

func check(_ model:Model) throws {
    model.previewOnly = true
    guard abs(tapDelay(down:1,now:1.005,enabled:true)-0.085)<0.00001,
          tapDelay(down:1,now:1.11,enabled:true)==0,
          tapDelay(down:1,now:2.5,enabled:true)==0,
          tapDelay(down:1,now:1.005,enabled:false)==0,
          tapDelay(down:nil,now:1,enabled:true)==0 else { throw SoundFailure("Tap timing") }
    print("Tap timing OK: tap, click, hold, disabled, missing down")
    guard model.sound.live else { throw SoundFailure("bank") }
    let engine = model.sound.engine
    let fmt = AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    try engine.enableManualRenderingMode(.offline, format:fmt, maximumFrameCount:4096)
    try engine.start()
    let buf = AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:4096)!
    var total = 0
    for i in 0..<107 {
        triggerClip(Int32(i),0.7,-0.5,1.0)
        var left:Float = 0, right:Float = 0
        for _ in 0..<4 {
            guard try engine.renderOffline(4096,to:buf) == .success else { throw SoundFailure("render") }
            for n in 0..<Int(buf.frameLength) {
                left += abs(buf.floatChannelData![0][n])
                right += abs(buf.floatChannelData![1][n])
            }
        }
        guard left > right, right > 0.01 else { throw SoundFailure("clip " + String(i)) }
        total += 1
    }
    engine.stop()
    print("AVAudioEngine offline: \(total) non-silent stereo clips. Pan OK.")
    let path = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
    for i in 0...1 {
        model.page = i == 1
        let host = NSHostingView(rootView:Panel(model:model))
        let window = NSWindow(contentRect:NSRect(origin:.zero,size:host.fittingSize),styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let b = host.bounds
        let rep = host.bitmapImageRepForCachingDisplay(in:b)!
        host.cacheDisplay(in:b,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:path.appendingPathComponent("panel\(i).png"))
        print("Panel",b)
    }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
