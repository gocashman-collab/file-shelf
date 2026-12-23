import AppKit
import Quartz
import QuickLookThumbnailing
import ServiceManagement

/// Fires after 4 quick left-right direction changes.
struct Jiggle {
    private var extreme: CGFloat?, direction: CGFloat = 1, turns: [TimeInterval] = []

    mutating func add(x: CGFloat, at time: TimeInterval) -> Bool {
        guard let last = extreme else { extreme = x; return false }
        if (x - last) * direction > 0 { extreme = x; return false }
        guard abs(x - last) >= 40 else { return false } // swing size in points: raise if it opens by accident
        direction = -direction
        extreme = x
        turns = turns.filter { time - $0 < 0.8 } + [time]
        guard turns.count >= 4 else { return false }
        turns = []
        return true
    }
}

enum Item: Equatable {
    case file(URL, NSURL?) // the second is a reference that still finds the file after it is moved
    case link(URL)
    case text(String)

    static func == (a: Item, b: Item) -> Bool {
        switch (a, b) {
        case let (.file(x, _), .file(y, _)), let (.link(x), .link(y)): return x == y
        case let (.text(x), .text(y)): return x == y
        default: return false
        }
    }

    init(file url: URL) { self = .file(url.standardizedFileURL, (url as NSURL).fileReferenceURL() as NSURL?) }

    /// The item where it is now, or nil if its file is gone or in the Trash.
    var current: Item? {
        guard case let .file(url, reference) = self else { return self }
        if FileManager.default.fileExists(atPath: url.path) { return self }
        guard let moved = reference?.filePathURL, !moved.path.contains("/.Trash/") else { return nil }
        return Item(file: moved)
    }

    var pasteboardWriter: NSPasteboardWriting {
        switch self {
        case let .file(url, _), let .link(url): return url as NSURL
        case let .text(text): return text as NSString
        }
    }

    var name: String {
        switch self {
        case let .file(url, _): return FileManager.default.displayName(atPath: url.path)
        case let .link(url): return url.absoluteString
        case let .text(text): return text.split(whereSeparator: \.isWhitespace).prefix(12).joined(separator: " ")
        }
    }

    var detail: String {
        switch self {
        case .link: return "Link"
        case .text: return "Text"
        case let .file(url, _):
            let info = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
            if info?.isPackage == true { return "" }
            if info?.isDirectory == true { return "Folder" }
            return ByteCountFormatter.string(fromByteCount: Int64(info?.fileSize ?? 0), countStyle: .file)
        }
    }

    /// Links and text become small files, for Quick Look and zipping.
    func asFile() throws -> URL {
        switch self {
        case let .file(url, _): return url
        case let .link(url):
            // A crafted link can hide "../" in its host, so only plain name characters get through.
            let host = (url.host ?? "Link").filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }.prefix(100)
            let file = try newFolder().appendingPathComponent("\(host).webloc")
            try PropertyListEncoder().encode(["URL": url.absoluteString]).write(to: file)
            return file
        case let .text(text):
            let file = try newFolder().appendingPathComponent("Text.txt")
            try text.write(to: file, atomically: true, encoding: .utf8)
            return file
        }
    }
}

struct ShelfList {
    private(set) var items: [Item] = []
    private var before: [Item] = []
    var canPutBack: Bool { before.contains { !items.contains($0) } }

    mutating func add(_ new: [Item]) { for item in new where !items.contains(item) { items.append(item) } }

    mutating func remove(_ gone: [Item]) {
        before = items
        items.removeAll(where: gone.contains)
    }

    /// Undoes the last removal, each item back in its old place.
    mutating func putBack() {
        let added = items.filter { !before.contains($0) }
        items = []
        add(before.compactMap(\.current) + added)
        before = []
    }

    mutating func dropMissing() { items = items.compactMap(\.current) }
}

/// Holds files the shelf makes itself: zips, and images dragged from web pages. Emptied on quit and at startup.
let madeFiles = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "FileShelf")/Made")

func newFolder() throws -> URL {
    let folder = madeFiles.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    return folder
}

func zip(_ items: [Item]) throws -> Item {
    let stage = try newFolder()
    defer { try? FileManager.default.removeItem(at: stage) }
    let sources = try items.map { try $0.asFile() }
    for source in sources {
        let base = source.deletingPathExtension().lastPathComponent, ext = source.pathExtension
        var target = stage.appendingPathComponent(source.lastPathComponent), n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = stage.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1
        }
        try FileManager.default.copyItem(at: source, to: target)
    }
    let name = sources.count == 1 ? sources[0].deletingPathExtension().lastPathComponent : "Archive"
    let archive = try newFolder().appendingPathComponent("\(name).zip")
    let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", "--sequesterRsrc", stage.path, archive.path])
    ditto.waitUntilExit()
    guard ditto.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    return Item(file: archive)
}

extension NSColor {
    static func pair(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { look in
            let hex = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }
    static let surface = pair(0xffffff, 0x19191b), raised = pair(0xf0f0f1, 0x29292c), hairline = pair(0xdcdcde, 0x37373a)
    static let ink = pair(0x171717, 0xededed), quiet = pair(0x666666, 0xa1a1a6), amber = pair(0xb45309, 0xf0a63a)
}

final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true } // a borderless panel refuses the keyboard otherwise
}

final class ShelfRow: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawSelection(in dirtyRect: NSRect) {
        NSColor.raised.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
    }
}

/// A small red dot that shows an x under the pointer.
final class CloseButton: NSButton {
    private var hovering = false { didSet { needsDisplay = true } }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let dot = NSRect(x: bounds.midX - 6, y: bounds.midY - 6, width: 12, height: 12)
        NSColor.pair(isHighlighted ? 0xc9443d : 0xff5f57, isHighlighted ? 0xc9443d : 0xff5f57).setFill()
        NSBezierPath(ovalIn: dot).fill()
        guard hovering else { return }
        let cross = NSBezierPath(), arm = dot.insetBy(dx: 3.75, dy: 3.75)
        cross.move(to: NSPoint(x: arm.minX, y: arm.minY)); cross.line(to: NSPoint(x: arm.maxX, y: arm.maxY))
        cross.move(to: NSPoint(x: arm.minX, y: arm.maxY)); cross.line(to: NSPoint(x: arm.maxX, y: arm.minY))
        cross.lineWidth = 1.25
        cross.lineCapStyle = .round
        NSColor.pair(0x6b0f0a, 0x6b0f0a).setStroke()
        cross.stroke()
    }
}

final class ShelfTable: NSTableView {
    weak var shelf: Shelf?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.specialKey == .delete { shelf?.removeSelected() }
        else if event.charactersIgnoringModifiers == " " { shelf?.preview() }
        else if event.keyCode == 53 { shelf?.hide() } // Escape
        else { super.keyDown(with: event) }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "a": selectAll(nil)
        case "c": shelf?.copyItems()
        case "v": shelf?.paste()
        case "z": shelf?.putBack()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = shelf }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

// shortcut: the list lives in memory only; save bookmarks if the shelf must survive a restart.
final class Shelf: NSObject, NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate,
                   NSMenuItemValidation, NSSharingServicePickerDelegate, QLPreviewPanelDataSource {
    private let width: CGFloat = 280, header: CGFloat = 44, rowHeight: CGFloat = 40, pad: CGFloat = 8
    private var list = ShelfList()
    private var jiggle = Jiggle()
    private var dragCount = 0
    private var dragged: [Item] = []
    private var thumbnails: [URL: NSImage] = [:]
    private var previews: [URL] = []
    private let pinHelp = "Keep the shelf open until you close it", unpinHelp = "Let the shelf close by itself again"
    private var pinned = false, sharing = false, hiding = false
    private var lastUsed = Date()
    private var timer: Timer?
    private let table = ShelfTable()
    private let box = NSBox()
    private let scroll = NSScrollView()
    private let title = NSTextField(labelWithString: "")
    private let emptyLabel = NSTextField(labelWithString: "Files, images, links or text")
    private var buttons: [NSButton] = []
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = ShelfPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 104),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let accepted: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .string, .png, .tiff]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    func applicationDidFinishLaunching(_ note: Notification) {
        buildPanel()
        let menu = NSMenu()
        for (name, action) in [("Show Shelf", #selector(show)), ("Paste onto Shelf", #selector(paste)),
                               ("Put Back Last Removed", #selector(putBack)), ("Clear Shelf", #selector(clear))] {
            menu.addItem(withTitle: name, action: action, keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit File Shelf", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        table.menu = menu
        statusItem.menu = menu
        statusItem.button?.image = NSImage(systemSymbolName: "tray.full", accessibilityDescription: "File Shelf")
        for window in [panel, statusItem.button?.window].compactMap({ $0 }) { // both take drops
            window.registerForDraggedTypes(accepted)
            window.delegate = self
        }
        reload()
        try? FileManager.default.removeItem(at: madeFiles) // left behind if the last run was cut short
        NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged]) { [unowned self] in track($0) }
    }

    func applicationWillTerminate(_ note: Notification) { try? FileManager.default.removeItem(at: madeFiles) }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do { if service.status == .enabled { try service.unregister() } else { try service.register() } }
        catch {
            NSLog("File Shelf: could not change opening at login: \(error)")
            let alert = NSAlert()
            alert.messageText = "macOS did not change Open at Login"
            alert.informativeText = "Remove File Shelf from the Open at Login list in System Settings, then try again."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
            return
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    private func buildPanel() {
        table.addTableColumn(NSTableColumn(identifier: .init("file")))
        table.headerView = nil
        table.style = .plain
        table.rowHeight = rowHeight
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.dataSource = self
        table.delegate = self
        table.shelf = self
        table.setAccessibilityLabel("Items on the shelf")
        table.setDraggingSourceOperationMask([.copy, .move, .generic, .link], forLocal: false)
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay

        title.font = .systemFont(ofSize: 13, weight: .medium)
        title.textColor = .ink
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        emptyLabel.font = .systemFont(ofSize: 12)
        emptyLabel.textColor = .quiet
        buttons = [button("square.and.arrow.up", "Share the selected items with AirDrop, Mail, Messages and more", #selector(share)),
                   button("doc.on.doc", "Copy the selected items, to paste somewhere else", #selector(copyItems)),
                   button("doc.zipper", "Zip the selected items into one file", #selector(zipItems)),
                   button("pin", pinHelp, #selector(togglePin))]
        let close = CloseButton(title: "", target: self, action: #selector(hide))
        close.toolTip = "Close the shelf. Your items stay on it"
        close.setAccessibilityLabel("Close")
        close.widthAnchor.constraint(equalToConstant: 20).isActive = true
        close.heightAnchor.constraint(equalToConstant: 20).isActive = true
        let bar = NSStackView(views: [close, title] + buttons)
        bar.distribution = .fill
        bar.spacing = 0
        bar.setCustomSpacing(8, after: close)
        bar.setCustomSpacing(8, after: title)

        let content = NSView()
        for view in [bar, scroll, emptyLabel] { view.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(view) }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor),
            bar.heightAnchor.constraint(equalToConstant: header),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12), // dot lines up with the rows
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -pad),
            scroll.topAnchor.constraint(equalTo: bar.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: pad),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -pad),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -pad),
            emptyLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            emptyLabel.topAnchor.constraint(equalTo: bar.bottomAnchor),
        ])
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = 14
        box.fillColor = .surface
        box.contentViewMargins = .zero
        box.contentView = content
        highlight(false)
        panel.contentView = box
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none // macOS would shrink the panel on top of the fade
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.title = "File Shelf"
        panel.allowsToolTipsWhenApplicationIsInactive = true // the app is never in front
        UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 400])
    }

    private func button(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let button = NSButton(image: icon(symbol, label), target: self, action: action)
        button.bezelStyle = .accessoryBarAction
        button.showsBorderOnlyWhileMouseInside = true
        button.contentTintColor = .quiet
        button.toolTip = label
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        return button
    }

    private func icon(_ symbol: String, _ label: String?) -> NSImage {
        (NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage())
            .withSymbolConfiguration(.init(pointSize: 13, weight: .regular)) ?? NSImage()
    }

    private func highlight(_ on: Bool) {
        box.borderColor = on ? .amber : .hairline
        box.borderWidth = on ? 2 : 1
    }

    // MARK: Showing and hiding

    private func track(_ event: NSEvent) {
        let drag = NSPasteboard(name: .drag)
        if event.type == .leftMouseDown { dragCount = drag.changeCount; return }
        // Ignore jiggles while selecting text or moving a window: only a drag the shelf can hold counts.
        if event.type == .leftMouseDragged,
           drag.changeCount == dragCount || drag.availableType(from: accepted) == nil { return }
        if jiggle.add(x: NSEvent.mouseLocation.x, at: event.timestamp), !panel.isVisible || hiding { show() }
    }

    @objc private func show() {
        list.dropMissing()
        reload()
        let mouse = NSEvent.mouseLocation, size = panel.frame.size
        let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        panel.setFrameOrigin(NSPoint(x: min(max(mouse.x + 30, screen.minX), screen.maxX - size.width),
                                     y: min(max(mouse.y - size.height / 2, screen.minY), screen.maxY - size.height)))
        hiding = false
        panel.ignoresMouseEvents = false
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        fade(to: 1)
        lastUsed = Date()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [unowned self] _ in hideIfUnused() }
    }

    /// Goes away 3 seconds after the pointer leaves, but never in the middle of something.
    private func hideIfUnused() {
        let previewing = QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
        if pinned || sharing || previewing || NSEvent.pressedMouseButtons != 0 || panel.frame.contains(NSEvent.mouseLocation) {
            lastUsed = Date()
        } else if Date().timeIntervalSince(lastUsed) > 3 { hide() }
    }

    @objc func hide() {
        timer?.invalidate()
        hiding = true
        panel.ignoresMouseEvents = true
        fade(to: 0, over: 0.45) { [self] in if hiding { panel.orderOut(nil); hiding = false } }
    }

    private func fade(to alpha: CGFloat, over seconds: TimeInterval = 0.18, then done: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup({
            $0.duration = seconds
            $0.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = alpha
        }, completionHandler: done)
    }

    private func reload() {
        let items = list.items
        table.reloadData()
        table.selectAll(nil) // so one drag takes everything
        let word = items.allSatisfy { if case .file = $0 { return true } else { return false } } ? "file" : "item"
        title.stringValue = items.isEmpty ? "Drop here" : "\(items.count) \(word)\(items.count == 1 ? "" : "s")"
        emptyLabel.isHidden = !items.isEmpty
        scroll.isHidden = items.isEmpty
        for button in buttons.prefix(3) { button.isEnabled = !items.isEmpty }
        let height = header + pad + (items.isEmpty ? 24 : rowHeight * CGFloat(min(items.count, 8)))
        panel.setFrame(NSRect(x: panel.frame.minX, y: panel.frame.maxY - height, width: width, height: height), display: true)
        panel.invalidateShadow()
        lastUsed = Date()
    }

    // MARK: Actions

    private var selected: [Item] {
        // While the emptied shelf fades out, the table still shows rows that are already gone.
        let rows = table.selectedRowIndexes.filter(list.items.indices.contains)
        return rows.isEmpty ? list.items : rows.map { list.items[$0] }
    }

    private func add(_ items: [Item]) { list.add(items); reload() }

    /// Takes items off the shelf; the files themselves are untouched.
    private func remove(_ gone: [Item]) {
        list.remove(gone)
        // Emptied: fade out as it looks now. Shrinking to the empty layout first would make it jump.
        if list.items.isEmpty && !pinned && panel.isVisible { hide() } else { reload() }
    }

    func removeSelected() { if !table.selectedRowIndexes.isEmpty { remove(selected) } }
    @objc private func clear() { remove(list.items) }
    @objc func putBack() { if list.canPutBack { list.putBack(); show() } }
    @objc func paste() { if take(NSPasteboard.general) { show() } else { NSSound.beep() } }

    @objc func copyItems() {
        guard !list.items.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(selected.map(\.pasteboardWriter))
        buttons[1].image = icon("checkmark", "Copied")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in buttons[1].image = icon("doc.on.doc", "Copy") }
    }

    @objc private func share(_ sender: NSButton) {
        let picker = NSSharingServicePicker(items: selected.map { item -> Any in
            switch item {
            case let .file(url, _), let .link(url): return url
            case let .text(text): return text
            }
        })
        picker.delegate = self
        sharing = true
        picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) { sharing = false }

    @objc private func zipItems() {
        let items = selected
        title.stringValue = "Zipping"
        buttons[2].isEnabled = false
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try zip(items) }
            DispatchQueue.main.async { [self] in
                switch result {
                case let .success(archive):
                    add([archive])
                    table.selectRowIndexes([list.items.count - 1], byExtendingSelection: false)
                    table.scrollRowToVisible(list.items.count - 1)
                case let .failure(error):
                    NSLog("File Shelf: could not zip: \(error)")
                    reload()
                    title.stringValue = "Could not zip"
                }
            }
        }
    }

    @objc private func togglePin() {
        pinned.toggle()
        buttons[3].image = icon(pinned ? "pin.fill" : "pin", pinned ? unpinHelp : pinHelp)
        buttons[3].contentTintColor = pinned ? .amber : .quiet
        buttons[3].toolTip = pinned ? unpinHelp : pinHelp
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(clear): return !list.items.isEmpty
        case #selector(putBack): return list.canPutBack
        case #selector(paste): return NSPasteboard.general.availableType(from: accepted) != nil
        case #selector(toggleLogin): item.state = SMAppService.mainApp.status == .enabled ? .on : .off; return true
        default: return true
        }
    }

    func preview() {
        guard let quickLook = QLPreviewPanel.shared() else { return }
        if quickLook.isVisible { quickLook.orderOut(nil); return }
        previews = selected.compactMap { try? $0.asFile() }
        guard !previews.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)
        quickLook.makeKeyAndOrderFront(nil)
        quickLook.reloadData()
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previews.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { previews[index] as NSURL }

    // MARK: Taking things in

    @objc func draggingEntered(_ drag: NSDraggingInfo) -> NSDragOperation {
        guard drag.draggingSource as? NSTableView !== table else { return [] }
        highlight(true)
        // Sources may offer only some of these; never answer .move, which would let the source delete its file.
        return [.generic, .copy, .link].first { drag.draggingSourceOperationMask.contains($0) } ?? []
    }

    @objc func draggingExited(_ drag: NSDraggingInfo?) { highlight(false) }

    @objc func performDragOperation(_ drag: NSDraggingInfo) -> Bool {
        highlight(false)
        guard take(drag.draggingPasteboard) else { return false }
        if !panel.isVisible { show() } // dropped on the menu bar icon
        return true
    }

    private func take(_ board: NSPasteboard) -> Bool {
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            add(files.map(Item.init(file:)))
        } else if let promises = board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver], !promises.isEmpty {
            receive(promises)
        } else if board.availableType(from: [.URL, .string]) == nil, let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            do {
                let file = try newFolder().appendingPathComponent("Image.png")
                try png.write(to: file)
                add([Item(file: file)])
            } catch { NSLog("File Shelf: could not save image: \(error)"); return false }
        } else if let links = board.readObjects(forClasses: [NSURL.self]) as? [URL], !links.isEmpty {
            add(links.map(Item.link))
        } else if let texts = board.readObjects(forClasses: [NSString.self]) as? [String], !texts.isEmpty {
            add(texts.map(Item.text))
        } else { return false }
        return true
    }

    /// Files that the other app still has to write (web images, mail attachments). They can finish in any order.
    private func receive(_ promises: [NSFilePromiseReceiver]) {
        var arrived: [(promise: Int, file: Int, url: URL)] = [], finished = 0, expected = 0
        title.stringValue = "Adding"
        for (index, promise) in promises.enumerated() {
            guard let folder = try? newFolder() else { continue }
            promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: OperationQueue()) { url, error in
                DispatchQueue.main.async { [self] in
                    if let error { NSLog("File Shelf: could not receive a file: \(error)") }
                    else { arrived.append((index, promise.fileNames.firstIndex(of: url.lastPathComponent) ?? .max, url)) }
                    finished += 1
                    if finished == expected { add(arrived.sorted { ($0.promise, $0.file) < ($1.promise, $1.file) }.map { Item(file: $0.url) }) }
                }
            }
            expected += max(1, promise.fileNames.count)
        }
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { list.items.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { ShelfRow() }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let item = list.items[row]
        let name = NSTextField(labelWithString: item.name)
        name.font = .systemFont(ofSize: 13)
        name.textColor = .ink
        name.lineBreakMode = .byTruncatingMiddle
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let detail = NSTextField(labelWithString: item.detail)
        detail.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        detail.textColor = .quiet
        let view = NSStackView(views: [picture(for: item), name, detail])
        view.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        view.distribution = .fill
        view.spacing = 8
        if case let .file(url, _) = item { view.toolTip = url.path } else { view.toolTip = item.name }
        return view
    }

    private func picture(for item: Item) -> NSImageView {
        let view = NSImageView()
        view.contentTintColor = .quiet
        view.wantsLayer = true
        view.layer?.cornerRadius = 4
        view.layer?.borderColor = NSColor.gray.withAlphaComponent(0.3).cgColor // keeps white pages visible on white
        view.widthAnchor.constraint(equalToConstant: 28).isActive = true
        view.heightAnchor.constraint(equalToConstant: 28).isActive = true
        switch item {
        case .link: view.image = icon("link", "Link")
        case .text: view.image = icon("text.alignleft", "Text")
        case let .file(url, _):
            view.layer?.borderWidth = thumbnails[url] == nil ? 0 : 0.5
            view.image = thumbnails[url] ?? NSWorkspace.shared.icon(forFile: url.path)
            guard thumbnails[url] == nil else { break }
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 28, height: 28), scale: 2, representationTypes: .thumbnail)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { result, _ in
                guard let image = result?.nsImage else { return }
                DispatchQueue.main.async { [weak self, weak view] in 
                    self?.thumbnails[url] = image
                    view?.image = image
                    view?.layer?.borderWidth = 0.5
                }
            }
        }
        return view
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { list.items[row].pasteboardWriter }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, willBeginAt point: NSPoint, forRowIndexes rows: IndexSet) {
        dragged = rows.map { list.items[$0] }
    }

    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { remove(dragged) }
    }
}

if CommandLine.arguments.contains("--selftest") {
    func fires(_ xs: [CGFloat], every step: TimeInterval) -> Bool {
        var jiggle = Jiggle()
        return xs.enumerated().reduce(false) { fired, p in jiggle.add(x: p.element, at: Double(p.offset) * step) || fired }
    }
    precondition(fires([0, 100, 0, 100, 0, 100], every: 0.1), "a quick jiggle opens the shelf")
    precondition(!fires([0, 100, 0, 100, 0, 100], every: 0.5), "slow back-and-forth does not")
    precondition(!fires([0, 10, 0, 10, 0, 10, 0, 10], every: 0.05), "a hand tremor does not")
    precondition(!fires([0, 200, 400, 600, 800, 1000], every: 0.05), "a straight flick does not")
    let a = Item.text("a"), b = Item.text("b"), c = Item.text("c"), d = Item.text("d")
    var list = ShelfList()
    list.add([c, a, b]); list.add([a, d])
    precondition(list.items == [c, a, b, d], "items keep the order they were put in, without repeats")
    list.remove([a, b])
    precondition(list.items == [c, d], "taking some out keeps the rest in order")
    list.add([.text("e")]); list.putBack()
    precondition(list.items == [c, a, b, d, .text("e")], "putting back restores the original order")
    for link in ["https://a%2F..%2F..%2Fx/", "https://..%2F..%2Fx/", "https://example.com/"] {
        guard let url = URL(string: link) else { continue }
        let file = try Item.link(url).asFile()
        precondition(file.standardizedFileURL.path.hasPrefix(madeFiles.path) && file.pathComponents.count == madeFiles.pathComponents.count + 2, "a link's file stays in its folder")
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
    print("self-test passed")
    exit(0)
}

let app = NSApplication.shared
let shelf = Shelf()
app.delegate = shelf
app.setActivationPolicy(.accessory)
app.run()
