import AppKit
import MetalKit
import os

private final class WallpaperWindow: NSWindow {
    var immersive = false
    var exitAction: (() -> Void)?
    var click: ((NSEvent) -> Void)?
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { immersive }
    override func keyDown(with event:NSEvent) {
        if event.keyCode == 53 { exitAction?() }
        else { super.keyDown(with:event) }
    }
    override func mouseDown(with event:NSEvent) { click?(event) }
    override func rightMouseDown(with event:NSEvent) { if immersive { exitAction?() } }
}

private final class Canvas: MTKView {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) { window?.mouseDown(with:event) }
    override func rightMouseDown(with event:NSEvent) { window?.rightMouseDown(with:event) }
}

final class Desktop: NSObject, NSApplicationDelegate, MTKViewDelegate, NSMenuDelegate {
    private let log = Logger(subsystem:"studio.astra.Aetheria",category:"Desktop")
    private var window: WallpaperWindow!
    private var view: Canvas!
    private var renderer: Renderer!
    private var status: NSStatusItem!
    private var monitor: Any?
    private var show: Showcase?
    private var lastDraw = 0.0
    private var pause = false
    private var sleeping = false
    private var lastPosition = NSPoint.zero
    private var slowAfter = 0.0
    private var currentFPS = 0
    private var quality = UserDefaults.standard.integer(forKey:"quality")
    private var scene: Scene { renderer.scene }
    private let desktopLevel = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopWindow))+1)
    private let menu = NSMenu()
    private var displayedFirst = false
    private var nextCoverage = 0.0
    private var mostlyCovered = false

    func applicationDidFinishLaunching(_ note:Notification) {
        do { renderer = try Renderer() }
        catch {
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
            return
        }
        let prefs = UserDefaults.standard
        scene.interactions = !prefs.bool(forKey:"disablePointer")
        scene.swarm.choose(Formation(rawValue:prefs.integer(forKey:"formation")) ?? .wild)
        scene.swarm.enabled = !prefs.bool(forKey:"hideFlock")
        scene.light.mode = Lighting(rawValue:prefs.integer(forKey:"lighting")) ?? .local
        let rect = NSScreen.screens.first?.frame ?? NSRect(x:0,y:0,width:1512,height:982)
        window = WallpaperWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.title = "Aetheria"
        window.isOpaque = true
        window.hasShadow = false
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.level = desktopLevel
        window.canHide = false
        window.isExcludedFromWindowsMenu = true
        window.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]
        window.setFrame(rect,display:false)
        window.exitAction = { [weak self] in self?.exitPreview() }
        window.click = { [weak self] event in
            guard let self else { return }
            if self.show != nil { self.exitPreview() }
            else { self.scene.press(self.normalized(event.locationInWindow)) }
        }
        view = Canvas(frame:NSRect(origin:.zero,size:rect.size),device:renderer.device)
        view.colorPixelFormat = .bgra8Unorm
        view.colorspace = CGColorSpace(name:CGColorSpace.sRGB)
        view.framebufferOnly = true
        view.autoResizeDrawable = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 30
        view.autoresizingMask = [.width,.height]
        window.contentView = view
        sizeDisplay()
        view.delegate = self
        window.orderFrontRegardless()
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"moon.stars.fill",accessibilityDescription:"Aetheria")
        status.button?.toolTip = "Aetheria"
        status.button?.setAccessibilityLabel("Aetheria")
        menu.delegate = self
        menuNeedsUpdate(menu)
        status.menu = menu
        monitor = NSEvent.addGlobalMonitorForEvents(matching:.leftMouseDown) { [weak self] event in
            self?.onDesktopClick(event)
        }
        let center = NotificationCenter.default
        center.addObserver(self,selector:#selector(sizeDisplay),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        center.addObserver(self,selector:#selector(visibility),name:NSWindow.didChangeOcclusionStateNotification,object:window)
        center.addObserver(self,selector:#selector(sizeDisplay),name:.NSProcessInfoPowerStateDidChange,object:nil)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self,selector:#selector(sleepNow),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self,selector:#selector(wakeNow),name:name,object:nil)
        }
        view.draw()
        visibility()
        if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--check" {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.5) { self.check() }
        }
    }
    private func check() {
        let url = URL(fileURLWithPath:CommandLine.arguments[2])
        menu.update()
        let items = menu.items
        let actions = items.filter { $0.action != nil && $0.isEnabled }
        let ready = displayedFirst && status.isVisible && monitor != nil && actions.count>=9 && scene.time>0
        var report = "Desktop visible = \(window.occlusionState.contains(.visible)), first frame = \(displayedFirst), status visible = \(status.isVisible), click monitor = \(monitor != nil)\n"
        report += "Menu actions = \(actions.map { $0.title })\n"
        let wasEclipsed = scene.eclipse
        scene.interactions = true
        scene.press(Point(0.612,0.295))
        let responds = scene.eclipse != wasEclipsed
        toggle()
        let paused = view.isPaused
        toggle()
        report += "Moon hit = \(responds), paused = \(paused), resumed = \(!view.isPaused)\n"
        preview(film:false)
        let before = scene.time
        DispatchQueue.main.asyncAfter(deadline:.now()+0.65) {
            let full = self.window.immersive && self.window.isKeyWindow && !self.window.ignoresMouseEvents && self.scene.time>before
            self.exitPreview()
            let restored = self.window.level==self.desktopLevel && self.window.ignoresMouseEvents
            let passed = ready && responds && paused && full && restored
            let output = report+"Full screen active = \(full), restored = \(restored)\n"+(passed ? "PASS\n" : "FAIL\n")
            try? output.write(to:url,atomically:true,encoding:.utf8)
            NSApp.terminate(nil)
        }
    }
    func applicationWillTerminate(_ note:Notification) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if window?.immersive == true { NSCursor.unhide() }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        if let window, !window.immersive {
            menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
        }
        return false
    }
    func applicationDidResignActive(_ note:Notification) {
        if window?.immersive == true { exitPreview() }
    }
    @objc private func sleepNow() { sleeping = true; visibility() }
    @objc private func wakeNow() { sleeping = false; sizeDisplay(); visibility() }
    @objc private func visibility() {
        guard let view else { return }
        let stopped = sleeping || pause || (!window.immersive && !window.occlusionState.contains(.visible))
        if stopped != view.isPaused { lastDraw = 0; view.isPaused = stopped }
    }
    private var eco:Bool { !window.immersive && (quality==1 || ProcessInfo.processInfo.isLowPowerModeEnabled) }
    @objc private func sizeDisplay() {
        guard let s = NSScreen.screens.first else { return }
        window.setFrame(s.frame,display:true)
        let scale = min(s.backingScaleFactor,(eco ? 1728 : 3456)/s.frame.width)
        view.drawableSize = NSSize(width:round(s.frame.width*scale),height:round(s.frame.height*scale))
    }
    private func normalized(_ local:NSPoint) -> Point {
        let size = window.frame.size
        return Point(Float(local.x/size.width),1-Float(local.y/size.height))
    }
    private func onDesktopClick(_ event:NSEvent) {
        guard !window.immersive, !view.isPaused, scene.interactions else { return }
        let pos = event.locationInWindow
        guard window.frame.contains(pos), let screen = NSScreen.screens.first, screen.visibleFrame.contains(pos) else { return }
        // Test only on a click. No app names, titles or screen pixels are needed.
        let topLeft = CGPoint(x:pos.x,y:screen.frame.maxY-pos.y)
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as? [[String:Any]] else { return }
        for w in windows {
            guard let level = w[kCGWindowLayer as String] as? Int,
                  level >= 0, let bounds = w[kCGWindowBounds as String] as? [String:Any],
                  let rect = CGRect(dictionaryRepresentation:bounds as CFDictionary),
                  rect.contains(topLeft), (w[kCGWindowAlpha as String] as? Double ?? 1)>0.01 else { continue }
            // macOS puts a transparent, screen-sized Dock surface above Finder.
            if level>0 && rect.size == screen.frame.size { continue }
            return
        }
        scene.press(normalized(window.convertPoint(fromScreen:pos)))
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) {}
    // Limit redraws while the user is working in another app. Bounding boxes
    // alone suffice and are checked just once every two seconds.
    private func covered() -> Bool {
        let frame = window.frame
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as? [[String:Any]] else { return false }
        for w in windows {
            guard w[kCGWindowLayer as String] as? Int == 0,
                  let bounds = w[kCGWindowBounds as String] as? [String:Any],
                  let rect = CGRect(dictionaryRepresentation:bounds as CFDictionary) else { continue }
            let area = rect.intersection(frame)
            if area.width*area.height>0.64*frame.width*frame.height { return true }
        }
        return false
    }
    func draw(in view:MTKView) {
        guard !sleeping, !pause, let drawable = view.currentDrawable else { return }
        let now = CACurrentMediaTime()
        let dt = lastDraw==0 ? Float(1.0/30) : Float(min(0.0667,max(0.001,now-lastDraw)))
        lastDraw = now
        let location = NSEvent.mouseLocation
        if location != lastPosition { lastPosition = location; slowAfter = now+2 }
        if !window.immersive && now>=nextCoverage {
            nextCoverage = now+2
            mostlyCovered = covered()
        }
        let fps = window.immersive ? 60 : mostlyCovered && quality != 2 ? 15 : eco ? 20 : quality==2 || now<slowAfter ? 60 : 30
        if fps != currentFPS { view.preferredFramesPerSecond = fps; currentFPS = fps }
        let cursor:Point?
        if show != nil {
            cursor = show?.drive(scene,dt:dt)
        } else {
            cursor = window.frame.contains(location) ? normalized(window.convertPoint(fromScreen:location)) : nil
        }
        let command = renderer.draw(to:drawable.texture,dt:dt,cursor:cursor,held:show==nil && NSEvent.pressedMouseButtons & 1 != 0,drawable:drawable)
        if !displayedFirst, let command {
            displayedFirst = true
            command.waitUntilCompleted()
            if let error = command.error { log.error("First frame failed: \(error.localizedDescription,privacy:.public)") }
            else { log.notice("First frame ready \(drawable.texture.width)x\(drawable.texture.height) in \((command.gpuEndTime-command.gpuStartTime)*1000) ms") }
        }
        if show?.isFinished == true { exitPreview() }
    }
    private func preview(film:Bool) {
        pause = false
        if film { show = Showcase() }
        scene.guidePointer = !film
        window.immersive = true
        window.ignoresMouseEvents = false
        window.level = .init(rawValue:NSWindow.Level.mainMenu.rawValue+4)
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window)
        NSCursor.hide()
        sizeDisplay()
        visibility()
    }
    private func exitPreview() {
        guard window.immersive else { return }
        show?.restore(scene)
        show = nil
        scene.guidePointer = false
        NSCursor.unhide()
        window.immersive = false
        window.ignoresMouseEvents = true
        window.level = desktopLevel
        window.orderFrontRegardless()
        NSApp.deactivate()
        sizeDisplay()
        visibility()
    }

    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        @discardableResult func item(_ title:String,_ sel:Selector?,_ symbol:String? = nil,to parent:NSMenu? = nil,tag:Int = 0,checked:Bool = false) -> NSMenuItem {
            let entry = NSMenuItem(title:title,action:sel,keyEquivalent:"")
            entry.target = self
            entry.tag = tag
            if checked { entry.state = .on }
            if let symbol { entry.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil) }
            (parent ?? menu).addItem(entry)
            return entry
        }
        menu.addItem(NSMenuItem.sectionHeader(title:"Aetheria"))
        item("Enter Full Screen",#selector(immersive),"arrow.up.left.and.arrow.down.right")
        item("Play 32-Second Showcase",#selector(movie),"play.rectangle")
        menu.addItem(.separator())
        let clock = NSMenu()
        item("Light",nil,"sun.and.horizon").submenu = clock
        for mode in Lighting.allCases { item(mode.title,#selector(lighting(_:)),to:clock,tag:mode.rawValue,checked:scene.light.mode==mode) }
        let flier = NSMenu()
        item("Murmuration",nil,"bird").submenu = flier
        for mode in Formation.allCases { item(mode.title,#selector(formation(_:)),to:flier,tag:mode.rawValue,checked:scene.swarm.enabled && scene.swarm.mode==mode) }
        flier.addItem(.separator())
        item("Off",#selector(formation(_:)),to:flier,tag:-1,checked:!scene.swarm.enabled)
        item(scene.eclipse ? "End Eclipse" : "Summon Eclipse",#selector(eclipse),"circle.lefthalf.filled")
        item("Lantern Festival",#selector(lanterns),"flame")
        item("Call the Cranes",#selector(cranes),"wind")
        menu.addItem(.separator())
        item(pause ? "Resume Motion" : "Pause Motion",#selector(toggle),pause ? "play" : "pause")
        item("Cursor Interaction",#selector(pointer),checked:scene.interactions)
        let speed = NSMenu()
        item("Performance",nil,"speedometer").submenu = speed
        for (i,name) in ["Adaptive","Energy Saver","Smooth · 60 fps"].enumerated() { item(name,#selector(performance(_:)),to:speed,tag:i,checked:quality==i) }
        item("Interaction Guide…",#selector(help),"questionmark.circle")
        menu.addItem(.separator())
        item("Quit Aetheria",#selector(quit),"power").keyEquivalent = "q"
    }
    @objc private func immersive() { preview(film:false) }
    @objc private func movie() { preview(film:true) }
    @objc private func eclipse() { resume(); scene.toggleMoon() }
    @objc private func lanterns() { resume(); scene.festival() }
    @objc private func cranes() { resume(); scene.callCranes() }
    @objc private func toggle() { pause.toggle(); visibility() }
    private func resume() { pause = false; visibility() }
    @objc private func pointer() {
        scene.interactions.toggle()
        UserDefaults.standard.set(!scene.interactions,forKey:"disablePointer")
    }
    @objc private func lighting(_ item:NSMenuItem) {
        resume()
        scene.eclipse = false
        scene.light.set(Lighting(rawValue:item.tag) ?? .local,at:scene.time)
        UserDefaults.standard.set(item.tag,forKey:"lighting")
    }
    @objc private func formation(_ item:NSMenuItem) {
        resume()
        if let f = Formation(rawValue:item.tag) { scene.swarm.choose(f) }
        else { scene.swarm.enabled = false }
        UserDefaults.standard.set(!scene.swarm.enabled,forKey:"hideFlock")
        UserDefaults.standard.set(scene.swarm.mode.rawValue,forKey:"formation")
    }
    @objc private func performance(_ item:NSMenuItem) {
        quality = item.tag
        UserDefaults.standard.set(quality,forKey:"quality")
        sizeDisplay()
    }
    @objc private func help() {
        let alert = NSAlert()
        alert.messageText = "Aetheria"
        alert.informativeText = """
        Move the pointer to lead the flock. Click the open sky to cycle through a heart, infinity and a spiral. Hold to release more lanterns.

        Click the sun or moon for an eclipse. Touch the lake for ripples, the maple for cranes, or the traveler’s lantern for a festival.

        In full screen, press Esc or right-click to return. Click anywhere to end the showcase early.

        Local Time follows your Mac’s clock. Quit Aetheria to reveal your original wallpaper.
        """
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
