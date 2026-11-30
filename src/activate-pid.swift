// Usage: activate-pid <pid>
// Brings one specific running app instance to the front. `open -a` cannot do this when
// several instances of the same app are running.
import AppKit

guard CommandLine.arguments.count > 1,
      let pid = Int32(CommandLine.arguments[1]),
      let app = NSRunningApplication(processIdentifier: pid) else { exit(1) }
app.unhide()
exit(app.activate(options: [.activateAllWindows]) ? 0 : 1)
