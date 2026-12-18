import Foundation
import ZenModule
import ZenSystem

@MainActor
public struct ClipboardModule: ZenModule {
    public let id = BundleMigration.current
    static let product = "ClipboardZen"
    public let name = ClipboardModule.product
    public let legacyIDs = [BundleMigration.previous]

    public init() {}

    public func makeSession(in context: ZenModuleContext) -> any ZenSession {
        if context.standalone && Bundle.main.bundleIdentifier == id && !CommandLine.arguments.contains("--demo") {
            BundleMigration.run()
            context.defaults.synchronize()
        }
        return Delegate(context: context)
    }

    public static func runStandalone() {
        let services = CommandLine.arguments.contains("--demo")
            ? ZenServices(previewLogin: .off, trusted: false, updates: .unavailable) : ZenServices()
        ZenApplication.run(ClipboardModule(), services: services)
    }
}
