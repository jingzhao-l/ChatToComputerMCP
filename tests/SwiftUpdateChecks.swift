import Foundation

func runNativeUpdateChecks() throws {
    precondition(DesktopUpdater.validVersion("0.4.0"))
    precondition(DesktopUpdater.validVersion("0.3.0"))
    precondition(DesktopUpdater.isNewer("0.3.0", than: "0.2.1"))
    precondition(!DesktopUpdater.isNewer("0.2.0", than: "0.10.0"))
    for invalid in ["v0.3.0", "0.3.0-stage", "../etc/passwd",
                    "0.3.0;rm -rf /", "00.3.0", "0.3"] {
        precondition(!DesktopUpdater.validVersion(invalid), invalid)
    }
    let isolated = try DesktopUpdater.isolatedNpmWorkingDirectory()
    defer { try? FileManager.default.removeItem(at: isolated) }
    precondition(!FileManager.default.fileExists(
        atPath: isolated.appendingPathComponent("package.json").path))
    let isolatedPermissions = try FileManager.default.attributesOfItem(atPath: isolated.path)
    precondition((isolatedPermissions[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    precondition(isolated.lastPathComponent.hasPrefix("ctcmcp-gui-official-update-"))
    print("PASS: native GUI updater isolates official npm package selection")

    let home = FileManager.default.temporaryDirectory.appendingPathComponent(
        "ctcmcp-update-settings-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer {try? FileManager.default.removeItem(at: home)}
    let file = home.appendingPathComponent("private/update-settings.json")
    let original = try DesktopUpdater.readPreferences(at: file)
    precondition(!original.checkAutomatically && !original.installAutomatically,
                 "updater must be disabled by default")
    let enabled = DesktopUpdatePreferences(schema: 1,
        checkAutomatically: true, installAutomatically: true)
    try DesktopUpdater.writePreferences(enabled, to: file)
    let roundTrip = try DesktopUpdater.readPreferences(at: file)
    precondition(roundTrip.checkAutomatically && roundTrip.installAutomatically)
    let permissions = try FileManager.default.attributesOfItem(atPath: file.path)
    precondition((permissions[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    try DesktopUpdater.writePreferences(
        DesktopUpdatePreferences(schema: 1, checkAutomatically: false,
                                 installAutomatically: false), to: file)
    let disabled = try DesktopUpdater.readPreferences(at: file)
    precondition(!disabled.checkAutomatically)
    try Data("{corrupted".utf8).write(to: file, options: .atomic)
    do {
        _ = try DesktopUpdater.readPreferences(at: file)
        preconditionFailure("Corrupted update policy was silently reset")
    } catch { }
    try FileManager.default.removeItem(at: file)
    let outside = home.appendingPathComponent("outside.json")
    try "untouched".write(to: outside, atomically: true, encoding: .utf8)
    try FileManager.default.createSymbolicLink(at: file, withDestinationURL: outside)
    do {
        try DesktopUpdater.writePreferences(enabled, to: file)
        preconditionFailure("Updater policy wrote through symbolic link")
    } catch { }
    let after = try String(contentsOf: outside, encoding: .utf8)
    precondition(after == "untouched")
    print("PASS: native update policy is opt-in, atomic, 0600, reversible, no symlink overwrite")
    for version in ["../escape", "99.99.99"] {
        do {
            _ = try DesktopUpdater.activationBundle(version: version, releases: home)
            preconditionFailure("Missing/invalid release accepted")
        } catch {}
    }
    let alias = home.appendingPathComponent("1.2.3")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: home)
    do {
        _ = try DesktopUpdater.activationBundle(version: "1.2.3", releases: home)
        preconditionFailure("Linked release accepted")
    } catch {}
    print("PASS: update activation rejects invalid, missing and linked releases")
    // Model an actual retained bundle after rollback. A directory and executable
    // alone must not bypass the official installer or the stable launch target.
    let version = "2.3.4"
    let bundle = home.appendingPathComponent("\(version)/ChatToComputerMCP.app")
    let executable = bundle.appendingPathComponent("Contents/MacOS/ChatToComputerMCP")
    let plist = bundle.appendingPathComponent("Contents/Info.plist")
    try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(),
                                           withIntermediateDirectories: true)
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    let info = ["CFBundleIdentifier": "com.localfilesmcp.app",
                "CFBundleShortVersionString": version]
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist)
    let pointer = home.appendingPathComponent("current")
    precondition(!DesktopUpdater.readyForActivation(version, releases: home))
    try FileManager.default.createSymbolicLink(atPath: pointer.path, withDestinationPath: "1.2.2")
    precondition(!DesktopUpdater.readyForActivation(version, releases: home))
    try FileManager.default.removeItem(at: pointer)
    try FileManager.default.createSymbolicLink(atPath: pointer.path, withDestinationPath: version)
    precondition(DesktopUpdater.readyForActivation(version, releases: home))
    try FileManager.default.removeItem(at: pointer)
    try Data(version.utf8).write(to: pointer)
    precondition(!DesktopUpdater.readyForActivation(version, releases: home))
    try FileManager.default.removeItem(at: pointer)
    try FileManager.default.createSymbolicLink(atPath: pointer.path, withDestinationPath: version)
    try FileManager.default.removeItem(at: plist)
    try FileManager.default.createSymbolicLink(at: plist, withDestinationURL: outside)
    precondition(!DesktopUpdater.readyForActivation(version, releases: home))
    print("PASS: retained release needs the exact selected launch pointer and unlinked bundle layout")
    precondition(DesktopUpdater.signingTeamsCompatible(running: "TEAM1", candidate: "TEAM1"))
    precondition(!DesktopUpdater.signingTeamsCompatible(running: "TEAM1", candidate: "TEAM2"))
    precondition(!DesktopUpdater.signingTeamsCompatible(running: "TEAM1", candidate: "not set"))
    precondition(DesktopUpdater.signingTeamsCompatible(running: "not set", candidate: "TEAM2"))
    precondition(!DesktopUpdater.signingTeamsCompatible(running: "", candidate: "TEAM2"))

    // Sign an actual isolated executable bundle; never launch the fixture.
    try FileManager.default.removeItem(at: plist)
    try FileManager.default.removeItem(at: executable)
    try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executable)
    var signedInfo = info
    signedInfo["CFBundleExecutable"] = "ChatToComputerMCP"
    signedInfo["CFBundlePackageType"] = "APPL"
    try PropertyListSerialization.data(fromPropertyList: signedInfo, format: .xml, options: 0).write(to: plist)
    let sign = Process()
    sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    sign.arguments = ["--force", "--sign", "-", bundle.path]
    sign.standardOutput = FileHandle.nullDevice
    sign.standardError = FileHandle.nullDevice
    try sign.run(); sign.waitUntilExit()
    precondition(sign.terminationStatus == 0)
    _ = try DesktopUpdater.verifiedActivationBundle(version: version, releases: home)
    // Mutate a sealed resource and ensure activation refuses the selected app.
    signedInfo["CFBundleName"] = "Modified"
    try PropertyListSerialization.data(fromPropertyList: signedInfo, format: .xml, options: 0).write(to: plist)
    do {
        _ = try DesktopUpdater.verifiedActivationBundle(version: version, releases: home)
        preconditionFailure("Damaged signed release accepted")
    } catch {}
    print("PASS: selected release requires an intact signature and compatible running signing team")

}
