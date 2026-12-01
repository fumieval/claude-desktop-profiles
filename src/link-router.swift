// Claude Link Router: handles claude:// links and opens each one in the Claude profile you choose.
//
// Claude Desktop registers itself as the claude:// handler every time it starts, so the router takes
// the scheme back after each Claude launch and checks it again every 15 seconds.
//
//   Claude Link Router            run as a background app (started by a LaunchAgent)
//   Claude Link Router --claim    make the router the claude:// handler, then exit
//   Claude Link Router --release  give claude:// back to the regular Claude, then exit
import AppKit
import CoreServices

let scheme = "claude"
let personalBundleID = "com.anthropic.claudefordesktop"
let personalApp = URL(fileURLWithPath: "/Applications/Claude.app")

struct Profile {
  let name: String
  let bundleID: String
  let launcher: URL?  // nil for the regular Claude

  var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }
}

/// The regular Claude plus every profile installed by install.sh.
func installedProfiles() -> [Profile] {
  var result = [Profile(name: "Claude", bundleID: personalBundleID, launcher: nil)]
  let apps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
  let entries = (try? FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)) ?? []
  for app in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
    let env = app.appendingPathComponent("Contents/Resources/profile.env")
    guard let text = try? String(contentsOf: env, encoding: .utf8) else { continue }
    var values: [String: String] = [:]
    for line in text.split(separator: "\n") {
      let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
      // Values are written with printf %q; names contain only letters, digits and escaped spaces.
      if parts.count == 2 { values[parts[0]] = parts[1].replacingOccurrences(of: "\\", with: "") }
    }
    guard let name = values["NAME"], let slug = values["SLUG"] else { continue }
    result.append(Profile(name: "Claude \(name)", bundleID: "\(personalBundleID).\(slug)",
                          launcher: app.appendingPathComponent("Contents/MacOS/launcher")))
  }
  return result
}

func currentHandler() -> String? {
  LSCopyDefaultHandlerForURLScheme(scheme as CFString)?.takeRetainedValue() as String?
}

func setHandler(_ bundleID: String) {
  if currentHandler()?.lowercased() != bundleID.lowercased() {
    LSSetDefaultHandlerForURLScheme(scheme as CFString, bundleID as CFString)
  }
}

func open(_ url: URL, in profile: Profile) {
  if let launcher = profile.launcher {
    // The profile's launcher starts the profile if needed and passes the link to it.
    let process = Process()
    process.executableURL = launcher
    process.arguments = [url.absoluteString]
    try? process.run()
  } else {
    NSWorkspace.shared.open([url], withApplicationAt: personalApp, configuration: NSWorkspace.OpenConfiguration())
  }
}

/// Asks which profile should open the link. Returns nil when cancelled.
func choose(for url: URL, among profiles: [Profile]) -> Profile? {
  NSApp.activate(ignoringOtherApps: true)
  let alert = NSAlert()
  alert.messageText = "Open this Claude link in which profile?"
  // Show where the link goes, but not its query: it can carry a sign-in code.
  alert.informativeText = "claude://\(url.host ?? "")\(url.path)"
  for profile in profiles {
    alert.addButton(withTitle: profile.isRunning ? profile.name : "\(profile.name) (not running)")
  }
  alert.addButton(withTitle: "Cancel")
  let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
  return index >= 0 && index < profiles.count ? profiles[index] : nil
}

final class RouterDelegate: NSObject, NSApplicationDelegate {
  let routerID = Bundle.main.bundleIdentifier ?? "local.claude-link-router"
  var timer: Timer?

  func applicationDidFinishLaunching(_ notification: Notification) {
    setHandler(routerID)
    // Claude claims claude:// once its main window has loaded, a few seconds after launch.
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let self,
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
            app.bundleIdentifier?.hasPrefix(personalBundleID) == true else { return }
      for delay in [3.0, 8.0, 20.0, 45.0] {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { setHandler(self.routerID) }
      }
    }
    timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
      guard let self else { return }
      setHandler(self.routerID)
    }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.scheme?.lowercased() == scheme {
      let profiles = installedProfiles()
      let running = profiles.filter(\.isRunning)
      let target = running.count == 1 ? running[0] : choose(for: url, among: profiles)
      if let target { open(url, in: target) }
    }
  }
}

let arguments = CommandLine.arguments.dropFirst()
if arguments.contains("--claim") {
  setHandler(Bundle.main.bundleIdentifier ?? "local.claude-link-router")
  exit(0)
}
if arguments.contains("--release") {
  setHandler(personalBundleID)
  exit(0)
}

let app = NSApplication.shared
let delegate = RouterDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
