import Cocoa
import FlutterMacOS

final class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.regular)

// Minimal native menu (no MainMenu.xib / ibtool required for this build).
let mainMenu = NSMenu()
let appMenuItem = NSMenuItem()
mainMenu.addItem(appMenuItem)
let appMenu = NSMenu()
appMenu.addItem(
  withTitle: "About Noel Sampler",
  action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
  keyEquivalent: ""
)
appMenu.addItem(NSMenuItem.separator())
appMenu.addItem(
  withTitle: "Hide Noel Sampler",
  action: #selector(NSApplication.hide(_:)),
  keyEquivalent: "h"
)
let hideOthers = NSMenuItem(
  title: "Hide Others",
  action: #selector(NSApplication.hideOtherApplications(_:)),
  keyEquivalent: "h"
)
hideOthers.keyEquivalentModifierMask = [.command, .option]
appMenu.addItem(hideOthers)
appMenu.addItem(
  withTitle: "Show All",
  action: #selector(NSApplication.unhideAllApplications(_:)),
  keyEquivalent: ""
)
appMenu.addItem(NSMenuItem.separator())
appMenu.addItem(
  withTitle: "Quit Noel Sampler",
  action: #selector(NSApplication.terminate(_:)),
  keyEquivalent: "q"
)
appMenuItem.submenu = appMenu

let windowItem = NSMenuItem()
mainMenu.addItem(windowItem)
let windowMenu = NSMenu(title: "Window")
windowMenu.addItem(
  withTitle: "Minimize",
  action: #selector(NSWindow.performMiniaturize(_:)),
  keyEquivalent: "m"
)
windowMenu.addItem(
  withTitle: "Zoom",
  action: #selector(NSWindow.performZoom(_:)),
  keyEquivalent: ""
)
windowMenu.addItem(NSMenuItem.separator())
let fullScreenItem = NSMenuItem(
  title: "Toggle Full Screen",
  action: nil,
  keyEquivalent: "f"
)
fullScreenItem.keyEquivalentModifierMask = [.command, .control]
windowMenu.addItem(fullScreenItem)
let exitFullScreenItem = NSMenuItem(
  title: "Exit Full Screen",
  action: nil,
  keyEquivalent: "\u{1b}"
)
exitFullScreenItem.keyEquivalentModifierMask = []
exitFullScreenItem.isEnabled = false
windowMenu.addItem(exitFullScreenItem)
windowMenu.autoenablesItems = false
windowItem.submenu = windowMenu
application.mainMenu = mainMenu
application.windowsMenu = windowMenu

// Size the window to the sampler panel (1200:1659) at a comfortable fraction
// of the display, lock the aspect ratio while resizing, allow native
// fullscreen (the Flutter view fills the screen with the dark backdrop), and
// support opening the data/Studio sidebar to the right of the sampler.
let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
let panelAspect = 1200.0 / 1659.0
let sidebarLogicalWidth: CGFloat = 600.0
let maxHeightForWidth = (visibleFrame.width * 0.88) / panelAspect
let contentH = max(520.0, min(min(820.0, floor(visibleFrame.height * 0.82)), floor(maxHeightForWidth)))
let contentW = (contentH * panelAspect).rounded()

final class SamplerWindow: NSWindow {
  var ignoreConstraints = false
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    if ignoreConstraints { return frameRect }
    return super.constrainFrameRect(frameRect, to: screen)
  }
}

final class MainWindowController: NSObject, NSWindowDelegate {
  weak var window: NSWindow?
  var sidebarOpen = false
  var baseContentSize: NSSize? = nil
  var isFullscreen = false
  var savedFrame: NSRect? = nil
  var savedStyleMask: NSWindow.StyleMask? = nil
  var savedPresentationOptions: NSApplication.PresentationOptions = []
  var savedTitleVisibility: NSWindow.TitleVisibility? = nil
  var savedTitlebarTransparent = false
  var savedMovable = true
  var savedHasShadow = true
  weak var exitItem: NSMenuItem? = nil
  var channel: FlutterMethodChannel? = nil

  func chromeSize(for window: NSWindow) -> NSSize {
    let layout = window.contentLayoutRect
    return NSSize(
      width: max(0, window.frame.width - layout.width),
      height: max(0, window.frame.height - layout.height)
    )
  }

  func fittedFrame(for window: NSWindow, visible screenFrame: NSRect) -> NSRect {
    let maxContentH = min(996.0, screenFrame.height - 36.0)
    let panelW = (maxContentH * panelAspect).rounded()
    let maxContentW = sidebarOpen
      ? min(panelW + sidebarLogicalWidth, max(480.0, screenFrame.width - 20.0))
      : panelW
    let chrome = chromeSize(for: window)
    let frameW = maxContentW + chrome.width
    let frameH = maxContentH + chrome.height
    return NSRect(
      x: screenFrame.midX - frameW / 2.0,
      y: screenFrame.midY - frameH / 2.0,
      width: frameW,
      height: frameH
    )
  }

  func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame newFrame: NSRect) -> NSRect {
    if isFullscreen { return window.frame }
    let screenFrame = window.screen?.visibleFrame ?? newFrame
    return fittedFrame(for: window, visible: screenFrame)
  }

  func setSidebar(_ open: Bool, window: NSWindow) {
    if open == sidebarOpen { return }
    sidebarOpen = open
    if isFullscreen {
      // In fullscreen the window already fills the screen; Flutter splits it
      // between the sampler and the Studio sidebar.
      baseContentSize = nil
      return
    }
    let screen = window.screen?.visibleFrame
      ?? NSScreen.main?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let currentFrame = window.frame
    let currentContent = window.contentRect(forFrameRect: currentFrame).size
    let chrome = chromeSize(for: window)

    if open {
      baseContentSize = currentContent
      window.contentAspectRatio = NSSize(width: 0, height: 0)
      window.contentMaxSize = NSSize(
        width: max(600.0, screen.width - 20.0),
        height: 1400.0
      )
      let panelW = (currentContent.height * panelAspect).rounded()
      let targetContentW = min(
        panelW + sidebarLogicalWidth,
        max(480.0, screen.width - 20.0)
      )
      let frameH = currentContent.height + chrome.height
      var frame = NSRect(
        x: currentFrame.origin.x,
        y: currentFrame.maxY - frameH,
        width: targetContentW + chrome.width,
        height: frameH
      )
      if frame.maxX > screen.maxX {
        frame.origin.x = max(screen.minX, screen.maxX - frame.width)
      }
      if frame.minX < screen.minX { frame.origin.x = screen.minX }
      if frame.minY < screen.minY { frame.origin.y = screen.minY }
      if frame.maxY > screen.maxY { frame.origin.y = screen.maxY - frame.height }
      window.setFrame(frame, display: true, animate: false)
    } else {
      window.contentAspectRatio = NSSize(width: 1200, height: 1659)
      window.contentMaxSize = NSSize(width: 720, height: 996)
      let saved = baseContentSize ?? currentContent
      let targetH = min(saved.height, 996.0)
      let targetW = (targetH * panelAspect).rounded()
      let frameH = targetH + chrome.height
      var frame = NSRect(
        x: currentFrame.origin.x,
        y: currentFrame.maxY - frameH,
        width: targetW + chrome.width,
        height: frameH
      )
      if frame.maxX > screen.maxX {
        frame.origin.x = max(screen.minX, screen.maxX - frame.width)
      }
      if frame.minX < screen.minX { frame.origin.x = screen.minX }
      if frame.minY < screen.minY { frame.origin.y = screen.minY }
      if frame.maxY > screen.maxY { frame.origin.y = screen.maxY - frame.height }
      window.setFrame(frame, display: true, animate: false)
      baseContentSize = nil
    }
  }

  @objc func toggleFullScreenAction(_ sender: Any?) {
    guard let window = window else { return }
    if isFullscreen {
      exitFullscreen(window)
    } else {
      enterFullscreen(window)
    }
  }

  func enterFullscreen(_ window: NSWindow) {
    guard let screen = window.screen ?? NSScreen.main else { return }
    let target = screen.frame
    isFullscreen = true
    savedFrame = window.frame
    savedStyleMask = window.styleMask
    savedPresentationOptions = NSApp.presentationOptions
    savedTitleVisibility = window.titleVisibility
    savedTitlebarTransparent = window.titlebarAppearsTransparent
    savedMovable = window.isMovable
    savedHasShadow = window.hasShadow
    // Keep a non-zero aspect ratio while resizing to the full screen: zero
    // contentAspectRatio together with min/max constraints makes AppKit
    // compute a NaN frame when the target exceeds the visible screen area.
    (window as? SamplerWindow)?.ignoreConstraints = true
    window.contentAspectRatio = NSSize(width: target.width, height: target.height)
    window.contentMinSize = NSSize(width: 0, height: 0)
    window.contentMaxSize = NSSize(width: target.width, height: target.height)
    // Keep the titled window (avoids borderless key-window/engine issues),
    // extend content under the transparent titlebar and hide the traffic lights.
    window.styleMask.insert(.fullSizeContentView)
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isMovable = false
    window.hasShadow = false
    for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
      window.standardWindowButton(type)?.isHidden = true
    }
    window.setFrame(target, display: true, animate: false)
    window.level = .normal
    NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
    exitItem?.isEnabled = true
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(window.contentView)
    channel?.invokeMethod("fullscreenChanged", arguments: true)
  }

  func exitFullscreen(_ window: NSWindow) {
    isFullscreen = false
    (window as? SamplerWindow)?.ignoreConstraints = false
    NSApp.presentationOptions = savedPresentationOptions
    exitItem?.isEnabled = false
    if let mask = savedStyleMask {
      window.styleMask = mask
    } else {
      window.styleMask.remove(.fullSizeContentView)
    }
    if let tv = savedTitleVisibility { window.titleVisibility = tv }
    window.titlebarAppearsTransparent = savedTitlebarTransparent
    window.isMovable = savedMovable
    window.hasShadow = savedHasShadow
    for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
      window.standardWindowButton(type)?.isHidden = false
    }
    window.contentMinSize = NSSize(width: 360, height: 498)
    let visible = (window.screen ?? NSScreen.main)?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    if sidebarOpen {
      window.contentAspectRatio = NSSize(width: 0, height: 0)
      window.contentMaxSize = NSSize(
        width: max(600.0, visible.width - 20.0),
        height: 1400.0
      )
      let target = fittedFrame(for: window, visible: visible)
      window.setFrame(target, display: true, animate: false)
    } else {
      window.contentAspectRatio = NSSize(width: 1200, height: 1659)
      window.contentMaxSize = NSSize(width: 720, height: 996)
      if let frame = savedFrame {
        var target = frame
        if target.maxX > visible.maxX {
          target.origin.x = max(visible.minX, visible.maxX - target.width)
        }
        if target.minX < visible.minX { target.origin.x = visible.minX }
        if target.maxY > visible.maxY {
          target.origin.y = max(visible.minY, visible.maxY - target.height)
        }
        if target.minY < visible.minY { target.origin.y = visible.minY }
        window.setFrame(target, display: true, animate: false)
      } else {
        window.setFrame(fittedFrame(for: window, visible: visible), display: true, animate: false)
      }
    }
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(window.contentView)
    savedFrame = nil
    savedStyleMask = nil
    channel?.invokeMethod("fullscreenChanged", arguments: false)
  }

  @objc func screensDidChange(_ note: Notification) {
    guard let window = window else { return }
    if isFullscreen, let screen = window.screen ?? NSScreen.main {
      window.setFrame(screen.frame, display: true, animate: false)
    }
  }
}

let window = SamplerWindow(
  contentRect: NSRect(x: 0, y: 0, width: contentW, height: contentH),
  styleMask: [.titled, .closable, .miniaturizable, .resizable],
  backing: .buffered,
  defer: false
)
window.title = "Noel Sampler"
window.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.03, blue: 0.03, alpha: 1)
window.contentMinSize = NSSize(width: 360, height: 498)
window.contentMaxSize = NSSize(width: 720, height: 996)
window.contentAspectRatio = NSSize(width: 1200, height: 1659)
window.collectionBehavior = [.fullScreenNone]
window.setContentSize(NSSize(width: contentW, height: contentH))
window.isReleasedWhenClosed = false
let flutterController = FlutterViewController()
window.contentViewController = flutterController
window.isRestorable = false
let windowController = MainWindowController()
windowController.window = window
window.delegate = windowController
windowController.exitItem = exitFullScreenItem
fullScreenItem.isEnabled = true
fullScreenItem.target = windowController
fullScreenItem.action = #selector(MainWindowController.toggleFullScreenAction(_:))
exitFullScreenItem.target = windowController
exitFullScreenItem.action = #selector(MainWindowController.toggleFullScreenAction(_:))
if let zoom = window.standardWindowButton(.zoomButton) {
  zoom.target = windowController
  zoom.action = #selector(MainWindowController.toggleFullScreenAction(_:))
  zoom.toolTip = "Toggle Full Screen"
}
NotificationCenter.default.addObserver(
  windowController,
  selector: #selector(MainWindowController.screensDidChange(_:)),
  name: NSApplication.didChangeScreenParametersNotification,
  object: nil
)
let windowChannel = FlutterMethodChannel(
  name: "noel/window",
  binaryMessenger: flutterController.engine.binaryMessenger
)
windowController.channel = windowChannel
windowChannel.setMethodCallHandler { call, result in
  switch call.method {
  case "setSidebar":
    let args = call.arguments as? [String: Any]
    let open = args?["open"] as? Bool ?? false
    windowController.setSidebar(open, window: window)
    result(nil)
  case "setFullscreen":
    let args = call.arguments as? [String: Any]
    let value = args?["value"] as? Bool ?? false
    if value != windowController.isFullscreen {
      if value {
        windowController.enterFullscreen(window)
      } else {
        windowController.exitFullscreen(window)
      }
    }
    result(windowController.isFullscreen)
  default:
    result(FlutterMethodNotImplemented)
  }
}

// Reliable keyboard exit from custom fullscreen: Esc or Cmd+Ctrl+F.
let fullscreenKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
  let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
  if event.keyCode == 3 && flags.contains(.command) && flags.contains(.control) {
    windowController.toggleFullScreenAction(nil)
    return nil
  }
  if event.keyCode == 53 && windowController.isFullscreen {
    windowController.exitFullscreen(window)
    return nil
  }
  return event
}
window.setContentSize(NSSize(width: contentW, height: contentH))
window.center()
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(window.contentView)
application.activate(ignoringOtherApps: true)

application.run()
