import AppKit
import CoreGraphics
import ImageIO
import Foundation

private let cell = CGSize(width: 192, height: 208)
private let rowTimes: [[Double]] = [
    [280,110,110,140,140,320],
    [90,90,90,90,90,90,90,120], [90,90,90,90,90,90,90,120],
    [110,105,110,170], [85,90,95,110,148],
    [140,140,140,140,140,140,140,240],
    [150,150,150,150,150,260], [110,110,110,110,110,190],
    [150,150,150,150,150,280]
].map { $0.map { $0 / 1_000 } }

struct Pose: Equatable {
    let row: Int
    let slot: Int
    static let idle = Pose(row: 0, slot: 0)
}

struct Atlas {
    let original: CGImage
    private let frames: [CGImage]
    init(resource: URL) throws {
        guard let source = CGImageSourceCreateWithURL(resource as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(source, 0, nil),
              img.width == 1536, img.height == 2288 else {
            throw NSError(domain: "ManquAtlas", code: 1)
        }
        original = img
        var out: [CGImage] = []
        for row in 0..<11 {
            for col in 0..<8 {
                guard let frame = img.cropping(to: CGRect(x: col * 192, y: row * 208, width: 192, height: 208)) else {
                    throw NSError(domain: "ManquAtlas", code: 2)
                }
                out.append(frame)
            }
        }
        frames = out
    }
    func image(_ pose: Pose) -> CGImage { frames[pose.row * 8 + pose.slot] }
}

func length(_ x: CGPoint) -> CGFloat { hypot(x.x, x.y) }
func difference(_ a: CGPoint, _ b: CGPoint) -> CGPoint { .init(x: a.x - b.x, y: a.y - b.y) }
func plus(_ a: CGPoint, _ b: CGPoint) -> CGPoint { .init(x: a.x + b.x, y: a.y + b.y) }
func clamp(_ a: CGFloat, _ l: CGFloat, _ h: CGFloat) -> CGFloat { min(max(a, l), h) }
func screenFor(_ p: CGPoint, _ screens: [CGRect]) -> CGRect {
    if let s = screens.first(where: { $0.contains(p) }) { return s }
    return screens.min {
        length(difference(p, clampToScreen(p, $0, 0))) < length(difference(p, clampToScreen(p, $1, 0)))
    } ?? CGRect(x: 0, y: 0, width: 1920, height: 1080)
}
func clampToScreen(_ p: CGPoint, _ s: CGRect, _ pad: CGFloat) -> CGPoint {
    let dx = min(pad, s.width / 2), dy = min(pad, s.height / 2)
    return .init(x: clamp(p.x, s.minX + dx, s.maxX - dx), y: clamp(p.y, s.minY + dy, s.maxY - dy))
}
func poseAt(_ row: Int, _ t: Double) -> Pose {
    let times = rowTimes[row]
    var phase = max(0, t).truncatingRemainder(dividingBy: times.reduce(0,+))
    for (i,time) in times.enumerated() {
        if phase < time { return Pose(row: row, slot: i) }
        phase -= time
    }
    return Pose(row: row, slot: times.count - 1)
}
func looking(_ v: CGPoint) -> Pose {
    // The PetViewer atlas starts at up and goes clockwise. AppKit y goes up.
    let index = (Int((atan2(v.x, v.y) / (.pi / 8)).rounded()) + 16) % 16
    return Pose(row: 9 + index / 8, slot: index % 8)
}

struct Tick {
    var position: CGPoint
    var pose: Pose
    var speed: Double
    var rippleAge: Double?
    var resting: Bool
}

struct Follower {
    private var initialized = false
    private var lastMouse = CGPoint.zero
    private var side: CGFloat = -1
    private var lastMove = 0.0
    private var lastClock = 0.0
    private var buttons: Int = 0
    private var clickStart: Double?
    private var clickRow = 4
    private var row: Int = 0
    private var rowStart = 0.0
    private var pos = CGPoint.zero
    private var speed = 0.0

    mutating func tick(pointer: CGPoint, pressed: Int, time: Double, size: CGFloat, screens: [CGRect], reactions: Bool) -> Tick {
        let screen = screenFor(pointer, screens)
        let gap = size * 0.68 + 12
        if pointer.x - screen.minX < gap + size/2 + 8 { side = 1 }
        else if screen.maxX - pointer.x < gap + size/2 + 8 { side = -1 }
        let target = clampToScreen(plus(pointer, CGPoint(x: side * gap, y: -(size * 0.24 + 5))), screen, size/2 + 3)
        if !initialized {
            initialized = true
            pos = target
            lastMouse = pointer
            lastMove = time
            lastClock = time
            rowStart = time
            buttons = pressed
        }
        let dt = clamp(time - lastClock, 1 / 240, 1 / 14)
        let mouseDelta = difference(pointer, lastMouse)
        if length(mouseDelta) >= 1.1 {
            lastMove = time
            lastMouse = pointer
        }
        lastClock = time
        let freshClick = pressed & ~buttons
        buttons = pressed
        if reactions && freshClick != 0 {
            clickStart = time
            clickRow = (freshClick & 1) != 0 ? 4 : 3
            lastMove = time
        }
        if !reactions { clickStart = nil }

        let travel = difference(target, pos)
        let distance = length(travel)
        // Re-home across disconnected displays rather than drawing through the gap.
        if !screens.isEmpty && !screens.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(pos) }) {
            pos = target
        } else if distance > 0.24 {
            let step = min(distance, min(1_400 * dt, max(20 * dt, distance * (1 - exp(-8.7 * dt)))))
            pos = plus(pos, CGPoint(x: travel.x * step / distance, y: travel.y * step / distance))
            speed += (step / dt - speed) * (1 - exp(-13 * dt))
        } else {
            speed *= exp(-15 * dt)
        }
        let still = time - lastMove
        let tapAge = clickStart.map { time - $0 }
        let rest = still > 8 && distance < 1.0
        let selected: Int
        if let tapAge, tapAge < rowTimes[clickRow].reduce(0,+), distance < size * 4 {
            selected = clickRow
        } else if distance > max(5, size * 0.14) || speed > 42 {
            selected = abs(travel.x) < abs(travel.y) * 0.22 ? 7 : (travel.x >= 0 ? 1 : 2)
        } else if rest {
            selected = 5
        } else if still < 1.15 {
            selected = -1
        } else if still > 3.7 {
            selected = 6
        } else {
            selected = 0
        }
        if selected != row || (freshClick != 0 && selected == clickRow) {
            row = selected
            rowStart = time
        }
        let pose: Pose
        if row < 0 { pose = looking(difference(pointer, pos)) }
        else if row == 5 {
            // Reuse the existing slumping drawing as a brief wind-down, then curl up.
            pose = Pose(row: 5, slot: [0,1,2,3][min(3, Int((time - rowStart) / 0.145))])
        } else {
            let start = (row == clickRow ? clickStart : nil) ?? rowStart
            pose = poseAt(row, time - start)
        }
        return Tick(position: pos, pose: pose, speed: speed, rippleAge: tapAge.flatMap { $0 < 0.32 ? $0 : nil }, resting: rest)
    }
}

func drawAtlas(_ atlas: Atlas, pose: Pose, in context: CGContext, rect: CGRect) {
    context.interpolationQuality = .high
    context.draw(atlas.image(pose), in: rect)
}

final class PetView: NSView {
    let atlas: Atlas
    var pose = Pose.idle { didSet { if pose != oldValue { needsDisplay = true } } }
    init(_ atlas: Atlas) { self.atlas = atlas; super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        drawAtlas(atlas, pose: pose, in: context, rect: bounds.insetBy(dx: 1, dy: 1))
    }
}

final class MarkerView: NSView {
    var replacement = false
    var pulse: Double?
    override func draw(_ dirtyRect: NSRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        if let pulse {
            let t = CGFloat(pulse) / 0.32
            let radius = 3 + t * 11
            NSColor(srgbRed: 0.52, green: 0.48, blue: 0.84, alpha: 0.85 * (1-t)).setStroke()
            let ring = NSBezierPath(ovalIn: CGRect(x: center.x-radius, y: center.y-radius, width: 2*radius, height: 2*radius))
            ring.lineWidth = 1.7
            ring.stroke()
        }
        if replacement {
            let radius: CGFloat = 3
            let dot = NSBezierPath(ovalIn: CGRect(x: center.x-radius, y: center.y-radius, width: 2*radius, height: 2*radius))
            NSColor(srgbRed: 0.31, green: 0.23, blue: 0.60, alpha: 1).setFill()
            dot.fill()
            NSColor.white.setStroke()
            dot.lineWidth = 1
            dot.stroke()
        }
    }
}

final class Overlay: NSPanel {
    init(_ view: NSView, size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        ignoresMouseEvents = true; isMovable = false; hidesOnDeactivate = false; isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        animationBehavior = .none
        contentView = view
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    func setCenter(_ p: CGPoint) { setFrameOrigin(CGPoint(x: p.x - frame.width/2, y: p.y - frame.height/2)) }
}

final class CursorApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let atlas: Atlas
    let test: Bool
    let prefs = UserDefaults.standard
    let pet: PetView
    let marker = MarkerView()
    let petPanel: Overlay
    let markerPanel: Overlay
    var timer: Timer?
    var follower = Follower()
    var status: NSStatusItem?
    var menu: NSMenu?
    var screens: [CGRect] = []
    var wasReplacing = false
    var menuOpen = false
    var visible = true
    var sizeIndex = 1
    var replacePointer = false
    var effects = true
    let sizes: [CGFloat] = [44, 62, 84]

    init(atlas: Atlas, test: Bool) {
        self.atlas = atlas
        self.test = test
        pet = PetView(atlas)
        petPanel = Overlay(pet, size: CGSize(width: 62, height: 62 * cell.height / cell.width))
        markerPanel = Overlay(marker, size: CGSize(width: 36, height: 36))
        super.init()
        if !test {
            if let value = prefs.object(forKey: "sizeIndex") as? Int, sizes.indices.contains(value) { sizeIndex = value }
            replacePointer = prefs.bool(forKey: "replacePointer")
            effects = prefs.object(forKey: "effects") as? Bool ?? true
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        screens = NSScreen.screens.map(\.frame)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        configureSize()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = status?.button {
            b.toolTip = "满区鼠标 · Manqu Cursor"
            b.setAccessibilityLabel("满区鼠标")
            if let url = Bundle.main.url(forResource: "favicon", withExtension: "png"), let icon = NSImage(contentsOf: url) {
                icon.size = NSSize(width: 20, height: 20)
                b.image = icon
            } else {
                b.title = "满"
            }
        }
        refreshMenu()
        guard !test else { runWindowTest(); return }
        apply()
    }

    @objc func screenChanged() { screens = NSScreen.screens.map(\.frame); follower = Follower() }
    func refreshMenu() {
        let m = NSMenu();m.delegate = self
        let heading = NSMenuItem(title: "满区鼠标  ·  Manqu", action: nil, keyEquivalent: "")
        m.addItem(heading); m.addItem(.separator())
        func action(_ title: String, _ selector: Selector, state: Bool = false, key: String = "") -> NSMenuItem {
            let i = NSMenuItem(title: title, action: selector, keyEquivalent: key)
            i.target = self; i.state = state ? .on : .off
            return i
        }
        m.addItem(action(visible ? "暂时收起满区" : "叫出满区", #selector(toggleVisible), key: "p"))
        m.addItem(action("使用紫色光点替代系统箭头", #selector(togglePointer), state: replacePointer))
        m.addItem(action("点击动效", #selector(toggleEffects), state: effects))
        let sizeItem = NSMenuItem(title: "满区大小", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (i,title) in ["小","中","大"].enumerated() {
            let a = action(title,#selector(changeSize(_:)),state: i == sizeIndex); a.tag = i; sizeMenu.addItem(a)
        }
        m.setSubmenu(sizeMenu, for: sizeItem);m.addItem(sizeItem);m.addItem(.separator())
        m.addItem(action("退出满区鼠标", #selector(quit), key: "q"))
        menu = m; status?.menu = m
    }
    func menuWillOpen(_ menu: NSMenu) { menuOpen = true; restorePointer() }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false }
    @objc func toggleVisible() { visible.toggle(); apply(); refreshMenu() }
    @objc func togglePointer() {
        replacePointer.toggle(); prefs.set(replacePointer, forKey:"replacePointer")
        if !replacePointer { restorePointer() }
        refreshMenu()
    }
    @objc func toggleEffects() { effects.toggle();prefs.set(effects,forKey:"effects");refreshMenu() }
    @objc func changeSize(_ item: NSMenuItem) {
        guard sizes.indices.contains(item.tag) else { return }
        sizeIndex = item.tag; prefs.set(sizeIndex,forKey:"sizeIndex"); configureSize();refreshMenu()
    }
    func configureSize() { let w=sizes[sizeIndex];petPanel.setContentSize(CGSize(width:w,height:w*cell.height/cell.width)) }
    @objc func quit() { NSApp.terminate(nil) }
    func restorePointer() { if wasReplacing { NSCursor.setHiddenUntilMouseMoves(false); wasReplacing = false } }
    func applicationWillTerminate(_ notification: Notification) { restorePointer(); timer?.invalidate() }
    func apply() {
        timer?.invalidate();timer = nil
        guard visible else { restorePointer();petPanel.orderOut(nil);markerPanel.orderOut(nil);return }
        follower = Follower();render()
        petPanel.orderFrontRegardless()
        let timer = Timer(timeInterval: 1/60.0,repeats:true) { [weak self] _ in self?.render() }
        timer.tolerance = 0.003
        RunLoop.main.add(timer, forMode:.common)
        self.timer = timer
    }
    func draw(_ tick: Tick, pointer: CGPoint, replacement: Bool) {
        pet.pose = tick.pose
        if length(difference(tick.position, CGPoint(x: petPanel.frame.midX, y: petPanel.frame.midY))) > 0.21 {
            petPanel.setCenter(tick.position)
        }
        if replacement || tick.rippleAge != nil {
            marker.replacement = replacement;marker.pulse = tick.rippleAge;marker.needsDisplay = true
            if length(difference(pointer, CGPoint(x: markerPanel.frame.midX, y: markerPanel.frame.midY))) > 0.21 {
                markerPanel.setCenter(pointer)
            }
            if !markerPanel.isVisible { markerPanel.orderFrontRegardless() }
        } else if markerPanel.isVisible { markerPanel.orderOut(nil) }
    }
    func render() {
        let p = NSEvent.mouseLocation
        let tick = follower.tick(pointer:p, pressed:NSEvent.pressedMouseButtons, time:ProcessInfo.processInfo.systemUptime,
                                 size:sizes[sizeIndex], screens:screens,reactions:effects)
        // Don't hide at screen edges, in the menu bar, or while our menu is open.
        // No display-wide hide counter or event tap: motion auto-restores the arrow
        // if this process stops before it can explicitly restore it.
        let onBar = NSScreen.screens.first(where:{ $0.frame.contains(p) }).map { p.y >= $0.visibleFrame.maxY } ?? true
        let replacing = replacePointer && !onBar && !menuOpen
        draw(tick,pointer:p,replacement:replacing)
        if replacing && markerPanel.isVisible {
            NSCursor.setHiddenUntilMouseMoves(true); wasReplacing = true
        } else { restorePointer() }
    }

    func runWindowTest() {
        guard let screen = screens.first, screen.width > 120 && screen.height > 120 else {
            FileHandle.standardError.write(Data("WINDOW TEST requires a logged-in GUI desktop\n".utf8));exit(2)
        }
        precondition(petPanel.ignoresMouseEvents && !petPanel.canBecomeKey && !petPanel.isOpaque)
        precondition(markerPanel.ignoresMouseEvents && !markerPanel.canBecomeKey && !markerPanel.isOpaque)
        precondition(status?.menu?.items.count == 8)
        let p = CGPoint(x:screen.midX,y:screen.midY)
        let test = follower.tick(pointer:p,pressed:0,time:1,size:62,screens:screens,reactions:true)
        draw(test,pointer:p,replacement:false)
        petPanel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now()+0.22) {
            precondition(self.petPanel.isVisible && self.petPanel.windowNumber > 0)
            precondition(!self.markerPanel.isVisible)
            let click = self.follower.tick(pointer:p,pressed:1,time:1.017,size:62,screens:self.screens,reactions:true)
            self.draw(click,pointer:p,replacement:false)
            precondition(self.markerPanel.isVisible && self.markerPanel.windowNumber > 0 && click.pose.row == 4)
            self.petPanel.orderOut(nil);self.markerPanel.orderOut(nil)
            precondition(!self.petPanel.isVisible && !self.markerPanel.isVisible && !self.wasReplacing)
            print("PASS AppKit: status menu, transparent non-key click-through panels, actual window orders, click animation, clean hide")
            NSApp.terminate(nil)
        }
    }
}

func selfTest(_ atlas: Atlas) {
    for i in 0..<16 {
        let angle=Double(i) * .pi/8
        precondition(looking(.init(x:sin(angle),y:cos(angle))) == Pose(row:9+i/8,slot:i%8))
        let image=atlas.image(Pose(row:9+i/8,slot:i%8))
        precondition(image.width==192 && image.height==208)
    }
    func nonTransparent(_ pose:Pose) -> Int {
        let im=atlas.image(pose);var pixels=[UInt8](repeating:0,count:192*208*4)
        return pixels.withUnsafeMutableBytes { buf in
            let ctx=CGContext(data:buf.baseAddress,width:192,height:208,bitsPerComponent:8,bytesPerRow:192*4,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(im,in:CGRect(origin:.zero,size:cell));ctx.flush()
            return stride(from:3,to:buf.count,by:4).reduce(0) { $0 + (buf[$1] > 24 ? 1 : 0) }
        }
    }
    for row in 0..<11 {
        let slots = row >= 9 ? 8 : rowTimes[row].count
        for slot in 0..<slots { precondition(nonTransparent(Pose(row:row,slot:slot)) > 1500) }
    }
    let screens=[CGRect(x:0,y:0,width:900,height:650),CGRect(x:-700,y:40,width:700,height:520)]
    var f=Follower()
    let p=CGPoint(x:500,y:400)
    let a=f.tick(pointer:p,pressed:0,time:1,size:62,screens:screens,reactions:true)
    precondition(a.pose.row == 9 && a.position.x < p.x)
    let right=CGPoint(x:800,y:400)
    let b=f.tick(pointer:right,pressed:0,time:1.017,size:62,screens:screens,reactions:true)
    precondition(b.pose.row == 1 && b.position.x > a.position.x && b.position.x < right.x)
    var last=b
    for i in 2...180 { last=f.tick(pointer:right,pressed:0,time:1+Double(i)/60,size:62,screens:screens,reactions:true) }
    precondition(last.pose.row == 0 && last.speed < 1)
    let clicked=f.tick(pointer:right,pressed:1,time:4.017,size:62,screens:screens,reactions:true)
    precondition(clicked.pose.row==4 && clicked.rippleAge==0)
    let held=f.tick(pointer:right,pressed:1,time:4.56,size:62,screens:screens,reactions:true)
    precondition(held.rippleAge == nil && held.pose.row != 4)
    _=f.tick(pointer:right,pressed:0,time:4.6,size:62,screens:screens,reactions:true)
    let rightClick=f.tick(pointer:right,pressed:2,time:4.65,size:62,screens:screens,reactions:true)
    precondition(rightClick.pose.row==3)
    let resting=f.tick(pointer:right,pressed:0,time:14,size:62,screens:screens,reactions:true)
    precondition(resting.resting && resting.pose.row==5)
    let wake=f.tick(pointer:CGPoint(x:620,y:370),pressed:0,time:14.02,size:62,screens:screens,reactions:true)
    precondition(!wake.resting && wake.pose.row==2)
    var edge=Follower()
    let far=edge.tick(pointer:CGPoint(x:-697,y:558),pressed:0,time:1,size:84,screens:screens,reactions:false)
    precondition(far.position.x > -697 && screens[1].contains(far.position))
    let silent=edge.tick(pointer:CGPoint(x:-697,y:558),pressed:1,time:1.1,size:84,screens:screens,reactions:false)
    precondition(silent.rippleAge == nil)
    print("PASS atlas: authentic 1536×2288 WebP; all 73 expected frames and 16 direction maps")
    print("PASS motion: lag, left/right movement, tracked button edges, separate rest/wake, edge and second display, reactions off")
}

guard let url = Bundle.main.url(forResource:"spritesheet",withExtension:"webp"),
      let atlas = try? Atlas(resource:url) else {
    FileHandle.standardError.write(Data("满区素材没有正确载入。请重新解压完整 App。\n".utf8));exit(2)
}
let arguments=CommandLine.arguments
if arguments.contains("--self-test") { selfTest(atlas);exit(0) }
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate=CursorApp(atlas:atlas,test:arguments.contains("--window-test"))
app.delegate=delegate
withExtendedLifetime(delegate) { app.run() }
