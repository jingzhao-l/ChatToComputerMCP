import AppKit
import Security

private let appName = "ChatToComputerMCP"

private enum Layout {
    static let windowWidth: CGFloat = 900
    static let compactWindowWidth: CGFloat = 620
    static let sidebarWidth: CGFloat = 168
    static let collapsedWindowHeight: CGFloat = 570
    static let expandedWindowHeight: CGFloat = 750
    static let openAIConnectionWindowHeight: CGFloat = 530
    static let cloudflareConnectionWindowHeight: CGFloat = 750
    static let cloudflareTokenConnectionWindowHeight: CGFloat = 675
    static let footerHeight: CGFloat = 72
    static let contentWidth: CGFloat = 572
    static let labelWidth: CGFloat = 120
    static let fieldWidth: CGFloat = 444
    static let directoryFieldWidth: CGFloat = 392
    static let directoryButtonWidth: CGFloat = 44
    static let actionButtonHeight: CGFloat = 34
    static let actionColor = NSColor(srgbRed: 0.71, green: 0.05, blue: 0.16, alpha: 1)
}

private final class TopAlignedDocumentView: NSView {
    override var isFlipped: Bool { true }
}

private final class ConnectionButtonCell: NSButtonCell {
    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {
        // Native tinted bezels turn gray in an inactive window, which hides white text.
        let color = (controlView as? NSButton)?.bezelColor ?? Layout.actionColor
        let fill = (!isEnabled || isHighlighted)
            ? (color.blended(withFraction: 0.2, of: .black) ?? color) : color
        fill.setFill()
        NSBezierPath(roundedRect: frame.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8).fill()
    }
}

private enum ConfigKey {
    static let tunnelID = "tunnelID"
    static let profile = "profile"
    static let port = "port"
    static let allowedDirectory = "allowedDirectory"
    static let additionalWorkspaces = "additionalWorkspaces"
    static let defaultWorkspacePermissions = "defaultWorkspacePermissions"
    static let maxConcurrentCommands = "maxConcurrentCommands"
    static let healthAddress = "healthAddress"
    static let gitUserName = "gitUserName"
    static let gitUserEmail = "gitUserEmail"
    static let apiKey = "apiKey"
    static let provider = "tunnelProvider"
    static let cloudflareHostname = "cloudflareHostname"
    static let cloudflareTunnelSource = "cloudflareTunnelSource"
    static let enableCommands = "enableCommands"
    static let allowCloudflareURLSecret = "allowCloudflareURLSecret"
    static let enableGitPush = "enableGitPush"
    static let enableCodexHistory = "enableCodexHistory"
    static let captureCommandHistoryContent = "captureCommandHistoryContent"
    static let persistLongTasks = "persistLongTasks"
    static let publicShellCommandsAcknowledged = "publicShellCommandsAcknowledged"

    static let all = [
        tunnelID, profile, port, allowedDirectory, additionalWorkspaces, defaultWorkspacePermissions, maxConcurrentCommands, healthAddress, gitUserName, gitUserEmail,
        apiKey, provider, cloudflareHostname, cloudflareTunnelSource, enableCommands, enableGitPush, enableCodexHistory, captureCommandHistoryContent, persistLongTasks, allowCloudflareURLSecret, publicShellCommandsAcknowledged,
    ]
}

/// Set on the main thread, read from the background thread running a cancellable command.
private final class CancellationFlag {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

private final class LoadingButton: NSButton {
    private let loadingGradientLayer = CAGradientLayer()
    private let loadingBorderMaskLayer = CAShapeLayer()
    private var borderPerimeter: CGFloat = 1

    convenience init(title: String, target: Any?, action: Selector?) {
        self.init(frame: .zero)
        self.title = title
        self.target = target as AnyObject?
        self.action = action
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureLoadingBorder()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLoadingBorder()
    }

    override func layout() {
        super.layout()
        let borderRect = bounds.insetBy(dx: 1, dy: 1)
        let cornerRadius: CGFloat = 8
        let perimeter = 2 * (borderRect.width + borderRect.height - 4 * cornerRadius)
            + 2 * .pi * cornerRadius
        borderPerimeter = max(perimeter, 1)

        loadingGradientLayer.frame = bounds
        loadingBorderMaskLayer.frame = bounds
        loadingBorderMaskLayer.path = CGPath(
            roundedRect: borderRect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )
        loadingBorderMaskLayer.lineDashPattern = [
            NSNumber(value: Double(borderPerimeter * 0.2)),
            NSNumber(value: Double(borderPerimeter * 0.3)),
        ]
    }

    func setLoading(_ loading: Bool) {
        isEnabled = !loading
        loadingGradientLayer.isHidden = !loading

        if loading {
            loadingBorderMaskLayer.lineDashPhase = 0
            let animation = CABasicAnimation(keyPath: "lineDashPhase")
            animation.fromValue = 0
            animation.toValue = -borderPerimeter
            animation.duration = 1.5
            animation.repeatCount = .infinity
            loadingBorderMaskLayer.add(animation, forKey: "loading-border")
        } else {
            loadingBorderMaskLayer.removeAnimation(forKey: "loading-border")
            loadingBorderMaskLayer.lineDashPhase = 0
        }
    }

    private func configureLoadingBorder() {
        wantsLayer = true
        loadingGradientLayer.colors = [
            NSColor.controlAccentColor.cgColor,
            NSColor.controlAccentColor.withAlphaComponent(0.35).cgColor,
        ]
        loadingGradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        loadingGradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        loadingGradientLayer.isHidden = true

        loadingBorderMaskLayer.fillColor = NSColor.clear.cgColor
        loadingBorderMaskLayer.strokeColor = NSColor.white.cgColor
        loadingBorderMaskLayer.lineWidth = 1
        loadingBorderMaskLayer.lineCap = .round
        loadingGradientLayer.mask = loadingBorderMaskLayer
        layer?.addSublayer(loadingGradientLayer)
    }
}

private final class RuntimeStorage {
    private let keychainService = Bundle.main.bundleIdentifier ?? "com.localfilesmcp.app"
    private let apiKeyAccount = "runtime-api-key"
    private let cloudflareTokenAccount = "cloudflare-tunnel-token"
    private let cloudflareSecretAccount = "cloudflare-path-secret"
    private let cloudflarePairingAccount = "cloudflare-pairing-secret"

    var hasSavedAPIKey: Bool {
        if let value = try? readSecret(apiKeyAccount), !value.isEmpty {
            return true
        }
        return legacyAPIKey != nil
    }

    func readAPIKey() throws -> String {
        if let value = try readSecret(apiKeyAccount), !value.isEmpty {
            return value
        }
        if let legacy = legacyAPIKey {
            try saveAPIKey(legacy)
            return legacy
        }
        throw NSError(domain: appName, code: 1, userInfo: [NSLocalizedDescriptionKey: "No API key is saved."])
    }

    func saveAPIKey(_ value: String) throws {
        try saveSecret(value, account: apiKeyAccount, label: "the API key")
        UserDefaults.standard.removeObject(forKey: ConfigKey.apiKey)
    }

    func deleteAPIKey() throws {
        try deleteSecret(apiKeyAccount, label: "the API key")
        UserDefaults.standard.removeObject(forKey: ConfigKey.apiKey)
    }

    func readCloudflareToken() throws -> String {
        guard let value = try readSecret(cloudflareTokenAccount), !value.isEmpty else {
            throw NSError(domain: appName, code: 1, userInfo: [NSLocalizedDescriptionKey: "No Cloudflare tunnel token is saved."])
        }
        return value
    }

    func saveCloudflareToken(_ value: String) throws {
        try saveSecret(value, account: cloudflareTokenAccount, label: "the Cloudflare tunnel token")
    }

    func deleteCloudflareToken() throws {
        try deleteSecret(cloudflareTokenAccount, label: "the Cloudflare tunnel token")
    }

    /// The secret embedded in the public MCP URL. Generated once and kept until the user regenerates it.
    func cloudflarePathSecret() throws -> String {
        if let value = try readSecret(cloudflareSecretAccount), value.utf8.count >= 32 {
            return value
        }
        return try regenerateCloudflarePathSecret()
    }

    @discardableResult
    func regenerateCloudflarePathSecret() throws -> String {
        try generateSecret(account: cloudflareSecretAccount, label: "the MCP URL secret")
    }

    func cloudflarePairingSecret() throws -> String {
        if let value = try readSecret(cloudflarePairingAccount), value.utf8.count >= 32 { return value }
        return try regenerateCloudflarePairingSecret()
    }

    func regenerateCloudflarePairingSecret() throws -> String {
        try generateSecret(account: cloudflarePairingAccount, label: "the OAuth login code")
    }

    func readCloudflareOAuthState(hostname: String) throws -> Data? {
        guard let value = try readSecret("cloudflare-oauth-state-" + hostname) else { return nil }
        guard let data = Data(base64Encoded: value) else {
            throw NSError(domain: appName, code: 1, userInfo: [NSLocalizedDescriptionKey: "Stored OAuth state is invalid. Reset the login code to revoke and clear it."])
        }
        return data
    }

    func saveCloudflareOAuthState(_ data: Data, hostname: String) throws {
        try saveSecret(data.base64EncodedString(), account: "cloudflare-oauth-state-" + hostname, label: "OAuth sessions")
    }

    private func generateSecret(account: String, label: String) throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let byteCount = bytes.count
        let status = bytes.withUnsafeMutableBytes { buffer -> Int32 in
            guard let baseAddress = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, byteCount, baseAddress)
        }
        guard status == errSecSuccess else {
            throw keychainError(operation: "generate the MCP URL secret", status: status)
        }
        // Lowercase hex is URL-safe and passes the server's secret validation.
        let secret = bytes.map { String(format: "%02x", $0) }.joined()
        try saveSecret(secret, account: account, label: label)
        return secret
    }

    private var legacyAPIKey: String? {
        guard let value = UserDefaults.standard.string(forKey: ConfigKey.apiKey), !value.isEmpty else {
            return nil
        }
        return value
    }

    private func saveSecret(_ value: String, account: String, label: String) throws {
        guard !value.isEmpty else { return }
        guard let data = value.data(using: .utf8) else {
            throw NSError(domain: appName, code: 2, userInfo: [NSLocalizedDescriptionKey: "\(label.prefix(1).uppercased() + label.dropFirst()) is not valid UTF-8."])
        }

        let query = keychainQuery(account)
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var item = query
            item[kSecValueData] = data
            item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw keychainError(operation: "save \(label)", status: addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw keychainError(operation: "update \(label)", status: updateStatus)
        }
    }

    private func deleteSecret(_ account: String, label: String) throws {
        let status = SecItemDelete(keychainQuery(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw keychainError(operation: "delete \(label)", status: status)
        }
    }

    /// Removes every credential ChatToComputerMCP has stored, including the legacy UserDefaults API key.
    func deleteAllSecrets() throws {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: keychainService]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw keychainError(operation: "delete ChatToComputerMCP credentials and OAuth sessions", status: status)
        }
    }

    private func readSecret(_ account: String) throws -> String? {
        var query = keychainQuery(account)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw keychainError(operation: "read the stored secret", status: status)
        }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw NSError(domain: appName, code: 3, userInfo: [NSLocalizedDescriptionKey: "The secret stored in Keychain is not valid UTF-8."])
        }
        return value
    }

    private func keychainQuery(_ account: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: keychainService,
            kSecAttrAccount: account,
        ]
    }

    private func keychainError(operation: String, status: OSStatus) -> NSError {
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        return NSError(
            domain: appName,
            code: Int(status),
            userInfo: [NSLocalizedDescriptionKey: "Could not \(operation) in macOS Keychain: \(detail)"]
        )
    }
}

private final class MainViewController: NSViewController, NSTabViewDelegate, NSTextFieldDelegate, NSComboBoxDelegate {
    private let storage = RuntimeStorage()
    private let runtime = LocalMCPRuntime()
    private let logBuffer = NSMutableString()
    private var logFlushScheduled = false
    private let maxLogCharacters = 500_000
    private var loadsSavedConfiguration = true
    // Login auto-connect is opt-in. An explicit Connect also enables
    // in-session recovery until the user intentionally disconnects.
    private var automaticConnectionEnabled = ProcessInfo.processInfo.environment["FILEMCP_AUTO_CONNECT"] == "1"
    private var reconnectDelay: TimeInterval = 3
    private var reconnectTask: DispatchWorkItem?
    private var cloudHealth: TunnelCloudHealth = .awaitingPoll
    private var cloudStalledSince: Date?
    private var lastStalledRecovery: Date?
    private var recoveryInProgress = false
    private var awaitingWakeProbe = false

    // Never query Keychain while AppDelegate is still constructing its first window.
    // A code-signing identity change can trigger a macOS access prompt, and a
    // synchronous SecItemCopyMatching before window presentation makes startup
    // appear hung (including the managed tunnel auto-connect path).
    private var initialVisibleWindowSetupCompleted = false

    func finishSetupAfterWindowIsVisible() {
        guard loadsSavedConfiguration, !initialVisibleWindowSetupCompleted else { return }
        guard view.window != nil else { return }
        initialVisibleWindowSetupCompleted = true
        loadConfiguration()
        configureRuntime()
        beginAutomaticConnectionIfEnabled()
    }

    func beginAutomaticConnectionIfEnabled() {
        guard automaticConnectionEnabled else { return }
        appendLog("Automatic connection enabled for managed launch.\n")
        attemptAutomaticConnection(after: 1)
    }

    private func attemptAutomaticConnection(after delay: TimeInterval) {
        reconnectTask?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.automaticConnectionEnabled else { return }
            switch self.runtime.state {
            case .stopped, .failed:
                self.appendLog("Attempting automatic tunnel connection.\n")
                self.startTunnel()
            case .starting, .running, .stopping:
                break
            }
        }
        reconnectTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func scheduleAutomaticReconnect() {
        guard automaticConnectionEnabled else { return }
        let delay = reconnectDelay
        reconnectDelay = min(reconnectDelay * 2, 60)
        appendLog("Tunnel unavailable; retrying in \(Int(delay)) seconds.\n")
        attemptAutomaticConnection(after: delay)
    }

    private func updateCloudHealth(_ health: TunnelCloudHealth) {
        guard selectedProvider == .openAI, runtime.state == .running else { return }
        let old = cloudHealth
        cloudHealth = health
        if awaitingWakeProbe {
            awaitingWakeProbe = false
            switch health {
            case .connected:
                appendLog("Wake recovery check: cloud polling healthy.\n")
            case .awaitingPoll:
                appendLog("Wake recovery check: waiting for a successful cloud poll.\n")
            case .stalled:
                appendLog("Wake recovery check: control plane stalled; automatic recovery remains active.\n")
            }
        }
        if health == .connected {
            cloudStalledSince = nil
            reconnectDelay = 3 // A spawned child alone must not reset backoff.
            recoveryInProgress = false
        } else if health == .stalled {
            if old != .stalled { cloudStalledSince = Date() }
            // Give tunnel-client's own jittered retry logic time to self-heal
            // before considering a restart. Never interrupt an active job.
            let now = Date()
            if automaticConnectionEnabled, !recoveryInProgress,
               let since = cloudStalledSince,
               now.timeIntervalSince(since) >= 60,
               lastStalledRecovery.map({ now.timeIntervalSince($0) >= 300 }) ?? true {
                recoveryInProgress = true
                runtime.restartStalledTunnelIfIdle { [weak self] restarted in
                    guard let self else { return }
                    self.recoveryInProgress = false
                    if restarted {
                        self.lastStalledRecovery = Date()
                        self.cloudStalledSince = nil
                    }
                }
            }
        } else {
            cloudStalledSince = nil
        }
        updateRunButton(state: .running)
    }

    @objc private func handleSystemWake(_ notification: Notification) {
        guard automaticConnectionEnabled else { return }
        appendLog("Mac resumed; checking OpenAI tunnel health.\n")
        switch runtime.state {
        case .running:
            awaitingWakeProbe = true
            runtime.checkCloudHealthNow()
        case .stopped, .failed:
            appendLog("Mac resumed while disconnected; attempting immediate recovery.\n")
            attemptAutomaticConnection(after: 0)
        case .starting, .stopping:
            break
        }
    }
    private var configurationIsEditable = true
    private var hasStoredAPIKey = false
    private var hasStoredCloudflareCredential = false
    private let connectionDetailLabel = NSTextField(labelWithString: "Choose a workspace, then connect.")
    private let connectionHelpLabel = NSTextField(wrappingLabelWithString: "")
    private let workspaceSummaryLabel = NSTextField(labelWithString: "Choose a workspace")
    private let workspaceAccessLabel = NSTextField(labelWithString: "File access")
    private let activityIndicator = NSProgressIndicator()
    private let chooseDirectoryButton = NSButton()
    private let feedbackLabel = NSTextField(wrappingLabelWithString: "")
    private let viewLogsButton = NSButton(title: "View activity", target: nil, action: nil)
    private var feedbackRevision = 0

    private let providerPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let tunnelIDField = NSTextField()
    private let apiKeyField = NSSecureTextField()
    private let cloudflareTunnelNameField = NSComboBox()
    // Separate secure field so a pasted token is never shown in clear text.
    private let cloudflareTokenField = NSSecureTextField()
    private let cloudflareNameSection = NSStackView()
    private let cloudflareTokenSection = NSStackView()
    private let cloudflareRefreshButton = NSButton()
    private let cloudflareLoginButton = NSButton(title: "Log in to Cloudflare…", target: nil, action: nil)
    private let cloudflareCreateButton = NSButton(title: "Create tunnel + DNS", target: nil, action: nil)
    private let cloudflareDeleteButton = NSButton(title: "Delete tunnel…", target: nil, action: nil)
    private let cloudflareCLIStatusLabel = NSTextField(labelWithString: "")
    private var cloudflareLoggedIn = false
    private var cloudflareBusy = false
    private var cloudflareLoginCancellation: CancellationFlag?
    private var cachedPathSecret: String?
    private var cachedPairingSecret: String?
    private let allowCloudflareURLSecretCheckbox = NSButton(checkboxWithTitle: "Compatibility: use a secret in the MCP URL", target: nil, action: nil)
    private let copyTokenButton = NSButton(title: "Copy login code", target: nil, action: nil)
    private var mcpURLWidthConstraint: NSLayoutConstraint?
    private var knownCloudflareTunnelNames: [String] = []
    private let cloudflareHostnameField = NSTextField()
    private let mcpURLField = NSTextField()
    private let copyURLButton = NSButton()
    private let regenerateURLButton = NSButton()
    private let openAIGroup = NSStackView()
    private let cloudflareGroup = NSStackView()
    private let openAIKeyRow = NSStackView()
    private let cloudflareKeyRow = NSStackView()
    private let cloudflareTokenStatusLabel = NSTextField(labelWithString: "")
    private let oauthClientSection = NSStackView()
    private let oauthClientPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let oauthClientScopeLabel = NSTextField(wrappingLabelWithString:
        "Connect using Cloudflare OAuth to view approved clients.")
    private let oauthClientRefreshButton = NSButton(title: "Refresh clients", target: nil, action: nil)
    private let oauthClientRevokeButton = NSButton(title: "Revoke client", target: nil, action: nil)
    private var desktopOAuthClients: [DesktopOAuthClient] = []
    private let deleteCloudflareTokenButton = NSButton(title: "Delete token", target: nil, action: nil)
    private let profileField = NSTextField()
    private let portField = NSTextField()
    private let directoryField = NSTextField()
    private var additionalWorkspaces: [WorkspaceDefinition] = []
    private var workspaceUpdateBusy = false
    private var canEditAdditionalWorkspaces: Bool {
        !workspaceUpdateBusy && (configurationIsEditable || runtime.state == .running)
    }
    private var defaultWorkspacePermissions: WorkspacePermissions?
    private let workspacePermissionButton = NSButton(title: "Permissions…", target: nil, action: nil)
    private let workspacePermissionLabel = NSTextField(wrappingLabelWithString: "Inherits global permissions")
    private let workspaceMenu = NSPopUpButton(frame: .zero, pullsDown: false)
    private let workspaceSelectedPath = NSTextField(wrappingLabelWithString: "Default workspace")
    private let workspaceCountLabel = NSTextField(labelWithString: "1 approved workspace")
    private let commandCapacityMenu = NSPopUpButton(frame: .zero, pullsDown: false)
    private let loginStartCheckbox = NSButton(checkboxWithTitle: "Open on sign-in (optional)", target: nil, action: nil)
    private let loginAutoConnectCheckbox = NSButton(checkboxWithTitle: "Reconnect automatically after login", target: nil, action: nil)
    private let loginAlwaysCheckbox = NSButton(checkboxWithTitle: "Always keep running (even after Quit)", target: nil, action: nil)
    private let applyLoginSettingsButton = NSButton(title: "Apply login settings", target: nil, action: nil)
    private let loginItemStatusLabel = NSTextField(wrappingLabelWithString: "Background service is not configured")
    private let updateStatusLabel = NSTextField(wrappingLabelWithString:
        "Check npm for a newer release. Updates install separately; running tasks are never interrupted.")
    private let updateCheckButton = NSButton(title: "Check for updates", target: nil, action: nil)
    private let updateInstallButton = NSButton(title: "Install update", target: nil, action: nil)
    private let updateActivateButton = NSButton(title: "Activate update…", target: nil, action: nil)
    private let updateAutoCheckCheckbox = NSButton(
        checkboxWithTitle: "Check for updates automatically while the app is open",
        target: nil, action: nil)
    private let updateAutoInstallCheckbox = NSButton(
        checkboxWithTitle: "Automatically install new releases (never auto-restart)",
        target: nil, action: nil)
    private var updateLatestVersion: String?
    private var updateTimer: Timer?
    private var updateMonitoringStarted = false
    private var updateBusy = false
    private let addWorkspaceButton = NSButton(title: "Add folders…", target: nil, action: nil)
    private let removeWorkspaceButton = NSButton(title: "Remove", target: nil, action: nil)
    private let renameWorkspaceButton = NSButton(title: "Rename…", target: nil, action: nil)
    private let revealWorkspaceButton = NSButton(title: "Reveal", target: nil, action: nil)
    private let copyWorkspaceScopeButton = NSButton(title: "Copy AI scope", target: nil, action: nil)
    private let healthAddressField = NSTextField()
    private let gitUserNameField = NSTextField()
    private let gitUserEmailField = NSTextField()
    private let enableGitPushCheckbox = NSButton(checkboxWithTitle: "Allow Git push to remote servers", target: nil, action: nil)
    private let enableCodexHistoryCheckbox = NSButton(checkboxWithTitle: "Allow writing to Codex history", target: nil, action: nil)
    private let enableCommandsCheckbox = NSButton(checkboxWithTitle: "Allow shell commands", target: nil, action: nil)
    private let persistLongTasksCheckbox = NSButton(checkboxWithTitle: "Keep running commands through app restarts (stores bounded output)", target: nil, action: nil)
    private let captureCommandHistoryCheckbox = NSButton(checkboxWithTitle: "Keep command text and output in local history", target: nil, action: nil)
    private var commandHistoryWindow: NSWindow?
    private var activityAuditWindow: NSWindow?
    private let logView = NSTextView()
    private let activityEmptyLabel = NSTextField(wrappingLabelWithString: "No activity yet\nConnect to see tunnel status and MCP requests.")
    private let copyLogsButton = NSButton(title: "Copy logs", target: nil, action: nil)
    private let connectionStatusLabel = NSTextField(labelWithString: "Disconnected")
    private let followLogsCheckbox = NSButton(checkboxWithTitle: "Follow new logs", target: nil, action: nil)
    private let saveConnectionButton = LoadingButton(title: "Save connection", target: nil, action: nil)
    private let saveSettingsButton = LoadingButton(title: "Save workspace", target: nil, action: nil)
    private let saveSecurityButton = LoadingButton(title: "Save permissions", target: nil, action: nil)
    private let savePreferencesButton = LoadingButton(title: "Save settings", target: nil, action: nil)
    private let startButton = NSButton(title: "Connect", target: nil, action: nil)
    private let deleteKeyButton = NSButton(title: "Delete API key", target: nil, action: nil)
    private let resetButton = NSButton(title: "Reset all settings…", target: nil, action: nil)
    private let advancedToggleButton = NSButton(title: "Advanced options", target: nil, action: nil)
    private let advancedSettingsGroup = NSStackView()
    private let apiKeyStatusLabel = NSTextField(labelWithString: "")
    private let tabs = NSTabView()
    private let navigation = NSSegmentedControl(labels: [
        "Overview", "Folders", "Connect", "Tasks", "Activity", "Security", "Settings"
    ], trackingMode: .selectOne, target: nil, action: nil)
    private let sidebar = NSVisualEffectView()
    private var sidebarButtons: [NSButton] = []
    private var wideNavigation = false
    private var compactContentConstraints: [NSLayoutConstraint] = []
    private var wideContentConstraints: [NSLayoutConstraint] = []
    private let tasksSummaryLabel = NSTextField(wrappingLabelWithString: "Connect to view running commands")
    private let receiptWarningLabel = NSTextField(wrappingLabelWithString:
        "Connect to view local interrupted-task receipts.")
    private let taskPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let taskDetailsLabel = NSTextField(wrappingLabelWithString: "No running tasks")
    private let refreshTasksButton = NSButton(title: "Refresh tasks", target: nil, action: nil)
    private let cancelTaskButton = NSButton(title: "Cancel selected", target: nil, action: nil)
    private let openTaskActivityButton = NSButton(title: "View activity log", target: nil, action: nil)
    private let revealTaskFolderButton = NSButton(title: "Reveal folder", target: nil, action: nil)
    private let copyTaskOutputButton = NSButton(title: "Copy output", target: nil, action: nil)
    private let taskOutputLabel = NSTextField(labelWithString: "Selected task output")
    private let taskOutputView = NSTextView()
    private let taskOutputScroll = NSScrollView()
    private var desktopTaskList: [DesktopCommandSnapshot] = []
    private var taskRefreshTimer: Timer?
    private var taskRefreshInFlight = false
    private let themeButton = NSButton()
    private static let appearanceKey = "interfaceAppearance"
    private var usesDarkAppearance = false
    private let overviewDirectoryLabel = NSTextField(labelWithString: "Choose a workspace")
    private let overviewPermissionsLabel = NSTextField(wrappingLabelWithString: "Read, edit & delete files. Shell off. Git push off. Codex history off.")
    private let overviewProviderLabel = NSTextField(labelWithString: "OpenAI Secure MCP Tunnel")
    private let overviewLocalLabel = NSTextField(labelWithString: "Local MCP server · port 8008")
    private let overviewChangeButton = NSButton(title: "Change…", target: nil, action: nil)
    private var connectionFormView: NSStackView?
    private var connectionSaveView: NSStackView?
    private var connectionKeyView: NSStackView?
    private var connectionDivider: NSBox?
    private let activeConnectionSummary = NSTextField(wrappingLabelWithString: "")
    private let shareConnectionSection = NSStackView()
    private let shareConnectionHelpLabel = NSTextField(wrappingLabelWithString: "")
    private var cloudflareAccountActions: NSStackView?
    private let cloudflareManagementGroup = NSStackView()
    private let cloudflareManagementToggle = NSButton(title: "Manage Cloudflare & compatibility", target: nil, action: nil)
    private var connectionContent: NSStackView?
    private var connectionScrollView: NSScrollView?

    override func loadView() {
        view = NSView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        refreshLoginItemStatus()
        if loadsSavedConfiguration { loadUpdatePreferences() }
        // Credential loading is deferred until AppDelegate has displayed the
        // window; otherwise macOS Keychain prompts can block initial activation.
        applyAppearance((loadsSavedConfiguration ? UserDefaults.standard.string(forKey: Self.appearanceKey) : nil)
            .map { $0 == "dark" } ?? (view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua))
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        updateTimer?.invalidate()
        taskRefreshTimer?.invalidate()
        shutdownForTermination()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        guard !compactContentConstraints.isEmpty else { return }
        let wide = view.bounds.width >= Layout.compactWindowWidth + Layout.sidebarWidth + 32
        guard wide != wideNavigation else { return }
        wideNavigation = wide
        NSLayoutConstraint.deactivate(wide ? compactContentConstraints : wideContentConstraints)
        NSLayoutConstraint.activate(wide ? wideContentConstraints : compactContentConstraints)
        sidebar.isHidden = !wide
        navigation.isHidden = wide
    }

    private func buildUI() {
        configure(tunnelIDField, placeholder: "tunnel_...")
        configure(apiKeyField, placeholder: "sk-...")
        configure(cloudflareTunnelNameField, placeholder: "Pick a tunnel or type a new name")
        cloudflareTunnelNameField.completes = true
        cloudflareTunnelNameField.numberOfVisibleItems = 8
        cloudflareTunnelNameField.delegate = self
        cloudflareTunnelNameField.toolTip = "Tunnel in the Cloudflare account cloudflared is logged in to. Pick one, or type a new name and click Create."
        configure(cloudflareTokenField, placeholder: "eyJ…")
        cloudflareTokenField.toolTip = "Token of a remotely-managed tunnel (Cloudflare Zero Trust → Networks → Tunnels). Stored in Keychain."

        cloudflareRefreshButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh tunnel list")
        cloudflareRefreshButton.bezelStyle = .rounded
        cloudflareRefreshButton.imagePosition = .imageOnly
        cloudflareRefreshButton.toolTip = "Refresh the tunnel list from Cloudflare"
        cloudflareRefreshButton.target = self
        cloudflareRefreshButton.action = #selector(refreshCloudflareTunnelsAction)
        cloudflareRefreshButton.translatesAutoresizingMaskIntoConstraints = false
        for button in [cloudflareLoginButton, cloudflareCreateButton, cloudflareDeleteButton] {
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.target = self
        }
        cloudflareLoginButton.action = #selector(cloudflareLogin)
        cloudflareLoginButton.toolTip = "Opens your browser to authorize cloudflared for your Cloudflare account"
        cloudflareDeleteButton.action = #selector(deleteCloudflareTunnel)
        cloudflareDeleteButton.contentTintColor = .systemRed
        cloudflareDeleteButton.toolTip = "Delete the selected tunnel from your Cloudflare account"
        cloudflareCreateButton.action = #selector(createCloudflareTunnel)
        cloudflareCreateButton.toolTip = "Create a tunnel with the name above and add a DNS record for the public hostname"
        cloudflareCLIStatusLabel.font = .systemFont(ofSize: 10.5)
        cloudflareCLIStatusLabel.textColor = .secondaryLabelColor
        cloudflareCLIStatusLabel.lineBreakMode = .byTruncatingTail
        cloudflareCLIStatusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        cloudflareCLIStatusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        configure(cloudflareHostnameField, placeholder: "mcp.example.com")
        cloudflareHostnameField.toolTip = "Public hostname routed to this tunnel in the Cloudflare dashboard, pointing at http://127.0.0.1:<MCP port>."
        cloudflareHostnameField.delegate = self
        configure(mcpURLField, placeholder: "Enter a hostname to see the MCP URL")
        mcpURLField.isEditable = false
        mcpURLField.isSelectable = false
        mcpURLField.lineBreakMode = .byTruncatingMiddle
        mcpURLField.toolTip = "Add this endpoint to your MCP client. Use OAuth by default; compatibility URLs contain a secret."

        providerPopup.addItems(withTitles: [
            "OpenAI Secure MCP Tunnel",
            "Cloudflare Tunnel (log in with cloudflared)",
            "Cloudflare Tunnel (dashboard token)",
        ])
        providerPopup.target = self
        providerPopup.action = #selector(providerChanged)
        providerPopup.translatesAutoresizingMaskIntoConstraints = false

        copyURLButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copy MCP URL")
        copyURLButton.bezelStyle = .rounded
        copyURLButton.title = "Copy URL"
        copyURLButton.imagePosition = .imageLeading
        copyURLButton.toolTip = "Copy the MCP endpoint URL. Compatibility mode includes a secret."
        copyURLButton.target = self
        copyURLButton.action = #selector(copyMCPURL)
        copyURLButton.translatesAutoresizingMaskIntoConstraints = false
        regenerateURLButton.image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "Regenerate MCP URL secret")
        regenerateURLButton.bezelStyle = .rounded
        regenerateURLButton.imagePosition = .imageOnly
        regenerateURLButton.toolTip = "Generate a new URL secret. The previous URL stops working."
        regenerateURLButton.target = self
        regenerateURLButton.action = #selector(regenerateMCPURL)
        regenerateURLButton.translatesAutoresizingMaskIntoConstraints = false
        copyTokenButton.bezelStyle = .rounded
        copyTokenButton.target = self
        copyTokenButton.action = #selector(copyMCPToken)
        copyTokenButton.toolTip = "Copy the private login code from this Mac. Paste it only into your ChatToComputerMCP OAuth authorization page."
        copyTokenButton.translatesAutoresizingMaskIntoConstraints = false
        allowCloudflareURLSecretCheckbox.target = self
        allowCloudflareURLSecretCheckbox.action = #selector(cloudflareURLSecretChanged)
        allowCloudflareURLSecretCheckbox.toolTip = "Off by default. URL secrets can be exposed in external proxy/client logs. Use only for clients requiring the old no-auth URL flow."
        configure(profileField, placeholder: "chat-to-computer-mcp")
        profileField.toolTip = "Starts with a letter or number; use only letters, numbers, '.', '_' or '-' (maximum 128 characters)."
        configure(portField, placeholder: "8008")
        portField.delegate = self
        configure(directoryField, placeholder: "Choose a shared directory")
        configure(healthAddressField, placeholder: "127.0.0.1:0")
        healthAddressField.toolTip = "Loopback-only tunnel-client health/admin listener. Use port 0 for an ephemeral port."
        configure(gitUserNameField, placeholder: "Git name for commits (optional)")
        configure(gitUserEmailField, placeholder: "Git email for commits (optional)")

        let chooseImage = NSImage(systemSymbolName: "folder", accessibilityDescription: "Choose directory")!
        let chooseButton = chooseDirectoryButton
        chooseButton.image = chooseImage
        chooseButton.target = self
        chooseButton.action = #selector(chooseDirectory)
        chooseButton.bezelStyle = .rounded
        chooseButton.imagePosition = .imageOnly
        chooseButton.toolTip = "Choose directory"

        logView.isEditable = false
        logView.isSelectable = true
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.backgroundColor = .textBackgroundColor
        logView.textColor = .textColor
        logView.insertionPointColor = .textColor
        logView.string = ""
        logView.textContainerInset = NSSize(width: 8, height: 8)
        logView.isAutomaticQuoteSubstitutionEnabled = false
        logView.isAutomaticSpellingCorrectionEnabled = false
        logView.setAccessibilityLabel("Runtime logs")
        let logScroll = NSScrollView()
        logScroll.hasVerticalScroller = true
        logScroll.borderType = .bezelBorder
        logScroll.documentView = logView

        startButton.cell = ConnectionButtonCell(textCell: startButton.title)
        startButton.target = self
        startButton.action = #selector(startTunnel)
        startButton.keyEquivalent = "\r"
        startButton.toolTip = "Save your settings and connect to the selected workspace"
        startButton.bezelStyle = .rounded
        startButton.controlSize = .large
        updateRunButton(state: .stopped)

        saveConnectionButton.target = self
        saveConnectionButton.action = #selector(saveConnectionOnly)
        saveConnectionButton.bezelStyle = .rounded
        saveConnectionButton.controlSize = .large

        saveSettingsButton.target = self
        saveSettingsButton.action = #selector(saveSettingsOnly)
        saveSettingsButton.bezelStyle = .rounded
        for button in [saveSecurityButton, savePreferencesButton] {
            button.target = self; button.action = #selector(saveSettingsOnly)
            button.bezelStyle = .rounded
            button.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        }

        deleteKeyButton.target = self
        deleteKeyButton.action = #selector(deleteSavedKey)
        deleteKeyButton.bezelStyle = .rounded
        deleteKeyButton.controlSize = .small
        deleteKeyButton.contentTintColor = .systemRed

        deleteCloudflareTokenButton.target = self
        deleteCloudflareTokenButton.action = #selector(deleteSavedKey)
        deleteCloudflareTokenButton.bezelStyle = .rounded
        deleteCloudflareTokenButton.controlSize = .small
        deleteCloudflareTokenButton.contentTintColor = .systemRed

        cloudflareTokenStatusLabel.font = .systemFont(ofSize: 10.5)
        cloudflareTokenStatusLabel.textColor = .secondaryLabelColor
        cloudflareTokenStatusLabel.lineBreakMode = .byTruncatingTail
        cloudflareTokenStatusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        cloudflareTokenStatusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        resetButton.target = self
        resetButton.action = #selector(resetAllSettings)
        resetButton.bezelStyle = .rounded
        resetButton.controlSize = .small
        resetButton.contentTintColor = .systemRed
        resetButton.toolTip = "Delete saved settings, API key, Cloudflare token and URL secret, and generated tunnel profiles"

        advancedToggleButton.target = self
        advancedToggleButton.action = #selector(toggleAdvancedSettings)
        advancedToggleButton.bezelStyle = .inline
        advancedToggleButton.isBordered = false
        advancedToggleButton.image = advancedChevron(expanded: false)
        advancedToggleButton.imagePosition = .imageLeading
        advancedToggleButton.contentTintColor = .secondaryLabelColor

        apiKeyStatusLabel.font = .systemFont(ofSize: 10.5)
        apiKeyStatusLabel.textColor = .secondaryLabelColor
        apiKeyStatusLabel.lineBreakMode = .byTruncatingTail
        apiKeyStatusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        apiKeyStatusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        func fieldRow(_ label: String, _ field: NSView) -> NSStackView {
            field.setAccessibilityLabel(label)
            let labelView = NSTextField(labelWithString: label)
            labelView.font = .systemFont(ofSize: 12, weight: .medium)
            labelView.alignment = .left
            labelView.cell?.alignment = .left
            labelView.textColor = .secondaryLabelColor
            labelView.setContentHuggingPriority(.required, for: .horizontal)
            labelView.setContentCompressionResistancePriority(.required, for: .horizontal)
            labelView.translatesAutoresizingMaskIntoConstraints = false
            labelView.widthAnchor.constraint(equalToConstant: Layout.labelWidth).isActive = true

            let row = NSStackView(views: [labelView, field])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            return row
        }

        func connectionField(_ label: String, _ field: NSView) -> NSStackView {
            field.setAccessibilityLabel(label)
            let labelView = NSTextField(labelWithString: label)
            labelView.font = .systemFont(ofSize: 12, weight: .medium)
            labelView.alignment = .left
            labelView.cell?.alignment = .left
            labelView.textColor = .secondaryLabelColor
            labelView.setContentHuggingPriority(.required, for: .vertical)
            labelView.setContentCompressionResistancePriority(.required, for: .vertical)

            let row = NSStackView(views: [labelView, field])
            row.orientation = .vertical
            row.alignment = .leading
            row.spacing = 5
            return row
        }

        let copySpacer = NSView()
        copySpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let mcpURLControls = NSStackView(views: [copyURLButton, copyTokenButton, copySpacer, regenerateURLButton])
        mcpURLControls.orientation = .horizontal
        mcpURLControls.alignment = .centerY
        mcpURLControls.spacing = 8
        mcpURLControls.detachesHiddenViews = true
        mcpURLWidthConstraint = mcpURLField.widthAnchor.constraint(equalToConstant: Layout.contentWidth - 28)
        mcpURLField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        mcpURLField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let shareTitle = NSTextField(labelWithString: "Connect an AI client")
        shareTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        let shareHelp = shareConnectionHelpLabel
        shareHelp.font = .systemFont(ofSize: 11)
        shareHelp.textColor = .secondaryLabelColor
        shareHelp.preferredMaxLayoutWidth = Layout.contentWidth - 28
        for item in [shareTitle, mcpURLField, mcpURLControls, shareHelp] { shareConnectionSection.addArrangedSubview(item) }
        shareConnectionSection.orientation = .vertical
        shareConnectionSection.alignment = .leading
        shareConnectionSection.spacing = 10
        shareConnectionSection.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        shareConnectionSection.wantsLayer = true
        shareConnectionSection.layer?.cornerRadius = 10
        shareConnectionSection.isHidden = true
        shareConnectionSection.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        mcpURLControls.widthAnchor.constraint(equalToConstant: Layout.contentWidth - 28).isActive = true
        shareHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth - 28).isActive = true
        cloudflareManagementToggle.bezelStyle = .inline
        cloudflareManagementToggle.isBordered = false
        cloudflareManagementToggle.font = .systemFont(ofSize: 11)
        cloudflareManagementToggle.contentTintColor = .secondaryLabelColor
        cloudflareManagementToggle.image = advancedChevron(expanded: false)
        cloudflareManagementToggle.imagePosition = .imageLeading
        cloudflareManagementToggle.target = self
        cloudflareManagementToggle.action = #selector(toggleCloudflareManagement)

        let tunnelControls = NSStackView(views: [cloudflareTunnelNameField, cloudflareRefreshButton])
        tunnelControls.orientation = .horizontal
        tunnelControls.alignment = .centerY
        tunnelControls.spacing = 8
        let tunnelActions = NSStackView(views: [cloudflareLoginButton, cloudflareCreateButton, cloudflareDeleteButton])
        cloudflareAccountActions = tunnelActions
        tunnelActions.orientation = .horizontal
        tunnelActions.alignment = .centerY
        tunnelActions.spacing = 8
        for view in [connectionField("Tunnel", tunnelControls), cloudflareCLIStatusLabel] {
            cloudflareNameSection.addArrangedSubview(view)
        }
        for item in [tunnelActions, allowCloudflareURLSecretCheckbox] { cloudflareManagementGroup.addArrangedSubview(item) }
        cloudflareManagementGroup.orientation = .vertical
        cloudflareManagementGroup.alignment = .leading
        cloudflareManagementGroup.spacing = 10
        cloudflareManagementGroup.isHidden = true
        cloudflareNameSection.orientation = .vertical
        cloudflareNameSection.alignment = .leading
        cloudflareNameSection.spacing = 6
        cloudflareTokenSection.addArrangedSubview(connectionField("Tunnel token", cloudflareTokenField))
        cloudflareTokenSection.orientation = .vertical
        cloudflareTokenSection.alignment = .leading
        cloudflareTokenSection.isHidden = true

        for (group, views) in [
            (openAIGroup, [
                connectionField("Tunnel ID", tunnelIDField),
                connectionField("Runtime API key", apiKeyField),
            ]),
            (cloudflareGroup, [
                cloudflareNameSection,
                cloudflareTokenSection,
                connectionField("Public hostname", cloudflareHostnameField),
                cloudflareManagementToggle,
                cloudflareManagementGroup,
            ]),
        ] {
            views.forEach { group.addArrangedSubview($0) }
            group.orientation = .vertical
            group.alignment = .leading
            group.spacing = 12
            group.detachesHiddenViews = true
        }
        cloudflareGroup.isHidden = true

        let connectionForm = NSStackView(views: [
            connectionField("Provider", providerPopup),
            openAIGroup,
            cloudflareGroup,
        ])
        connectionFormView = connectionForm
        connectionForm.orientation = .vertical
        connectionForm.alignment = .leading
        connectionForm.spacing = 12
        connectionForm.detachesHiddenViews = true

        connectionHelpLabel.font = .systemFont(ofSize: 12)
        connectionHelpLabel.textColor = .secondaryLabelColor
        connectionHelpLabel.preferredMaxLayoutWidth = Layout.contentWidth
        connectionHelpLabel.stringValue = "Use the tunnel ID and API key supplied by your Secure MCP Tunnel. Connect saves your changes automatically."
        connectionHelpLabel.translatesAutoresizingMaskIntoConstraints = false
        let primaryActions = NSStackView(views: [saveConnectionButton])
        primaryActions.orientation = .horizontal
        primaryActions.alignment = .centerY
        primaryActions.distribution = .fillEqually
        primaryActions.spacing = 8
        primaryActions.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        for (row, views) in [
            (openAIKeyRow, [apiKeyStatusLabel, deleteKeyButton]),
            (cloudflareKeyRow, [cloudflareTokenStatusLabel, deleteCloudflareTokenButton]),
        ] {
            views.forEach { row.addArrangedSubview($0) }
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            row.translatesAutoresizingMaskIntoConstraints = false
        }
        cloudflareKeyRow.isHidden = true
        let keyManagementRow = NSStackView(views: [openAIKeyRow, cloudflareKeyRow])
        keyManagementRow.orientation = .vertical
        keyManagementRow.alignment = .leading
        keyManagementRow.spacing = 0
        keyManagementRow.detachesHiddenViews = true
        keyManagementRow.translatesAutoresizingMaskIntoConstraints = false

        connectionSaveView = primaryActions
        connectionKeyView = keyManagementRow
        connectionDivider = divider
        activeConnectionSummary.font = .systemFont(ofSize: 13, weight: .medium)
        activeConnectionSummary.preferredMaxLayoutWidth = Layout.contentWidth
        activeConnectionSummary.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        activeConnectionSummary.isHidden = true
        let oauthTitle = NSTextField(labelWithString: "Authorized OAuth clients")
        oauthTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        let oauthHelp = NSTextField(wrappingLabelWithString:
            "Cloudflare OAuth only. Client names are self-reported; access is bound to server-issued tokens. Choose a connection to inspect its approved workspace scopes or revoke all its tokens.")
        oauthHelp.font = .systemFont(ofSize: 11)
        oauthHelp.textColor = .secondaryLabelColor
        oauthHelp.preferredMaxLayoutWidth = Layout.contentWidth
        oauthHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        oauthClientPicker.addItem(withTitle: "No approved clients")
        oauthClientPicker.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        oauthClientPicker.target = self
        oauthClientPicker.action = #selector(selectedOAuthClientChanged)
        oauthClientPicker.setAccessibilityLabel("Approved OAuth clients")
        oauthClientScopeLabel.textColor = .secondaryLabelColor
        oauthClientScopeLabel.font = .systemFont(ofSize: 11)
        oauthClientScopeLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        for button in [oauthClientRefreshButton, oauthClientRevokeButton] {
            button.target = self
            button.bezelStyle = .rounded
        }
        oauthClientRefreshButton.action = #selector(refreshOAuthClientList)
        oauthClientRevokeButton.action = #selector(revokeSelectedOAuthClient)
        oauthClientRevokeButton.isEnabled = false
        let oauthButtons = NSStackView(views: [oauthClientRefreshButton, oauthClientRevokeButton])
        oauthButtons.orientation = .horizontal
        oauthButtons.spacing = 8
        oauthClientSection.orientation = .vertical
        oauthClientSection.alignment = .leading
        oauthClientSection.spacing = 8
        oauthClientSection.detachesHiddenViews = true
        for view in [oauthTitle, oauthHelp, oauthClientPicker, oauthClientScopeLabel, oauthButtons] {
            oauthClientSection.addArrangedSubview(view)
        }
        oauthClientSection.isHidden = true

        let connectionTitle = NSTextField(labelWithString: "Connection")
        connectionTitle.font = .systemFont(ofSize: 22, weight: .semibold)
        let connectionRoot = NSStackView(views: [
            connectionTitle,
            connectionHelpLabel,
            activeConnectionSummary,
            connectionForm,
            shareConnectionSection,
            primaryActions,
            divider,
            keyManagementRow,
            oauthClientSection,
        ])
        connectionRoot.orientation = .vertical
        connectionRoot.alignment = .leading
        connectionRoot.spacing = 16
        connectionRoot.detachesHiddenViews = true
        connectionRoot.setCustomSpacing(16, after: connectionForm)
        connectionRoot.setCustomSpacing(14, after: primaryActions)
        connectionRoot.setCustomSpacing(10, after: divider)
        connectionRoot.translatesAutoresizingMaskIntoConstraints = false
        connectionContent = connectionRoot

        let connectionPage = NSScrollView()
        connectionPage.hasVerticalScroller = true
        connectionPage.scrollerStyle = .overlay
        connectionPage.drawsBackground = false
        connectionScrollView = connectionPage
        let connectionDocument = TopAlignedDocumentView()
        connectionDocument.translatesAutoresizingMaskIntoConstraints = false
        connectionPage.documentView = connectionDocument
        connectionDocument.addSubview(connectionRoot)
        NSLayoutConstraint.activate([
            connectionDocument.widthAnchor.constraint(equalTo: connectionPage.contentView.widthAnchor),
            connectionRoot.leadingAnchor.constraint(equalTo: connectionDocument.leadingAnchor, constant: 12),
            connectionRoot.trailingAnchor.constraint(lessThanOrEqualTo: connectionDocument.trailingAnchor, constant: -12),
            connectionRoot.topAnchor.constraint(equalTo: connectionDocument.topAnchor, constant: 12),
            connectionRoot.bottomAnchor.constraint(equalTo: connectionDocument.bottomAnchor, constant: -12),
            connectionHelpLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            primaryActions.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            divider.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            keyManagementRow.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            openAIKeyRow.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            cloudflareKeyRow.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            providerPopup.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            copyURLButton.widthAnchor.constraint(equalToConstant: 100),
            regenerateURLButton.widthAnchor.constraint(equalToConstant: Layout.directoryButtonWidth),
            copyTokenButton.widthAnchor.constraint(equalToConstant: 120),
            mcpURLWidthConstraint!,
            saveConnectionButton.heightAnchor.constraint(equalToConstant: Layout.actionButtonHeight),

        ])

        let directoryControls = NSStackView(views: [directoryField, chooseButton])
        directoryControls.orientation = .horizontal
        directoryControls.alignment = .centerY
        directoryControls.spacing = 8
        directoryField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        directoryField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        enableCommandsCheckbox.toolTip = "Allow ChatToComputerMCP to run shell/CLI commands with the current macOS user's permissions."
        let commandWarning = NSTextField(wrappingLabelWithString: "Allows ChatGPT to run shell/CLI commands with the current macOS user's permissions. Enable only for workspaces you trust.")
        commandWarning.font = .systemFont(ofSize: 12)
        commandWarning.textColor = .secondaryLabelColor
        commandWarning.maximumNumberOfLines = 0
        commandWarning.preferredMaxLayoutWidth = Layout.contentWidth

        enableGitPushCheckbox.toolTip = "Allows sending repository contents to configured remotes. Existing SSH identities may be used. Disabled by default."
        enableCodexHistoryCheckbox.toolTip = "Allows creating conversations in your Codex history outside the shared folder. Disabled by default."
        for checkbox in [enableGitPushCheckbox, enableCodexHistoryCheckbox] {
            checkbox.target = self
            checkbox.action = #selector(workspaceOptionsChanged)
        }
        let extraPermissionsHelp = NSTextField(wrappingLabelWithString: "Git push sends code to remote servers and is off by default.")
        extraPermissionsHelp.font = .systemFont(ofSize: 11)
        extraPermissionsHelp.textColor = .secondaryLabelColor
        extraPermissionsHelp.preferredMaxLayoutWidth = Layout.contentWidth
        extraPermissionsHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let integrationTitle = NSTextField(labelWithString: "Optional integrations")
        integrationTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        let integrationHelp = NSTextField(wrappingLabelWithString: "Codex import creates conversations in local Codex history outside approved folders. Enable only if you use Codex; workspace-specific permission still applies.")
        integrationHelp.font = .systemFont(ofSize: 11)
        integrationHelp.textColor = .secondaryLabelColor
        integrationHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let profileRow = fieldRow("Profile", profileField)
        let portRow = fieldRow("MCP port", portField)
        let directoryRow = fieldRow("Default workspace folder", directoryControls)
        for count in [4, 6, 8, 10, 12, 16] {
            commandCapacityMenu.addItem(withTitle: String(count) + " concurrent commands")
            commandCapacityMenu.lastItem?.tag = count
        }
        commandCapacityMenu.selectItem(withTag: 8)
        commandCapacityMenu.setAccessibilityLabel("Concurrent command limit")
        commandCapacityMenu.toolTip = "Maximum simultaneous command jobs across all approved workspaces. Heavy builds should use a lower setting."
        commandCapacityMenu.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let capacityRow = fieldRow("Command capacity (all workspaces)", commandCapacityMenu)
        let healthRow = fieldRow("Health listener", healthAddressField)
        let gitNameRow = fieldRow("Git name", gitUserNameField)
        let gitEmailRow = fieldRow("Git email", gitUserEmailField)

        advancedSettingsGroup.orientation = .vertical
        advancedSettingsGroup.alignment = .leading
        advancedSettingsGroup.spacing = 8
        advancedSettingsGroup.detachesHiddenViews = true
        [profileRow, portRow, healthRow, gitNameRow, gitEmailRow, integrationTitle, enableCodexHistoryCheckbox, integrationHelp, resetButton].forEach {
            advancedSettingsGroup.addArrangedSubview($0)
        }
        advancedSettingsGroup.isHidden = true
        advancedSettingsGroup.translatesAutoresizingMaskIntoConstraints = false

        let workspaceHelp = NSTextField(wrappingLabelWithString:
            "Choose a default workspace for existing clients, then add separately approved folders. AI clients can discover folders using list_workspaces and pass workspace_id directly to their tools. Each folder has separate permissions; global switches set the maximum allowed access.")
        workspaceHelp.font = .systemFont(ofSize: 12)
        workspaceHelp.textColor = .secondaryLabelColor
        workspaceHelp.preferredMaxLayoutWidth = Layout.contentWidth
        workspaceHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        directoryField.lineBreakMode = .byTruncatingMiddle
        directoryField.delegate = self
        enableCommandsCheckbox.target = self
        enableCommandsCheckbox.action = #selector(workspaceOptionsChanged)
        let workspaceTitle = NSTextField(labelWithString: "Workspaces & permissions")
        workspaceTitle.font = .systemFont(ofSize: 22, weight: .semibold)
        workspaceMenu.target = self
        workspaceMenu.action = #selector(workspaceSelectionChanged)
        workspaceMenu.setAccessibilityLabel("Approved workspaces")
        workspaceMenu.toolTip = "Select a workspace to inspect, rename, reveal, or remove"
        workspaceMenu.addItem(withTitle: "Default workspace")
        workspaceMenu.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        workspaceSelectedPath.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        workspaceSelectedPath.textColor = .secondaryLabelColor
        workspaceSelectedPath.maximumNumberOfLines = 2
        workspaceSelectedPath.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        workspaceCountLabel.textColor = .secondaryLabelColor
        workspaceCountLabel.font = .systemFont(ofSize: 11)
        for button in [addWorkspaceButton, removeWorkspaceButton, renameWorkspaceButton,
                       revealWorkspaceButton, copyWorkspaceScopeButton, workspacePermissionButton] {
            button.bezelStyle = .rounded
            button.target = self
            button.setAccessibilityLabel(button.title)
        }
        addWorkspaceButton.action = #selector(addApprovedWorkspaces)
        removeWorkspaceButton.action = #selector(removeApprovedWorkspace)
        renameWorkspaceButton.action = #selector(renameApprovedWorkspace)
        revealWorkspaceButton.action = #selector(revealApprovedWorkspace)
        copyWorkspaceScopeButton.action = #selector(copyApprovedWorkspaceScope)
        workspacePermissionButton.action = #selector(editWorkspacePermissions)
        workspacePermissionLabel.textColor = .secondaryLabelColor
        workspacePermissionLabel.font = .systemFont(ofSize: 12)
        workspacePermissionLabel.widthAnchor.constraint(lessThanOrEqualToConstant: Layout.contentWidth).isActive = true
        let permissionRow = NSStackView(views: [workspacePermissionButton, workspacePermissionLabel])
        permissionRow.orientation = .horizontal
        permissionRow.spacing = 8
        let workspaceActions = NSStackView(views: [
            addWorkspaceButton, renameWorkspaceButton, removeWorkspaceButton,
            revealWorkspaceButton, copyWorkspaceScopeButton
        ])
        workspaceActions.orientation = .horizontal
        workspaceActions.spacing = 6
        workspaceActions.distribution = .fillProportionally
        workspaceActions.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let workspaceSafety = NSTextField(wrappingLabelWithString:
            "Additional workspaces can be changed online. Changed scopes must be idle; OAuth changes require fresh client authorization. Default folder and global permissions require reconnect. Removing approval never deletes files.")
        workspaceSafety.font = .systemFont(ofSize: 11)
        workspaceSafety.textColor = .secondaryLabelColor
        workspaceSafety.preferredMaxLayoutWidth = Layout.contentWidth
        workspaceSafety.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let loginItemTitle = NSTextField(labelWithString: "Background service (optional)")
        loginItemTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        let loginItemHelp = NSTextField(wrappingLabelWithString:
            "LaunchAgent is optional. When enabled, this Mac launches ChatToComputerMCP at the next sign-in and restarts it if it crashes. Always-on additionally relaunches it after normal Quit. Auto-connect uses existing approved credentials; it is off by default. Changes here take effect after the next sign-in, not immediately.")
        loginItemHelp.font = .systemFont(ofSize: 11)
        loginItemHelp.textColor = .secondaryLabelColor
        loginItemHelp.preferredMaxLayoutWidth = Layout.contentWidth
        loginItemHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        for box in [loginStartCheckbox, loginAutoConnectCheckbox, loginAlwaysCheckbox] {
            box.target = self
            box.action = #selector(loginItemOptionsChanged)
        }
        applyLoginSettingsButton.bezelStyle = .rounded
        applyLoginSettingsButton.target = self
        applyLoginSettingsButton.action = #selector(applyLoginItemSettings)
        loginItemStatusLabel.font = .systemFont(ofSize: 11)
        loginItemStatusLabel.textColor = .secondaryLabelColor
        loginItemStatusLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true

        let updateTitle = NSTextField(labelWithString: "Application updates")
        updateTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        let updateHelp = NSTextField(wrappingLabelWithString:
            "Official npm releases only. Download and compile into a new versioned directory; the running MCP session is never restarted. Use Activate update to restart safely when idle, or quit and reopen manually.")
        updateHelp.font = .systemFont(ofSize: 11)
        updateHelp.textColor = .secondaryLabelColor
        updateHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        updateStatusLabel.font = .systemFont(ofSize: 11)
        updateStatusLabel.textColor = .secondaryLabelColor
        updateStatusLabel.maximumNumberOfLines = 4
        updateStatusLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        updateAutoCheckCheckbox.target = self
        updateAutoCheckCheckbox.action = #selector(updatePreferencesChanged)
        updateAutoInstallCheckbox.target = self
        updateAutoInstallCheckbox.action = #selector(updatePreferencesChanged)
        for button in [updateCheckButton, updateInstallButton, updateActivateButton] {
            button.target = self
            button.bezelStyle = .rounded
            button.setAccessibilityLabel(button.title)
        }
        updateCheckButton.action = #selector(checkUpdatesNow)
        updateInstallButton.action = #selector(installSelectedUpdate)
        updateInstallButton.isEnabled = false
        updateActivateButton.action = #selector(activateInstalledUpdate)
        updateActivateButton.isEnabled = false
        let updateButtons = NSStackView(views: [updateCheckButton, updateInstallButton, updateActivateButton])
        updateButtons.orientation = .horizontal
        updateButtons.spacing = 8

        let securityTitle = NSTextField(labelWithString: "Permissions & security")
        securityTitle.font = .systemFont(ofSize: 22, weight: .semibold)
        let securityHelp = NSTextField(wrappingLabelWithString:
            "Global permissions are upper bounds. Set each folder's restrictions in Workspaces. OAuth identifies an approved client grant; a shared tunnel does not authenticate individual conversations.")
        securityHelp.textColor = .secondaryLabelColor
        securityHelp.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let preferencesTitle = NSTextField(labelWithString: "Application settings")
        preferencesTitle.font = .systemFont(ofSize: 22, weight: .semibold)
        func formPage(_ children: [NSView]) -> NSScrollView {
            let stack = NSStackView(views: children)
            stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
            stack.translatesAutoresizingMaskIntoConstraints = false
            let scroll = NSScrollView()
            scroll.hasVerticalScroller = true; scroll.scrollerStyle = .overlay; scroll.drawsBackground = false
            let doc = TopAlignedDocumentView()
            doc.translatesAutoresizingMaskIntoConstraints = false
            scroll.documentView = doc; doc.addSubview(stack)
            NSLayoutConstraint.activate([
                doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
                stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 12),
                stack.trailingAnchor.constraint(lessThanOrEqualTo: doc.trailingAnchor, constant: -12),
                stack.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
                stack.topAnchor.constraint(equalTo: doc.topAnchor, constant: 12),
                stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -12)
            ])
            return scroll
        }
        let settingsPage = formPage([workspaceTitle, workspaceHelp, directoryRow, workspaceCountLabel,
            workspaceMenu, workspaceSelectedPath, workspaceActions, permissionRow, workspaceSafety, capacityRow, saveSettingsButton])
        let securityPage = formPage([securityTitle, securityHelp, enableCommandsCheckbox, commandWarning,
            captureCommandHistoryCheckbox, persistLongTasksCheckbox, enableGitPushCheckbox, extraPermissionsHelp, saveSecurityButton])
        let preferencesPage = formPage([preferencesTitle, loginItemTitle, loginItemHelp, loginStartCheckbox,
            loginAutoConnectCheckbox, loginAlwaysCheckbox, applyLoginSettingsButton, loginItemStatusLabel,
            updateTitle, updateHelp, updateStatusLabel, updateAutoCheckCheckbox, updateAutoInstallCheckbox,
            updateButtons, advancedToggleButton, advancedSettingsGroup, savePreferencesButton])

        logScroll.translatesAutoresizingMaskIntoConstraints = false
        logScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        logScroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let logPage = NSView()
        followLogsCheckbox.state = .on
        followLogsCheckbox.target = self
        followLogsCheckbox.action = #selector(followLogsChanged)
        followLogsCheckbox.toolTip = "Scroll to new output. Turn off to read earlier logs."
        copyLogsButton.target = self
        copyLogsButton.action = #selector(copyLogs)
        copyLogsButton.isEnabled = false
        copyLogsButton.bezelStyle = .rounded
        copyLogsButton.toolTip = "Copy the displayed, redacted runtime logs"
        let clearLogsButton = NSButton(title: "Clear", target: self, action: #selector(clearLogs))
        clearLogsButton.bezelStyle = .rounded
        clearLogsButton.toolTip = "Clear displayed logs without stopping the connection"
        let auditButton = NSButton(title: "Activity audit…", target: self, action: #selector(openActivityAudit))
        auditButton.bezelStyle = .rounded
        let logToolbar = NSStackView(views: [followLogsCheckbox, NSView(), auditButton, copyLogsButton, clearLogsButton])
        logToolbar.orientation = .horizontal
        logToolbar.translatesAutoresizingMaskIntoConstraints = false
        logPage.addSubview(logToolbar)
        logPage.addSubview(logScroll)
        activityEmptyLabel.font = .systemFont(ofSize: 12)
        activityEmptyLabel.textColor = .secondaryLabelColor
        activityEmptyLabel.alignment = .center
        activityEmptyLabel.translatesAutoresizingMaskIntoConstraints = false
        logPage.addSubview(activityEmptyLabel)
        NSLayoutConstraint.activate([
            activityEmptyLabel.centerXAnchor.constraint(equalTo: logScroll.centerXAnchor),
            activityEmptyLabel.centerYAnchor.constraint(equalTo: logScroll.centerYAnchor),
            activityEmptyLabel.widthAnchor.constraint(lessThanOrEqualTo: logScroll.widthAnchor, constant: -32),
            logScroll.leadingAnchor.constraint(equalTo: logPage.leadingAnchor, constant: 12),
            logScroll.trailingAnchor.constraint(equalTo: logPage.trailingAnchor, constant: -12),
            logToolbar.leadingAnchor.constraint(equalTo: logPage.leadingAnchor, constant: 12),
            logToolbar.trailingAnchor.constraint(equalTo: logPage.trailingAnchor, constant: -12),
            logToolbar.topAnchor.constraint(equalTo: logPage.topAnchor, constant: 8),
            logScroll.topAnchor.constraint(equalTo: logToolbar.bottomAnchor, constant: 8),
            logScroll.bottomAnchor.constraint(equalTo: logPage.bottomAnchor, constant: -12),
        ])

        tabs.tabViewType = .noTabsNoBorder
        tabs.translatesAutoresizingMaskIntoConstraints = false
        tabs.delegate = self

        let configTab = NSTabViewItem(identifier: "config")
        configTab.label = "Connection"
        configTab.view = connectionPage

        let settingsTab = NSTabViewItem(identifier: "settings")
        settingsTab.label = "Workspace"
        settingsTab.view = settingsPage

        let logTab = NSTabViewItem(identifier: "log")
        logTab.label = "Activity"
        logTab.view = logPage

        let taskTitle = NSTextField(labelWithString: "Command center")
        taskTitle.font = .systemFont(ofSize: 22, weight: .semibold)
        let taskHelp = NSTextField(wrappingLabelWithString:
            "Live command sessions across approved workspaces. Output updates automatically while this page is visible. Short and long commands can both be inspected and cancelled locally.")
        taskHelp.font = .systemFont(ofSize: 12)
        taskHelp.textColor = .secondaryLabelColor
        taskHelp.preferredMaxLayoutWidth = Layout.contentWidth
        tasksSummaryLabel.font = .systemFont(ofSize: 13, weight: .medium)
        tasksSummaryLabel.maximumNumberOfLines = 3
        receiptWarningLabel.textColor = .secondaryLabelColor
        receiptWarningLabel.font = .systemFont(ofSize: 12)
        receiptWarningLabel.maximumNumberOfLines = 3
        receiptWarningLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        taskPicker.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        taskPicker.addItem(withTitle: "No command sessions")
        taskPicker.target = self
        taskPicker.action = #selector(selectedTaskChanged)
        taskPicker.setAccessibilityLabel("Command sessions")
        taskDetailsLabel.textColor = .secondaryLabelColor
        taskDetailsLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        taskDetailsLabel.maximumNumberOfLines = 3
        taskDetailsLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        for button in [refreshTasksButton, cancelTaskButton, openTaskActivityButton,
                       revealTaskFolderButton, copyTaskOutputButton] {
            button.bezelStyle = .rounded
            button.target = self
            button.setAccessibilityLabel(button.title)
        }
        refreshTasksButton.action = #selector(refreshDesktopTasks)
        cancelTaskButton.action = #selector(cancelSelectedDesktopTask)
        cancelTaskButton.isEnabled = false
        openTaskActivityButton.action = #selector(showActivity)
        revealTaskFolderButton.action = #selector(revealSelectedTaskFolder)
        revealTaskFolderButton.isEnabled = false
        copyTaskOutputButton.action = #selector(copySelectedTaskOutput)
        copyTaskOutputButton.toolTip = "Output may contain secrets. Copy only when you intend to share it."
        copyTaskOutputButton.isEnabled = false
        taskOutputLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        taskOutputView.isEditable = false
        taskOutputView.isSelectable = true
        taskOutputView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        taskOutputView.string = "Choose a task to inspect its bounded stdout/stderr."
        taskOutputView.textContainerInset = NSSize(width: 8, height: 8)
        taskOutputScroll.hasVerticalScroller = true
        taskOutputScroll.drawsBackground = false
        taskOutputScroll.documentView = taskOutputView
        taskOutputScroll.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        taskOutputScroll.heightAnchor.constraint(equalToConstant: 160).isActive = true
        persistLongTasksCheckbox.toolTip = "Independent workers retain bounded output on disk. Disconnect cancels tasks; quitting preserves launched tasks. Queued tasks are never replayed."
        captureCommandHistoryCheckbox.toolTip = "Command content and output may contain secrets. Off by default; only local metadata is recorded unless you opt in."
        captureCommandHistoryCheckbox.setAccessibilityLabel("Keep command text and output in local history")
        let historyButton = NSButton(title: "Open command history…", target: self, action: #selector(openCommandHistory))
        historyButton.bezelStyle = .rounded
        let taskActions = NSStackView(views: [
            refreshTasksButton, cancelTaskButton, revealTaskFolderButton,
            copyTaskOutputButton, openTaskActivityButton])
        taskActions.orientation = .horizontal
        taskActions.spacing = 10
        taskActions.widthAnchor.constraint(equalToConstant: Layout.contentWidth).isActive = true
        let taskStack = NSStackView(views: [
            taskTitle, taskHelp, tasksSummaryLabel, receiptWarningLabel, historyButton, taskPicker,
            taskDetailsLabel, taskActions, taskOutputLabel, taskOutputScroll])
        taskStack.orientation = .vertical
        taskStack.alignment = .leading
        taskStack.spacing = 13
        let taskScroll = NSScrollView()
        taskScroll.hasVerticalScroller = true
        taskScroll.scrollerStyle = .overlay
        taskScroll.drawsBackground = false
        let taskDocument = TopAlignedDocumentView()
        taskDocument.translatesAutoresizingMaskIntoConstraints = false
        taskScroll.documentView = taskDocument
        taskDocument.addSubview(taskStack)
        taskStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            taskDocument.widthAnchor.constraint(equalTo: taskScroll.contentView.widthAnchor),
            taskStack.leadingAnchor.constraint(equalTo: taskDocument.leadingAnchor, constant: 12),
            taskStack.trailingAnchor.constraint(lessThanOrEqualTo: taskDocument.trailingAnchor, constant: -12),
            taskStack.topAnchor.constraint(equalTo: taskDocument.topAnchor, constant: 12),
            taskStack.bottomAnchor.constraint(equalTo: taskDocument.bottomAnchor, constant: -12),
        ])
        let taskTab = NSTabViewItem(identifier: "tasks")
        taskTab.label = "Tasks"
        taskTab.view = taskScroll

        let overviewTab = NSTabViewItem(identifier: "overview")
        overviewTab.label = "Overview"
        overviewTab.view = buildOverview()
        tabs.addTabViewItem(overviewTab)
        tabs.addTabViewItem(settingsTab)
        tabs.addTabViewItem(configTab)
        tabs.addTabViewItem(taskTab)
        tabs.addTabViewItem(logTab)
        let securityTab = NSTabViewItem(identifier: "security")
        securityTab.label = "Security"; securityTab.view = securityPage
        tabs.addTabViewItem(securityTab)
        let preferencesTab = NSTabViewItem(identifier: "preferences")
        preferencesTab.label = "Settings"; preferencesTab.view = preferencesPage
        tabs.addTabViewItem(preferencesTab)

        let footerDivider = NSBox()
        footerDivider.boxType = .separator
        footerDivider.translatesAutoresizingMaskIntoConstraints = false

        connectionStatusLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        connectionDetailLabel.font = .systemFont(ofSize: 11)
        connectionDetailLabel.textColor = .secondaryLabelColor
        connectionDetailLabel.lineBreakMode = .byTruncatingMiddle
        connectionDetailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let statusText = NSStackView(views: [connectionStatusLabel, connectionDetailLabel])
        statusText.orientation = .vertical
        statusText.alignment = .leading
        statusText.spacing = 4
        activityIndicator.style = .spinning
        activityIndicator.controlSize = .small
        activityIndicator.isDisplayedWhenStopped = false
        let statusRow = NSStackView(views: [activityIndicator, statusText, NSView(), startButton])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY
        statusRow.spacing = 12
        statusRow.translatesAutoresizingMaskIntoConstraints = false
        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(footerDivider)
        footer.addSubview(statusRow)

        let appIcon = NSImageView()
        appIcon.image = NSImage(named: NSImage.Name("AppIcon")) ?? NSImage(named: NSImage.applicationIconName)
        appIcon.imageScaling = .scaleProportionallyUpOrDown
        appIcon.translatesAutoresizingMaskIntoConstraints = false
        appIcon.widthAnchor.constraint(equalToConstant: 28).isActive = true
        appIcon.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let appTitle = NSTextField(labelWithString: appName)
        appTitle.font = .systemFont(ofSize: 17, weight: .semibold)
        themeButton.bezelStyle = .rounded
        themeButton.target = self
        themeButton.action = #selector(toggleAppearance)
        themeButton.imagePosition = .imageLeading
        themeButton.setAccessibilityIdentifier("appearance-toggle")
        let header = NSStackView(views: [appIcon, appTitle, NSView(), themeButton])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 10
        header.translatesAutoresizingMaskIntoConstraints = false
        navigation.target = self
        navigation.action = #selector(navigate)
        navigation.segmentStyle = .rounded
        navigation.segmentDistribution = .fillEqually
        navigation.selectedSegment = 0
        navigation.controlSize = .regular
        navigation.translatesAutoresizingMaskIntoConstraints = false
        navigation.setAccessibilityLabel("App sections")
        feedbackLabel.font = .systemFont(ofSize: 12)
        feedbackLabel.maximumNumberOfLines = 3
        feedbackLabel.preferredMaxLayoutWidth = Layout.contentWidth - 110
        feedbackLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        viewLogsButton.bezelStyle = .inline
        viewLogsButton.target = self
        viewLogsButton.action = #selector(showActivity)
        viewLogsButton.isHidden = true
        let feedbackRow = NSStackView(views: [feedbackLabel, NSView(), viewLogsButton])
        feedbackRow.orientation = .horizontal
        feedbackRow.alignment = .centerY
        feedbackRow.spacing = 8
        feedbackRow.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)
        view.addSubview(feedbackRow)
        view.addSubview(navigation)
        sidebar.material = .sidebar
        sidebar.blendingMode = .withinWindow
        sidebar.state = .active
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        sidebar.isHidden = true
        let sectionNames = ["Overview", "Workspaces", "Connection", "Command center", "Activity", "Security", "Settings"]
        let sectionIcons = ["square.grid.2x2", "folder", "link", "terminal", "list.bullet.rectangle", "lock.shield", "gearshape"]
        let sidebarStack = NSStackView()
        sidebarStack.orientation = .vertical; sidebarStack.alignment = .leading; sidebarStack.spacing = 5
        sidebarStack.translatesAutoresizingMaskIntoConstraints = false
        let sidebarTitle = NSTextField(labelWithString: "GATEWAY")
        sidebarTitle.font = .systemFont(ofSize: 10, weight: .semibold)
        sidebarTitle.textColor = .secondaryLabelColor
        sidebarStack.addArrangedSubview(sidebarTitle)
        for (index, name) in sectionNames.enumerated() {
            let button = NSButton(title: name, target: self, action: #selector(selectSidebarSection(_:)))
            button.tag = index; button.setButtonType(.onOff); button.bezelStyle = .recessed
            button.image = NSImage(systemSymbolName: sectionIcons[index], accessibilityDescription: nil)
            button.imagePosition = .imageLeading; button.alignment = .left
            button.font = .systemFont(ofSize: 13, weight: .medium)
            button.state = index == 0 ? .on : .off
            button.setAccessibilityLabel(name)
            sidebarStack.addArrangedSubview(button)
            button.widthAnchor.constraint(equalToConstant: Layout.sidebarWidth - 20).isActive = true
            button.heightAnchor.constraint(equalToConstant: 31).isActive = true
            sidebarButtons.append(button)
        }
        sidebar.addSubview(sidebarStack)
        view.addSubview(sidebar)
        view.addSubview(tabs)
        view.addSubview(footer)
        compactContentConstraints = [
            tabs.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            tabs.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: 10)
        ]
        wideContentConstraints = [
            tabs.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: 12),
            tabs.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10)
        ]
        NSLayoutConstraint.activate(compactContentConstraints)
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            sidebar.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            sidebar.bottomAnchor.constraint(equalTo: feedbackRow.topAnchor, constant: -8),
            sidebar.widthAnchor.constraint(equalToConstant: Layout.sidebarWidth),
            sidebarStack.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 10),
            sidebarStack.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 14),
            tabs.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            header.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            navigation.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            navigation.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            navigation.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            navigation.heightAnchor.constraint(equalToConstant: 30),
            tabs.bottomAnchor.constraint(equalTo: feedbackRow.topAnchor, constant: -8),
            feedbackRow.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            feedbackRow.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            feedbackRow.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -10),
            feedbackRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 18),

            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: Layout.footerHeight),
            footerDivider.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            footerDivider.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            footerDivider.topAnchor.constraint(equalTo: footer.topAnchor),
            statusRow.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            statusRow.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            statusRow.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            statusText.widthAnchor.constraint(lessThanOrEqualToConstant: Layout.contentWidth - 160),
            startButton.widthAnchor.constraint(equalToConstant: 140),
            startButton.heightAnchor.constraint(equalToConstant: Layout.actionButtonHeight),

            saveSettingsButton.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            connectionRoot.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            tunnelIDField.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            apiKeyField.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            cloudflareTunnelNameField.widthAnchor.constraint(equalToConstant: Layout.contentWidth - Layout.directoryButtonWidth - 8),
            cloudflareRefreshButton.widthAnchor.constraint(equalToConstant: Layout.directoryButtonWidth),
            cloudflareTokenField.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            cloudflareCLIStatusLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            cloudflareHostnameField.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            profileField.widthAnchor.constraint(equalToConstant: Layout.fieldWidth),
            portField.widthAnchor.constraint(equalToConstant: Layout.fieldWidth),
            directoryField.widthAnchor.constraint(equalToConstant: Layout.directoryFieldWidth),
            chooseButton.widthAnchor.constraint(equalToConstant: Layout.directoryButtonWidth),
            healthAddressField.widthAnchor.constraint(equalToConstant: Layout.fieldWidth),
            gitUserNameField.widthAnchor.constraint(equalToConstant: Layout.fieldWidth),
            gitUserEmailField.widthAnchor.constraint(equalToConstant: Layout.fieldWidth),
        ])
    }

    private func buildOverview() -> NSView {
        func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: size, weight: weight)
            field.preferredMaxLayoutWidth = Layout.contentWidth - 40
            return field
        }
        func column(_ views: [NSView], spacing: CGFloat = 10) -> NSStackView {
            let stack = NSStackView(views: views)
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = spacing
            return stack
        }
        func panel(_ stack: NSStackView) -> NSBox {
            let box = NSBox()
            box.boxType = .custom
            box.titlePosition = .noTitle
            box.fillColor = .controlBackgroundColor
            box.borderColor = .separatorColor
            box.borderWidth = 1
            box.cornerRadius = 10
            box.contentViewMargins = .zero
            stack.translatesAutoresizingMaskIntoConstraints = false
            box.contentView!.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: box.contentView!.leadingAnchor, constant: 14),
                stack.trailingAnchor.constraint(equalTo: box.contentView!.trailingAnchor, constant: -14),
                stack.topAnchor.constraint(equalTo: box.contentView!.topAnchor, constant: 14),
                stack.bottomAnchor.constraint(equalTo: box.contentView!.bottomAnchor, constant: -14),
                box.widthAnchor.constraint(equalToConstant: Layout.contentWidth),
            ])
            return box
        }
        let title = label("Workspace overview", size: 19, weight: .semibold)
        workspaceSummaryLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        workspaceSummaryLabel.lineBreakMode = .byTruncatingMiddle
        workspaceSummaryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        overviewDirectoryLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        overviewDirectoryLabel.textColor = .secondaryLabelColor
        overviewDirectoryLabel.lineBreakMode = .byTruncatingMiddle
        overviewDirectoryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        overviewDirectoryLabel.setAccessibilityLabel("Shared directory path")
        let folderIcon = NSImageView()
        folderIcon.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Shared workspace")
        folderIcon.contentTintColor = .systemRed
        folderIcon.translatesAutoresizingMaskIntoConstraints = false
        folderIcon.widthAnchor.constraint(equalToConstant: 26).isActive = true
        folderIcon.heightAnchor.constraint(equalToConstant: 26).isActive = true
        overviewChangeButton.bezelStyle = .rounded
        overviewChangeButton.target = self
        overviewChangeButton.action = #selector(openWorkspace)
        let folderText = column([workspaceSummaryLabel, overviewDirectoryLabel], spacing: 4)
        folderText.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let folderRow = NSStackView(views: [folderIcon, folderText, overviewChangeButton])
        folderRow.alignment = .centerY
        folderRow.distribution = .fill
        folderRow.spacing = 12
        overviewChangeButton.setContentHuggingPriority(.required, for: .horizontal)
        folderRow.widthAnchor.constraint(equalToConstant: Layout.contentWidth - 28).isActive = true
        let divider = NSBox()
        divider.boxType = .separator
        overviewPermissionsLabel.font = .systemFont(ofSize: 12)
        overviewPermissionsLabel.textColor = .secondaryLabelColor
        overviewPermissionsLabel.preferredMaxLayoutWidth = Layout.contentWidth - 28
        overviewPermissionsLabel.widthAnchor.constraint(equalToConstant: Layout.contentWidth - 28).isActive = true
        let workspacePanel = panel(column([folderRow, divider, overviewPermissionsLabel], spacing: 10))
        let localTitle = label("This Mac", weight: .semibold)
        overviewLocalLabel.font = .systemFont(ofSize: 12)
        overviewLocalLabel.textColor = .secondaryLabelColor
        overviewProviderLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        overviewProviderLabel.lineBreakMode = .byTruncatingTail
        overviewProviderLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let providerHelp = label("Manage in Connection", size: 12)
        providerHelp.textColor = .secondaryLabelColor
        let route = NSStackView(views: [column([localTitle, overviewLocalLabel], spacing: 4),
                                        label("→", size: 20),
                                        column([overviewProviderLabel, providerHelp], spacing: 4)])
        route.alignment = .centerY
        route.spacing = 14
        route.distribution = .fill
        let routePanel = panel(column([route]))
        let detailsButton = NSButton(title: "Connection details", target: self, action: #selector(openConnection))
        detailsButton.bezelStyle = .rounded
        let boundary = label("Only your selected folder is shared by file tools.", size: 12)
        boundary.textColor = .secondaryLabelColor
        let boundaryRow = NSStackView(views: [boundary, NSView(), detailsButton])
        boundaryRow.alignment = .centerY
        boundaryRow.spacing = 10
        let closing = label("Closing the window keeps sharing active. Use Disconnect to stop sharing.", size: 12)
        closing.textColor = .secondaryLabelColor
        let stack = column([title, workspacePanel, label("Connection route", weight: .semibold),
                            routePanel, boundaryRow, closing], spacing: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        let document = TopAlignedDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -12),
        ])
        return scroll
    }

    @objc private func selectSidebarSection(_ sender: NSButton) {
        navigation.selectedSegment = sender.tag
        navigate()
    }

    @objc private func navigate() {
        guard tabs.tabViewItems.indices.contains(navigation.selectedSegment) else { return }
        tabs.selectTabViewItem(at: navigation.selectedSegment)
        if tabs.selectedTabViewItem?.identifier as? String == "config",
                  selectedProvider == .cloudflare {
            refreshOAuthClientList()
        }
    }

    @objc private func openWorkspace() { tabs.selectTabViewItem(withIdentifier: "settings") }
    @objc private func openConnection() { tabs.selectTabViewItem(withIdentifier: "config") }

    @objc private func refreshOAuthClientList() {
        runtime.fetchDesktopOAuthClients { [weak self] entries in
            guard let self else { return }
            let previousID = self.desktopOAuthClients.indices.contains(
                self.oauthClientPicker.indexOfSelectedItem)
                ? self.desktopOAuthClients[self.oauthClientPicker.indexOfSelectedItem].id : nil
            self.desktopOAuthClients = entries
            self.oauthClientPicker.removeAllItems()
            if entries.isEmpty {
                self.oauthClientPicker.addItem(withTitle: "No approved clients (or not connected)")
            } else {
                for entry in entries {
                    let suffix = String(entry.id.prefix(8))
                    self.oauthClientPicker.addItem(withTitle: entry.displayName + " · " + suffix)
                }
            }
            self.oauthClientPicker.selectItem(at:
                entries.firstIndex { $0.id == previousID } ?? 0)
            self.selectedOAuthClientChanged()
        }
    }

    @objc private func selectedOAuthClientChanged() {
        let index = oauthClientPicker.indexOfSelectedItem
        guard desktopOAuthClients.indices.contains(index) else {
            oauthClientScopeLabel.stringValue =
                "No clients to manage. Complete an OAuth pairing from a ChatGPT/Claude client first."
            oauthClientRevokeButton.isEnabled = false
            return
        }
        let entry = desktopOAuthClients[index]
        let scopes = entry.approvedWorkspaces.map { scopeID in
            additionalWorkspaces.first { $0.id == scopeID }?.name
                ?? (scopeID == "default" ? "Default workspace" : scopeID)
        }.joined(separator: ", ")
        oauthClientScopeLabel.stringValue =
            "Approved: " + scopes + ". Name is self-reported; identity is verified from its bearer token."
        oauthClientRevokeButton.isEnabled = runtime.state == .running
    }

    @objc private func revokeSelectedOAuthClient() {
        let index = oauthClientPicker.indexOfSelectedItem
        guard desktopOAuthClients.indices.contains(index) else { return }
        let entry = desktopOAuthClients[index]
        let alert = NSAlert()
        alert.messageText = "Revoke this OAuth client?"
        alert.informativeText = entry.displayName +
            " — this revokes its current access and refresh tokens. It must pair again to reconnect."
        alert.addButton(withTitle: "Revoke access")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        oauthClientRevokeButton.isEnabled = false
        runtime.revokeDesktopOAuthClient(entry.id) { [weak self] error in
            guard let self else { return }
            if let error { self.showFeedback(error, isError: true) }
            else { self.showFeedback("OAuth client tokens revoked. Re-pairing is required.") }
            self.refreshOAuthClientList()
        }
    }

    private func loadUpdatePreferences() {
        do {
            let prefs = try DesktopUpdater.readPreferences()
            updateAutoCheckCheckbox.state = prefs.checkAutomatically ? .on : .off
            updateAutoInstallCheckbox.state = prefs.installAutomatically ? .on : .off
            updateAutoInstallCheckbox.isEnabled = prefs.checkAutomatically
        } catch {
            updateAutoCheckCheckbox.state = .off
            updateAutoInstallCheckbox.state = .off
            updateAutoInstallCheckbox.isEnabled = false
            updateStatusLabel.stringValue =
                "Updater preferences could not be read safely: " + error.localizedDescription
        }
    }

    private func refreshUpdateMonitoring() {
        updateTimer?.invalidate()
        updateTimer = nil
        guard loadsSavedConfiguration, updateAutoCheckCheckbox.state == .on else { return }
        // Automatic actions happen only while this GUI is running. No hidden
        // system agent, privileged command or background daemon is installed.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 12 * 3_600,
                                           repeats: true) { [weak self] _ in
            self?.performUpdateCheck(automatic: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.updateAutoCheckCheckbox.state == .on else { return }
            self.performUpdateCheck(automatic: true)
        }
    }

    @objc private func updatePreferencesChanged() {
        if updateAutoCheckCheckbox.state != .on {
            updateAutoInstallCheckbox.state = .off
        }
        updateAutoInstallCheckbox.isEnabled = updateAutoCheckCheckbox.state == .on
        guard loadsSavedConfiguration else { return }
        let prefs = DesktopUpdatePreferences(schema: 1,
            checkAutomatically: updateAutoCheckCheckbox.state == .on,
            installAutomatically: updateAutoInstallCheckbox.state == .on)
        do {
            try DesktopUpdater.writePreferences(prefs)
            updateStatusLabel.stringValue = prefs.checkAutomatically
                ? "Automatic checks enabled while the app is open. New versions " +
                  (prefs.installAutomatically ? "will install without restarting." :
                                             "will need your approval to install.")
                : "Automatic update checks and installs are disabled."
            refreshUpdateMonitoring()
        } catch {
            updateStatusLabel.stringValue =
                "Could not save updater preferences: " + error.localizedDescription
            updateAutoCheckCheckbox.state = .off
            updateAutoInstallCheckbox.state = .off
            updateAutoInstallCheckbox.isEnabled = false
            updateTimer?.invalidate()
            updateTimer = nil
        }
    }

    @objc private func checkUpdatesNow() {
        performUpdateCheck(automatic: false)
    }

    private func performUpdateCheck(automatic: Bool) {
        guard !updateBusy else { return }
        updateBusy = true
        updateLatestVersion = nil
        updateActivateButton.isEnabled = false
        updateCheckButton.isEnabled = false
        updateInstallButton.isEnabled = false
        updateStatusLabel.stringValue = "Checking official npm Registry…"
        DesktopUpdater.check { [weak self] result in
            guard let self else { return }
            self.updateBusy = false
            self.updateCheckButton.isEnabled = true
            switch result {
            case .failure(let error):
                self.updateStatusLabel.stringValue =
                    "Could not check for an update: " + error.localizedDescription
            case .success(let latest):
                self.updateLatestVersion = latest
                let current = DesktopUpdater.currentVersion()
                guard DesktopUpdater.isNewer(latest, than: current) else {
                    self.updateStatusLabel.stringValue =
                        "You're up to date (running v\(current), npm latest v\(latest))."
                    return
                }
                if DesktopUpdater.readyForActivation(latest) {
                    self.updateActivateButton.isEnabled = true
                    self.updateStatusLabel.stringValue =
                        "v\(latest) is selected for the next launch. Choose Activate update when idle; " +
                        "the current connection is not interrupted."
                    return
                }
                self.updateStatusLabel.stringValue =
                    "Update available: v\(current) → v\(latest). Install or verify a retained release before activation."
                self.updateInstallButton.isEnabled = true
                if automatic && self.updateAutoInstallCheckbox.state == .on {
                    self.performUpdateInstall()
                }
            }
        }
    }

    @objc private func installSelectedUpdate() {
        performUpdateInstall()
    }

    private func performUpdateInstall() {
        guard !updateBusy, let version = updateLatestVersion,
              DesktopUpdater.isNewer(version, than: DesktopUpdater.currentVersion()) else { return }
        updateBusy = true
        updateCheckButton.isEnabled = false
        updateInstallButton.isEnabled = false
        updateActivateButton.isEnabled = false
        updateStatusLabel.stringValue =
            "Installing or verifying official v\(version) for the next launch. " +
            "The current app and AI tasks continue running…"
        DesktopUpdater.install(version: version) { [weak self] result in
            guard let self else { return }
            self.updateBusy = false
            self.updateCheckButton.isEnabled = true
            switch result {
            case .success:
                self.updateActivateButton.isEnabled = true
                self.updateStatusLabel.stringValue =
                    "v\(version) installed successfully. Choose Activate update when idle " +
                    "to use it. No active tasks, tunnel or LaunchAgent were restarted."
            case .failure(let error):
                self.updateStatusLabel.stringValue =
                    "Update failed: " + error.localizedDescription
                self.updateInstallButton.isEnabled = true
            }
        }
    }

    @objc private func activateInstalledUpdate() {
        guard !updateBusy, let version = updateLatestVersion,
              DesktopUpdater.isNewer(version, than: DesktopUpdater.currentVersion()) else { return }
        guard DesktopUpdater.readyForActivation(version) else {
            updateActivateButton.isEnabled = false
            updateInstallButton.isEnabled = true
            updateStatusLabel.stringValue =
                "The selected release changed or is incomplete. Install the official update before activating."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Activate v\(version)?"
        alert.informativeText = "The app will restart only if all commands and accepted requests have finished. No active work will be cancelled. Reconnect the tunnel from the new app if needed."
        alert.addButton(withTitle: "Activate when idle")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        updateBusy = true
        updateActivateButton.isEnabled = false
        updateCheckButton.isEnabled = false
        let wasAutomatic = automaticConnectionEnabled
        automaticConnectionEnabled = false
        reconnectTask?.cancel()
        runtime.activateUpdateWhenIdle(schedule: { try DesktopUpdater.scheduleActivation(version: version) }) { [weak self] error in
            guard let self else { return }
            if let error {
                self.updateBusy = false
                self.updateActivateButton.isEnabled = true
                self.updateCheckButton.isEnabled = true
                self.automaticConnectionEnabled = wasAutomatic
                self.showError(error)
            } else {
                NSApp.terminate(nil)
            }
        }
    }

    @objc private func openCommandHistory() {
        let profile = profileField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let controller = CommandHistoryViewController(profile: profile)
        let window = NSWindow(contentViewController: controller)
        window.title = "Command history — ChatToComputerMCP"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.setContentSize(NSSize(width: 820, height: 640))
        window.contentMinSize = NSSize(width: 620, height: 440)
        window.isReleasedWhenClosed = false
        commandHistoryWindow?.close()
        commandHistoryWindow = window
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func refreshDesktopTasks() {
        guard !taskRefreshInFlight else { return }
        taskRefreshInFlight = true
        runtime.fetchDesktopReceiptSummary { [weak self] summary in
            guard let self else { return }
            guard let summary else {
                self.receiptWarningLabel.stringValue =
                    "Connect to inspect durable task receipts; no tasks are automatically resumed."
                self.receiptWarningLabel.textColor = .secondaryLabelColor
                return
            }
            let interrupted = summary["interrupted", default: 0]
            self.receiptWarningLabel.stringValue = interrupted > 0
                ? "\(interrupted) prior command\(interrupted == 1 ? "" : "s") interrupted or unconfirmed. Inspect actual effects before intentional retry; no command was restarted automatically."
                : "No unconfirmed prior command receipts. Finished command IDs remain protected from automatic replay."
            self.receiptWarningLabel.textColor = interrupted > 0
                ? .systemOrange : .secondaryLabelColor
        }
        runtime.fetchDesktopCommands { [weak self] entries in
            guard let self else { return }
            self.taskRefreshInFlight = false
            let previousID = self.desktopTaskList.indices.contains(self.taskPicker.indexOfSelectedItem)
                ? self.desktopTaskList[self.taskPicker.indexOfSelectedItem].sessionID : nil
            let changed = self.desktopTaskList != entries
            self.desktopTaskList = entries
            let queued = entries.filter { $0.state == "queued" }.count
            let active = entries.filter { $0.active && $0.state != "queued" }.count
            let short = entries.filter { $0.active && $0.sessionID.hasPrefix("sync-") }.count
            self.tasksSummaryLabel.stringValue = "\(active) running or stopping (\(short) short) · \(queued) queued across approved workspaces."
            if changed || self.taskPicker.numberOfItems == 0 {
                self.taskPicker.removeAllItems()
                if entries.isEmpty {
                    self.taskPicker.addItem(withTitle: "No recorded command sessions")
                } else {
                    for entry in entries {
                        self.taskPicker.addItem(withTitle: "\(entry.workspaceName) · \(entry.requestID) · \(entry.state)")
                    }
                }
                let preferred = entries.firstIndex { $0.sessionID == previousID } ?? 0
                self.taskPicker.selectItem(at: preferred)
            }
            self.selectedTaskChanged()
        }
    }

    @objc private func selectedTaskChanged() {
        let index = taskPicker.indexOfSelectedItem
        guard desktopTaskList.indices.contains(index) else {
            taskDetailsLabel.stringValue = "Select Refresh tasks while connected to review live sessions."
            cancelTaskButton.isEnabled = false
            revealTaskFolderButton.isEnabled = false
            copyTaskOutputButton.isEnabled = false
            taskOutputView.string = "No selected command output."
            return
        }
        let task = desktopTaskList[index]
        taskDetailsLabel.stringValue = "Workspace: \(task.workspaceName)\\nFolder: \(task.cwd)\\nState: \(task.state)"
        taskDetailsLabel.toolTip = task.cwd
        cancelTaskButton.isEnabled = task.active && runtime.state == .running
        revealTaskFolderButton.isEnabled = FileManager.default.fileExists(atPath: task.cwd)
        copyTaskOutputButton.isEnabled = false
        if taskOutputView.string == "No selected command output." {
            taskOutputView.string = "Loading bounded command output…"
        }
        runtime.fetchDesktopCommandOutput(workspaceID: task.workspaceID,
                                          sessionID: task.sessionID) { [weak self] result, error in
            guard let self else { return }
            let current = self.taskPicker.indexOfSelectedItem
            guard self.desktopTaskList.indices.contains(current),
                  self.desktopTaskList[current].sessionID == task.sessionID else {
                return
            }
            if let error {
                self.taskOutputView.string = "Unable to retrieve output: " + error
                self.copyTaskOutputButton.isEnabled = false
                return
            }
            let output = result?["output"] as? String ?? ""
            let truncated = result?["truncated"] as? Bool ?? false
            let exit = result?["exit_code"]
            let exitLabel = (exit as? Int).map(String.init) ?? "pending"
            self.taskDetailsLabel.stringValue = "Workspace: \(task.workspaceName)\nFolder: \(task.cwd)\nState: \(result?["state"] as? String ?? task.state) · Exit code: \(exitLabel)"
            let display = (truncated ? "[Earlier output truncated]\n" : "")
                + (output.isEmpty ? "(No captured output)" : output)
            if self.taskOutputView.string != display { self.taskOutputView.string = display }
            self.copyTaskOutputButton.isEnabled = !output.isEmpty
        }
    }

    @objc private func revealSelectedTaskFolder() {
        let index = taskPicker.indexOfSelectedItem
        guard desktopTaskList.indices.contains(index) else { return }
        let path = desktopTaskList[index].cwd
        guard FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    @objc private func copySelectedTaskOutput() {
        let content = taskOutputView.string
        guard copyTaskOutputButton.isEnabled, !content.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        showFeedback("Copied selected task output. Check for credentials before sharing.")
    }

    @objc private func cancelSelectedDesktopTask() {
        let index = taskPicker.indexOfSelectedItem
        guard desktopTaskList.indices.contains(index) else { return }
        let task = desktopTaskList[index]
        guard task.active else { return }
        let alert = NSAlert()
        alert.messageText = "Cancel this command session?"
        alert.informativeText = "\(task.workspaceName) — \(task.requestID). This will stop only this task and its child processes."
        alert.addButton(withTitle: "Cancel task")
        alert.addButton(withTitle: "Keep running")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        cancelTaskButton.isEnabled = false
        runtime.cancelDesktopCommand(workspaceID: task.workspaceID, sessionID: task.sessionID) { [weak self] error in
            guard let self else { return }
            if let error { self.showFeedback("Could not cancel session: " + error, isError: true) }
            else { self.showFeedback("Cancellation requested for " + task.requestID) }
            self.refreshDesktopTasks()
        }
    }

    @objc private func toggleAppearance() {
        applyAppearance(!usesDarkAppearance)
        if loadsSavedConfiguration {
            UserDefaults.standard.set(usesDarkAppearance ? "dark" : "light", forKey: Self.appearanceKey)
        }
    }

    private func applyAppearance(_ dark: Bool) {
        usesDarkAppearance = dark
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.window?.appearance = view.appearance
        if loadsSavedConfiguration { NSApp.appearance = view.appearance }
        themeButton.title = dark ? "Light" : "Dark"
        themeButton.image = NSImage(systemSymbolName: dark ? "sun.max" : "moon", accessibilityDescription: nil)
        let action = dark ? "Switch to light appearance" : "Switch to dark appearance"
        themeButton.toolTip = action
        themeButton.setAccessibilityLabel(action)
        refreshAppearanceColors()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.appearance = view.appearance
        if loadsSavedConfiguration && !updateMonitoringStarted {
            updateMonitoringStarted = true
            refreshUpdateMonitoring()
        }
    }

    private func refreshAppearanceColors() {
        // Resolve CGColors inside the selected appearance, not the system appearance.
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            shareConnectionSection.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        }
        view.needsDisplay = true
    }

    private func updateOverviewConnection() {
        overviewProviderLabel.stringValue = selectedProvider == .cloudflare ? "Cloudflare Tunnel" : "OpenAI Secure MCP Tunnel"
        let port = portField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        overviewLocalLabel.stringValue = "Local MCP server · port \(port.isEmpty ? "8008" : port)"
    }

    private func configure(_ field: NSTextField, placeholder: String) {
        field.placeholderString = placeholder
        field.controlSize = .regular
        field.isEditable = true
        field.isSelectable = true
        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = .systemFont(ofSize: 13)
        field.setAccessibilityLabel(placeholder)
        (field as? NSSecureTextField)?.usesSingleLineMode = true
    }

    private func loadConfiguration() {
        let defaults = UserDefaults.standard
        tunnelIDField.stringValue = defaults.string(forKey: ConfigKey.tunnelID) ?? ""
        apiKeyField.stringValue = ""
        updateAPIKeyPlaceholder()
        cloudflareHostnameField.stringValue = defaults.string(forKey: ConfigKey.cloudflareHostname) ?? ""
        allowCloudflareURLSecretCheckbox.state = defaults.bool(forKey: ConfigKey.allowCloudflareURLSecret) ? .on : .off
        cloudflareTunnelNameField.stringValue = ""
        cloudflareTokenField.stringValue = ""
        updateCloudflareCredentialStatus()
        // A saved tunnel name isn't secret, so show it; a saved token stays hidden.
        let savedTunnel = (try? storage.readCloudflareToken()) ?? ""
        let savedTunnelIsName = LocalMCPRuntime.isCloudflareTunnelName(savedTunnel)
        if savedTunnelIsName {
            cloudflareTunnelNameField.stringValue = savedTunnel
        }
        let savedProvider = TunnelProvider(rawValue: defaults.string(forKey: ConfigKey.provider) ?? "") ?? .openAI
        let usesToken = defaults.string(forKey: ConfigKey.cloudflareTunnelSource).map { $0 == "token" }
            ?? (!savedTunnel.isEmpty && !savedTunnelIsName)
        providerPopup.selectItem(at: savedProvider == .openAI ? 0 : (usesToken ? 2 : 1))
        applyProviderSelection()
        profileField.stringValue = defaults.string(forKey: ConfigKey.profile) ?? "chat-to-computer-mcp"
        portField.stringValue = defaults.string(forKey: ConfigKey.port) ?? "8008"
        directoryField.stringValue = defaults.string(forKey: ConfigKey.allowedDirectory) ?? defaultDirectory()
        defaultWorkspacePermissions = defaults.data(forKey: ConfigKey.defaultWorkspacePermissions)
            .flatMap { try? JSONDecoder().decode(WorkspacePermissions.self, from: $0) }
        if let data = defaults.data(forKey: ConfigKey.additionalWorkspaces),
           let decoded = try? JSONDecoder().decode([WorkspaceDefinition].self, from: data) {
            additionalWorkspaces = decoded
        } else {
            additionalWorkspaces = []
        }
        refreshApprovedWorkspaceMenu()
        healthAddressField.stringValue = defaults.string(forKey: ConfigKey.healthAddress) ?? "127.0.0.1:0"
        gitUserNameField.stringValue = defaults.string(forKey: ConfigKey.gitUserName) ?? ""
        gitUserEmailField.stringValue = defaults.string(forKey: ConfigKey.gitUserEmail) ?? ""
        enableCommandsCheckbox.state = defaults.bool(forKey: ConfigKey.enableCommands) ? .on : .off
        persistLongTasksCheckbox.state = defaults.bool(forKey: ConfigKey.persistLongTasks) ? .on : .off
        captureCommandHistoryCheckbox.state = defaults.bool(forKey: ConfigKey.captureCommandHistoryContent) ? .on : .off
        enableGitPushCheckbox.state = defaults.bool(forKey: ConfigKey.enableGitPush) ? .on : .off
        enableCodexHistoryCheckbox.state = defaults.bool(forKey: ConfigKey.enableCodexHistory) ? .on : .off
        let capacity = defaults.integer(forKey: ConfigKey.maxConcurrentCommands)
        commandCapacityMenu.selectItem(withTag: [4, 6, 8, 10, 12, 16].contains(capacity) ? capacity : 8)
        updateWorkspaceSummary()
    }

    private func updateAPIKeyPlaceholder() {
        let hasSavedKey = storage.hasSavedAPIKey
        hasStoredAPIKey = hasSavedKey
        apiKeyField.placeholderString = hasSavedKey
            ? "Saved — leave blank to keep it"
            : "sk-..."
        apiKeyStatusLabel.stringValue = hasSavedKey
            ? "API key is saved in Keychain"
            : "No API key is saved"
        deleteKeyButton.isEnabled = hasSavedKey
    }

    private func updateCloudflareCredentialStatus() {
        let saved = (try? storage.readCloudflareToken()) ?? ""
        hasStoredCloudflareCredential = !saved.isEmpty
        let savedName = LocalMCPRuntime.isCloudflareTunnelName(saved) ? saved : nil
        let hasSavedToken = !saved.isEmpty && savedName == nil
        cloudflareTokenField.placeholderString = hasSavedToken ? "Saved — leave blank to keep it" : "eyJ…"
        if let savedName {
            cloudflareTokenStatusLabel.stringValue = "Tunnel “\(savedName)” is saved"
        } else {
            cloudflareTokenStatusLabel.stringValue = hasSavedToken
                ? "Tunnel token is saved in Keychain"
                : "No tunnel is saved"
        }
        deleteCloudflareTokenButton.title = savedName == nil ? "Delete token" : "Forget tunnel"
        deleteCloudflareTokenButton.isEnabled = !saved.isEmpty
    }

    private var selectedProvider: TunnelProvider {
        providerPopup.indexOfSelectedItem == 0 ? .openAI : .cloudflare
    }

    /// Cloudflare with a dashboard token instead of a tunnel in the logged-in account.
    private var usesCloudflareToken: Bool {
        providerPopup.indexOfSelectedItem == 2
    }

    @objc private func providerChanged() {
        applyProviderSelection()
    }

    func comboBoxSelectionDidChange(_ notification: Notification) {
        // The field's text updates after this callback fires.
        DispatchQueue.main.async { [weak self] in self?.updateCloudflareActionStates() }
    }

    func controlTextDidChange(_ notification: Notification) {
        let source = notification.object as? NSTextField
        if source === cloudflareHostnameField {
            updateMCPURLDisplay()
        } else if source === cloudflareTunnelNameField {
            updateCloudflareActionStates()
        } else if source === directoryField {
            updateWorkspaceSummary()
        } else if source === portField {
            updateOverviewConnection()
        }
    }

    private func applyProviderSelection() {
        let cloudflare = selectedProvider == .cloudflare
        openAIGroup.isHidden = cloudflare
        openAIKeyRow.isHidden = cloudflare
        cloudflareGroup.isHidden = !cloudflare
        cloudflareKeyRow.isHidden = !cloudflare
        oauthClientSection.isHidden = !cloudflare
        cloudflareNameSection.isHidden = usesCloudflareToken
        cloudflareTokenSection.isHidden = !usesCloudflareToken
        cloudflareAccountActions?.isHidden = usesCloudflareToken
        connectionHelpLabel.stringValue = cloudflare
            ? "Choose a tunnel and hostname to share this workspace."
            : "Enter your Secure MCP Tunnel details. Connect saves changes automatically."
        shareConnectionSection.isHidden = !cloudflare
        if cloudflare {
            updateMCPURLDisplay()
            if loadsSavedConfiguration && !usesCloudflareToken {
                refreshCloudflareTunnels()
            }
        }
        updateConnectionPresentation()
        updateWindowHeight()
    }

    @objc private func toggleCloudflareManagement() {
        cloudflareManagementGroup.isHidden.toggle()
        cloudflareManagementToggle.image = advancedChevron(expanded: !cloudflareManagementGroup.isHidden)
        updateWindowHeight()
    }

    private func updateConnectionPresentation() {
        let active = !configurationIsEditable
        connectionFormView?.isHidden = active
        connectionSaveView?.isHidden = active
        connectionKeyView?.isHidden = active
        connectionDivider?.isHidden = active
        connectionHelpLabel.isHidden = active
        activeConnectionSummary.isHidden = !active
        let provider = selectedProvider == .cloudflare ? "Cloudflare Tunnel" : "Secure MCP Tunnel"
        let detail = selectedProvider == .cloudflare
            ? (usesCloudflareToken ? normalizedCloudflareHostname() : cloudflareTunnelNameField.stringValue)
            : tunnelIDField.stringValue
        activeConnectionSummary.stringValue = "\(provider) · \(detail)\nDisconnect to edit connection settings."
        updateOverviewConnection()
        refreshAppearanceColors()
        view.layoutSubtreeIfNeeded()
    }

    private func normalizedCloudflareHostname() -> String {
        cloudflareHostnameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Cached so typing a hostname does not hit Keychain on every keystroke.
    private func pathSecret() throws -> String {
        if let cachedPathSecret { return cachedPathSecret }
        let secret = try storage.cloudflarePathSecret()
        cachedPathSecret = secret
        return secret
    }

    private func connectionSecret() throws -> String {
        if allowCloudflareURLSecretCheckbox.state == .on { return try pathSecret() }
        if let cachedPairingSecret { return cachedPairingSecret }
        let token = try storage.cloudflarePairingSecret()
        cachedPairingSecret = token
        return token
    }

    @objc private func cloudflareURLSecretChanged() {
        if allowCloudflareURLSecretCheckbox.state == .on {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Use a secret URL for authentication?"
            alert.informativeText = "Anyone with the URL can access the enabled MCP tools. External clients or proxies may log this URL. Use this compatibility mode only if your client cannot send a Bearer token."
            alert.addButton(withTitle: "Use secret URL")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() != .alertFirstButtonReturn { allowCloudflareURLSecretCheckbox.state = .off }
        }
        applyProviderSelection()
    }

    @objc private func copyMCPToken() {
        guard allowCloudflareURLSecretCheckbox.state == .off, let token = try? connectionSecret() else { return }
        copyConnectionValue(token, message: "Login code copied. Paste it only into your ChatToComputerMCP authorization page.")
    }

    private func fullMCPURL() -> String? {
        let hostname = normalizedCloudflareHostname()
        guard LocalMCPRuntime.isValidPublicHostname(hostname) else { return nil }
        if allowCloudflareURLSecretCheckbox.state == .off { return "https://\(hostname)/mcp" }
        guard let secret = try? pathSecret() else { return nil }
        return "https://\(hostname)/mcp/\(secret)"
    }

    private func updateMCPURLDisplay() {
        let hostname = normalizedCloudflareHostname()
        let valid = LocalMCPRuntime.isValidPublicHostname(hostname)
        // Show the URL with the secret masked; Copy puts the full URL on the pasteboard.
        if valid {
            do {
                let secret = try connectionSecret()
                mcpURLField.stringValue = allowCloudflareURLSecretCheckbox.state == .on
                    ? "https://\(hostname)/mcp/\(secret.prefix(4))••••••••"
                    : "https://\(hostname)/mcp"
            } catch {
                mcpURLField.stringValue = "Could not read the URL secret: \(error.localizedDescription)"
            }
        } else {
            mcpURLField.stringValue = ""
        }
        let usesURLSecret = allowCloudflareURLSecretCheckbox.state == .on
        shareConnectionHelpLabel.stringValue = usesURLSecret
            ? "Compatibility mode: anyone with this URL can access the enabled tools. Keep it private."
            : "Add this URL in ChatGPT with OAuth. When prompted, paste the login code from this app."
        copyTokenButton.isHidden = usesURLSecret
        copyTokenButton.isEnabled = valid && cachedPairingSecret != nil
        mcpURLWidthConstraint?.constant = Layout.contentWidth - 28
        copyURLButton.isEnabled = valid && (usesURLSecret ? cachedPathSecret != nil : cachedPairingSecret != nil)
        updateCloudflareActionStates()
    }

    @objc private func copyMCPURL() {
        guard let url = fullMCPURL() else {
            showError("Enter a valid public hostname first.")
            return
        }
        copyConnectionValue(url, message: "MCP URL copied. The clipboard clears in 2 minutes.")
    }

    private func copyConnectionValue(_ value: String, message: String) {
        // The concealed marker asks clipboard managers not to record the secret, and the
        // URL is cleared after a while unless something else has been copied since.
        let pasteboard = NSPasteboard.general
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        pasteboard.declareTypes([.string, concealed], owner: nil)
        pasteboard.setString(value, forType: .string)
        pasteboard.setString("", forType: concealed)
        let changeCount = pasteboard.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) {
            if pasteboard.changeCount == changeCount { pasteboard.clearContents() }
        }
        appendLog("Connection value copied to the clipboard; automatic clearing is enabled.\n")
        showFeedback(message)
    }

    private func updateCloudflareActionStates() {
        if configurationIsEditable {
            providerPopup.isEnabled = !cloudflareBusy
            startButton.isEnabled = !cloudflareBusy
            saveConnectionButton.isEnabled = !cloudflareBusy
            resetButton.isEnabled = !cloudflareBusy
        }
        allowCloudflareURLSecretCheckbox.isEnabled = configurationIsEditable && !cloudflareBusy
        cloudflareTunnelNameField.isEnabled = configurationIsEditable && !cloudflareBusy
        cloudflareHostnameField.isEnabled = configurationIsEditable && !cloudflareBusy
        let name = cloudflareTunnelNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostnameValid = LocalMCPRuntime.isValidPublicHostname(normalizedCloudflareHostname())
        let canCreate = cloudflareLoggedIn
            && !cloudflareBusy
            && configurationIsEditable
            && LocalMCPRuntime.isCloudflareTunnelName(name)
            && !knownCloudflareTunnelNames.contains(name)
            && hostnameValid
        cloudflareCreateButton.isEnabled = canCreate
        let loginInProgress = cloudflareLoginCancellation != nil
        cloudflareLoginButton.isEnabled = configurationIsEditable && (!cloudflareBusy || loginInProgress)
        cloudflareRefreshButton.isEnabled = configurationIsEditable && !cloudflareBusy
        cloudflareLoginButton.title = loginInProgress
            ? "Cancel login"
            : (cloudflareLoggedIn ? "Switch account…" : "Log in to Cloudflare…")
        cloudflareDeleteButton.isEnabled = cloudflareLoggedIn
            && !cloudflareBusy
            && configurationIsEditable
            && knownCloudflareTunnelNames.contains(name)
        // A running server keeps accepting the secret it started with, so rotating
        // while connected would leave the old URL live.
        regenerateURLButton.isEnabled = hostnameValid && configurationIsEditable && !cloudflareBusy
        regenerateURLButton.toolTip = configurationIsEditable
            ? (allowCloudflareURLSecretCheckbox.state == .on ? "Reset the secret URL. The previous URL stops working." : "Reset the login code and revoke all OAuth sessions for this hostname.")
            : "Disconnect before resetting the connection credential."
    }

    @objc private func refreshCloudflareTunnelsAction() {
        refreshCloudflareTunnels()
    }

    private func refreshCloudflareTunnels() {
        // Another cloudflared operation is running; its completion refreshes the list.
        guard !cloudflareBusy else { return }
        cloudflareLoggedIn = CloudflareCLI.isLoggedIn()
        guard cloudflareLoggedIn else {
            knownCloudflareTunnelNames = []
            cloudflareTunnelNameField.removeAllItems()
            cloudflareCLIStatusLabel.stringValue = "Not logged in to Cloudflare. Log in to list or create tunnels."
            updateCloudflareActionStates()
            return
        }
        cloudflareBusy = true
        cloudflareCLIStatusLabel.stringValue = "Loading tunnels…"
        updateCloudflareActionStates()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try CloudflareCLI.listTunnels() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudflareBusy = false
                switch result {
                case let .success(tunnels):
                    self.knownCloudflareTunnelNames = tunnels.map(\.name)
                    let selectedName = self.cloudflareTunnelNameField.stringValue
                    self.cloudflareTunnelNameField.removeAllItems()
                    self.cloudflareTunnelNameField.addItems(withObjectValues: self.knownCloudflareTunnelNames)
                    self.cloudflareTunnelNameField.stringValue = selectedName
                    let missingCredentials = tunnels.filter { CloudflareCLI.localCredentialsPath(for: $0) == nil }.count
                    self.cloudflareCLIStatusLabel.stringValue = tunnels.isEmpty
                        ? "Logged in · no tunnels yet. Type a name and click Create."
                        : "Logged in · \(tunnels.count) tunnels · \(missingCredentials) without local credentials"
                    self.cloudflareCLIStatusLabel.toolTip = "Tunnels without local credentials require the dashboard token provider. Connect checks credentials before starting."
                case let .failure(error):
                    self.cloudflareCLIStatusLabel.stringValue = error.localizedDescription
                }
                self.updateCloudflareActionStates()
            }
        }
    }

    @objc private func cloudflareLogin() {
        if let cloudflareLoginCancellation {
            cloudflareLoginCancellation.cancel()
            cloudflareCLIStatusLabel.stringValue = "Cancelling login…"
            return
        }
        let switching = cloudflareLoggedIn
        if switching {
            let alert = NSAlert()
            alert.messageText = "Log in to a different Cloudflare account?"
            alert.informativeText = "cloudflared keeps one login certificate. ChatToComputerMCP renames the current one to a .bak file before opening the browser, and puts it back if the new login does not finish."
            alert.addButton(withTitle: "Continue")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        let cancellation = CancellationFlag()
        cloudflareLoginCancellation = cancellation
        cloudflareBusy = true
        updateCloudflareActionStates()
        cloudflareCLIStatusLabel.stringValue = "Waiting for you to authorize in the browser…"
        appendLog("Opening Cloudflare login in your browser…\n")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result {
                try CloudflareCLI.login(replacingExisting: switching, shouldCancel: { cancellation.isCancelled })
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudflareBusy = false
                self.cloudflareLoginCancellation = nil
                switch result {
                case let .success(backup):
                    self.appendLog("Cloudflare login completed.\n")
                    if let backup {
                        self.appendLog("The previous login certificate was kept at \(backup). Delete it if you no longer need that account.\n")
                    }
                case let .failure(error) where CloudflareCLI.isCancellation(error):
                    self.appendLog("Cloudflare login cancelled.\n")
                case let .failure(error):
                    self.showError(error.localizedDescription)
                }
                self.refreshCloudflareTunnels()
            }
        }
    }

    @objc private func createCloudflareTunnel() {
        let name = cloudflareTunnelNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostname = normalizedCloudflareHostname()
        let alert = NSAlert()
        alert.messageText = "Create Cloudflare tunnel “\(name)”?"
        alert.informativeText = "This creates a tunnel named \(name) in your Cloudflare account and adds a DNS CNAME record for \(hostname) pointing to it."
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        cloudflareBusy = true
        updateCloudflareActionStates()
        cloudflareCLIStatusLabel.stringValue = "Creating tunnel…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var created = false
            let result = Result<Void, Error> {
                try CloudflareCLI.createTunnel(name: name)
                created = true
                try CloudflareCLI.routeDNS(tunnel: name, hostname: hostname)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudflareBusy = false
                switch result {
                case .success:
                    self.appendLog("Created Cloudflare tunnel \(name) and routed \(hostname) to it.\n")
                case let .failure(error):
                    let prefix = created ? "Tunnel \(name) was created, but routing DNS failed: " : ""
                    self.showError(prefix + error.localizedDescription)
                }
                self.refreshCloudflareTunnels()
            }
        }
    }

    @objc private func deleteCloudflareTunnel() {
        let name = cloudflareTunnelNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isRuntimeIdle else {
            showError("Disconnect before deleting a tunnel.")
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete Cloudflare tunnel “\(name)”?"
        alert.informativeText = "The tunnel is permanently deleted from your Cloudflare account, along with its local credentials file. Hostnames routed to it stop working. DNS records are not removed — delete them in the Cloudflare dashboard (DNS) if you no longer need them."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        cloudflareBusy = true
        updateCloudflareActionStates()
        cloudflareCLIStatusLabel.stringValue = "Deleting tunnel…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try CloudflareCLI.deleteTunnel(name: name) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.cloudflareBusy = false
                switch result {
                case .success:
                    self.appendLog("Deleted Cloudflare tunnel \(name). Remove its DNS record in the Cloudflare dashboard if no longer needed.\n")
                    // Forget the saved reference if it pointed at the deleted tunnel.
                    if let saved = try? self.storage.readCloudflareToken(), saved == name {
                        try? self.storage.deleteCloudflareToken()
                        self.updateCloudflareCredentialStatus()
                    }
                    self.cloudflareTunnelNameField.stringValue = ""
                case let .failure(error):
                    self.showError(error.localizedDescription)
                }
                self.refreshCloudflareTunnels()
            }
        }
    }

    @objc private func regenerateMCPURL() {
        guard isRuntimeIdle else {
            showError("Disconnect before resetting the connection credential.")
            return
        }
        let alert = NSAlert()
        let usesURLSecret = allowCloudflareURLSecretCheckbox.state == .on
        alert.messageText = usesURLSecret ? "Regenerate the MCP URL secret?" : "Reset the OAuth login code and sessions?"
        alert.informativeText = usesURLSecret
            ? "The current URL stops working. Update your client with the new URL."
            : "All OAuth sessions for this hostname will be revoked. Use the new login code to reconnect your client."
        alert.addButton(withTitle: "Regenerate")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            if usesURLSecret { cachedPathSecret = try storage.regenerateCloudflarePathSecret() }
            else {
                cachedPairingSecret = try storage.regenerateCloudflarePairingSecret()
            }
            updateMCPURLDisplay()
            appendLog("Connection credential reset. Reconnect your client.\n")
        } catch {
            showError(error.localizedDescription)
        }
    }

    /// With Cloudflare the MCP URL is public, so shell access is one leaked URL away from remote code execution.
    private func confirmPublicShellCommands() -> Bool {
        let defaults = UserDefaults.standard
        guard selectedProvider == .cloudflare,
              enableCommandsCheckbox.state == .on,
              !defaults.bool(forKey: ConfigKey.publicShellCommandsAcknowledged) else {
            return true
        }
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Allow shell commands on a public URL?"
        alert.informativeText = "With Cloudflare Tunnel, anyone who has the MCP credential can run commands as your macOS user, not just read the shared directory. Keep the URL private, or turn off “Allow shell commands” in Workspace."
        alert.addButton(withTitle: "Connect anyway")
        alert.addButton(withTitle: "Cancel")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don’t ask again"
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        if alert.suppressionButton?.state == .on {
            defaults.set(true, forKey: ConfigKey.publicShellCommandsAcknowledged)
        }
        return true
    }

    private func defaultDirectory() -> String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/ChatToComputerMCP", isDirectory: true).path
    }

    private func saveConnectionConfiguration() {
        let defaults = UserDefaults.standard
        defaults.set(tunnelIDField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.tunnelID)
        defaults.set(selectedProvider.rawValue, forKey: ConfigKey.provider)
        defaults.set(normalizedCloudflareHostname(), forKey: ConfigKey.cloudflareHostname)
        defaults.set(allowCloudflareURLSecretCheckbox.state == .on, forKey: ConfigKey.allowCloudflareURLSecret)
        defaults.set(usesCloudflareToken ? "token" : "name", forKey: ConfigKey.cloudflareTunnelSource)
    }

    private func persistTypedSecrets() throws {
        let typedKey = apiKeyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typedKey.isEmpty {
            try storage.saveAPIKey(typedKey)
            apiKeyField.stringValue = ""
            updateAPIKeyPlaceholder()
        }
        // Only the visible Cloudflare field is saved; it replaces whichever tunnel was saved before.
        guard selectedProvider == .cloudflare else { return }
        let field: NSTextField = usesCloudflareToken ? cloudflareTokenField : cloudflareTunnelNameField
        let typed = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        try storage.saveCloudflareToken(typed)
        if usesCloudflareToken {
            cloudflareTokenField.stringValue = ""
        }
        updateCloudflareCredentialStatus()
    }

    private func saveSettingsConfiguration() {
        let defaults = UserDefaults.standard
        defaults.set(profileField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.profile)
        defaults.set(portField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.port)
        defaults.set(directoryField.stringValue, forKey: ConfigKey.allowedDirectory)
        defaults.set(commandCapacityMenu.selectedTag(), forKey: ConfigKey.maxConcurrentCommands)
        if let permissions = defaultWorkspacePermissions, let data = try? JSONEncoder().encode(permissions) {
            defaults.set(data, forKey: ConfigKey.defaultWorkspacePermissions)
        } else { defaults.removeObject(forKey: ConfigKey.defaultWorkspacePermissions) }
        if let encoded = try? JSONEncoder().encode(additionalWorkspaces) {
            defaults.set(encoded, forKey: ConfigKey.additionalWorkspaces)
        }
        defaults.set(healthAddressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.healthAddress)
        defaults.set(gitUserNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.gitUserName)
        defaults.set(gitUserEmailField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ConfigKey.gitUserEmail)
        defaults.set(enableCommandsCheckbox.state == .on, forKey: ConfigKey.enableCommands)
        defaults.set(persistLongTasksCheckbox.state == .on, forKey: ConfigKey.persistLongTasks)
        defaults.set(captureCommandHistoryCheckbox.state == .on, forKey: ConfigKey.captureCommandHistoryContent)
        defaults.set(enableGitPushCheckbox.state == .on, forKey: ConfigKey.enableGitPush)
        defaults.set(enableCodexHistoryCheckbox.state == .on, forKey: ConfigKey.enableCodexHistory)
    }

    private func saveAllConfiguration() {
        saveConnectionConfiguration()
        saveSettingsConfiguration()
    }

    @objc private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose directory"
        if panel.runModal() == .OK, let url = panel.url {
            directoryField.stringValue = url.path
            updateWorkspaceSummary()
        }
    }

    @objc private func startTunnel() {
        switch runtime.state {
        case .running, .starting:
            // An explicit Disconnect must not be undone by automatic recovery.
            automaticConnectionEnabled = false
            reconnectTask?.cancel()
            runtime.stop()
            return
        case .stopping:
            return
        case .stopped, .failed:
            break
        }

        guard !cloudflareBusy else {
            showFeedback("Finish the Cloudflare account operation before connecting.", isError: true)
            return
        }
        guard validateConnectionConfiguration(requireAPIKey: true),
              validateSettingsConfiguration(),
              confirmPublicShellCommands() else {
            return
        }

        do {
            automaticConnectionEnabled = true
            try persistTypedSecrets()
            let provider = selectedProvider
            let apiKey = provider == .openAI ? try storage.readAPIKey() : ""
            let cloudflareToken = provider == .cloudflare ? try storage.readCloudflareToken() : ""
            let cloudflareSecret = provider == .cloudflare ? try connectionSecret() : ""
            saveAllConfiguration()
            updateWorkspaceSummary()
            showFeedback("")
            updateMCPURLDisplay()
            guard let port = UInt16(portField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                showError("The MCP port is invalid.")
                return
            }

            let hostname = normalizedCloudflareHostname()
            let usesOAuth = provider == .cloudflare && allowCloudflareURLSecretCheckbox.state == .off
            let oauthState = usesOAuth ? try storage.readCloudflareOAuthState(hostname: hostname) : nil
            let saveOAuthState: ((Data) throws -> Void)? = usesOAuth ? { [storage] data in
                try storage.saveCloudflareOAuthState(data, hostname: hostname)
            } : nil
            runtime.start(LocalMCPConfiguration(
                provider: provider,
                tunnelID: tunnelIDField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                apiKey: apiKey,
                cloudflareToken: cloudflareToken,
                cloudflareHostname: normalizedCloudflareHostname(),
                cloudflarePathSecret: cloudflareSecret,
                allowCloudflareURLSecret: allowCloudflareURLSecretCheckbox.state == .on,
                cloudflareOAuthState: oauthState,
                saveCloudflareOAuthState: saveOAuthState,
                profile: profileField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                port: port,
                allowedDirectory: directoryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                additionalWorkspaces: additionalWorkspaces,
                maxConcurrentCommands: commandCapacityMenu.selectedTag(),
                healthAddress: healthAddressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                gitUserName: gitUserNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                gitUserEmail: gitUserEmailField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                enableCommands: enableCommandsCheckbox.state == .on,
                enableGitPush: enableGitPushCheckbox.state == .on,
                enableCodexHistory: enableCodexHistoryCheckbox.state == .on,
                captureCommandHistoryContent: captureCommandHistoryCheckbox.state == .on,
                persistLongTasks: persistLongTasksCheckbox.state == .on,
                defaultWorkspacePermissions: defaultWorkspacePermissions
            ))
        } catch {
            showError(error.localizedDescription)
        }
    }

    @objc private func saveConnectionOnly() {
        guard validateConnectionConfiguration(requireAPIKey: true) else {
            return
        }

        saveConnectionButton.setLoading(true)
        do {
            try persistTypedSecrets()
            saveConnectionConfiguration()
            updateMCPURLDisplay()
            appendLog("Connection settings saved.\n")
            if runtime.state != .stopped {
                appendLog("Changes will take effect the next time the tunnel starts.\n")
            }
            finishLoading(saveConnectionButton)
        } catch {
            saveConnectionButton.setLoading(false)
            showError(error.localizedDescription)
        }
    }

    @objc private func saveSettingsOnly() {
        guard validateSettingsConfiguration() else {
            return
        }

        let button: LoadingButton
        switch tabs.selectedTabViewItem?.identifier as? String {
        case "security": button = saveSecurityButton
        case "preferences": button = savePreferencesButton
        default: button = saveSettingsButton
        }
        button.setLoading(true)
        saveSettingsConfiguration()
        appendLog("Settings saved.\n")
        if runtime.state != .stopped {
            appendLog("Changes will take effect the next time the tunnel starts.\n")
        }
        finishLoading(button)
    }

    private func finishLoading(_ button: LoadingButton) {
        showFeedback("Changes saved. Connect uses the latest settings.")
        let originalTitle = button.title
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self, weak button] in
            guard let self, self.configurationIsEditable else { return }
            button?.setLoading(false)
            button?.title = "Saved"
            button?.isEnabled = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self, weak button] in
                button?.title = originalTitle
                button?.isEnabled = self?.configurationIsEditable == true
            }
        }
    }

    private func validateConnectionConfiguration(requireAPIKey: Bool) -> Bool {
        if selectedProvider == .cloudflare {
            let saved = (try? storage.readCloudflareToken()) ?? ""
            if usesCloudflareToken {
                let typedToken = cloudflareTokenField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typedToken.isEmpty, LocalMCPRuntime.isCloudflareTunnelName(typedToken) {
                    showError("That looks like a tunnel name, not a token. To use a named tunnel, set Provider to “Cloudflare Tunnel (log in with cloudflared)”.")
                    return false
                }
                if requireAPIKey && typedToken.isEmpty && (saved.isEmpty || LocalMCPRuntime.isCloudflareTunnelName(saved)) {
                    showError("Paste the tunnel token from Cloudflare Zero Trust (Networks → Tunnels) in the Connection tab.")
                    return false
                }
            } else {
                let typedName = cloudflareTunnelNameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typedName.isEmpty, !LocalMCPRuntime.isCloudflareTunnelName(typedName) {
                    showError("Tunnel names start with a letter or number and use only letters, numbers, '.', '_' or '-'. To use a token, set Provider to “Cloudflare Tunnel (dashboard token)”.")
                    return false
                }
                if requireAPIKey && typedName.isEmpty && !LocalMCPRuntime.isCloudflareTunnelName(saved) {
                    showError("Pick or create a tunnel in the Connection tab.")
                    return false
                }
            }
            guard LocalMCPRuntime.isValidPublicHostname(normalizedCloudflareHostname()) else {
                showError("Enter the public hostname routed to the tunnel, such as mcp.example.com (no scheme, port or path).")
                return false
            }
            return true
        }
        let tunnelID = tunnelIDField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedKey = apiKeyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tunnelID.isEmpty else {
            showError("Enter a Tunnel ID in the Connection tab.")
            return false
        }
        guard LocalMCPRuntime.isValidTunnelID(tunnelID) else {
            showError("Tunnel ID must match tunnel_<32 lowercase letters or digits>.")
            return false
        }
        if requireAPIKey && typedKey.isEmpty && !storage.hasSavedAPIKey {
            showError("Enter a Runtime API key in the Connection tab.")
            return false
        }
        return true
    }

    private func validateSettingsConfiguration() -> Bool {
        let profile = profileField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = portField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let directory = directoryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !directory.isEmpty else {
            tabs.selectTabViewItem(withIdentifier: "settings")
            showError("Choose a default workspace directory.")
            return false
        }
        do {
            try validateApprovedWorkspacePaths()
        } catch {
            tabs.selectTabViewItem(withIdentifier: "settings")
            showError(error.localizedDescription)
            return false
        }
        guard !profile.isEmpty else {
            tabs.selectTabViewItem(withIdentifier: "preferences")
            setAdvancedSettingsExpanded(true)
            showError("Profile cannot be empty.")
            return false
        }
        guard LocalMCPRuntime.isValidProfileName(profile) else {
            tabs.selectTabViewItem(withIdentifier: "preferences")
            setAdvancedSettingsExpanded(true)
            showError("Profile must start with a letter or number and contain only letters, numbers, '.', '_' or '-' (maximum 128 characters).")
            return false
        }
        guard let portNumber = UInt16(port), portNumber > 0 else {
            tabs.selectTabViewItem(withIdentifier: "preferences")
            setAdvancedSettingsExpanded(true)
            showError("MCP port must be between 1 and 65535.")
            return false
        }
        let healthAddress = healthAddressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LocalMCPRuntime.normalizedHealthAddress(healthAddress) != nil else {
            tabs.selectTabViewItem(withIdentifier: "preferences")
            setAdvancedSettingsExpanded(true)
            showError("Health listener must use localhost, 127.0.0.1, or [::1] with a port from 0 to 65535.")
            return false
        }
        return true
    }

    func showSettingsTab() {
        tabs.selectTabViewItem(withIdentifier: "preferences")
    }

    func shutdownForTermination() {
        cloudflareLoginCancellation?.cancel()
        runtime.shutdownImmediately()
    }

    @objc private func deleteSavedKey() {
        do {
            if selectedProvider == .cloudflare {
                try storage.deleteCloudflareToken()
                cloudflareTunnelNameField.stringValue = ""
                cloudflareTokenField.stringValue = ""
                updateCloudflareCredentialStatus()
                updateCloudflareActionStates()
            } else {
                try storage.deleteAPIKey()
                apiKeyField.stringValue = ""
                updateAPIKeyPlaceholder()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    @objc private func resetAllSettings() {
        guard isRuntimeIdle && !cloudflareBusy else {
            showError("Disconnect and finish any Cloudflare account operation before resetting settings.")
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Reset all ChatToComputerMCP settings?"
        alert.informativeText = "This deletes saved settings, API keys, Cloudflare credentials, login codes and OAuth sessions from Keychain, and generated tunnel profiles. Existing clients must reconnect. Your Cloudflare tunnel itself is not touched."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        do {
            try storage.deleteAllSecrets()
            cachedPathSecret = nil
            cachedPairingSecret = nil
            let defaults = UserDefaults.standard
            ConfigKey.all.forEach { defaults.removeObject(forKey: $0) }
            if let profiles = LocalMCPRuntime.defaultTunnelProfilesDirectory(),
               FileManager.default.fileExists(atPath: profiles.path) {
                try FileManager.default.removeItem(at: profiles)
            }
            loadConfiguration()
            appendLog("All settings were reset.\n")
        } catch {
            showError(error.localizedDescription)
        }
    }

    private var isFailedRuntimeState: Bool {
        if case .failed = runtime.state { return true }
        return false
    }

    private var isRuntimeIdle: Bool {
        runtime.state == .stopped || isFailedRuntimeState
    }

    @objc private func toggleAdvancedSettings() {
        setAdvancedSettingsExpanded(advancedSettingsGroup.isHidden)
    }

    private func setAdvancedSettingsExpanded(_ expanded: Bool) {
        advancedSettingsGroup.isHidden = !expanded
        advancedToggleButton.image = advancedChevron(expanded: expanded)
        updateWindowHeight()
    }

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        if let item = tabViewItem, let index = tabView.tabViewItems.firstIndex(of: item) {
            navigation.selectedSegment = index
            for button in sidebarButtons { button.state = button.tag == index ? .on : .off }
        }
        if tabViewItem?.identifier as? String == "tasks" {
            if taskRefreshTimer == nil {
                taskRefreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    guard let self, self.view.window?.isVisible == true else { return }
                    self.refreshDesktopTasks()
                }
            }
            refreshDesktopTasks()
        } else {
            taskRefreshTimer?.invalidate()
            taskRefreshTimer = nil
        }
        updateWindowHeight()
    }

    var preferredContentHeight: CGFloat {
        let screenHeight = (view.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 1000
        return min(desiredContentHeight, max(360, screenHeight - 80))
    }

    private var desiredContentHeight: CGFloat {
        switch tabs.selectedTabViewItem?.identifier as? String {
        case "overview":
            return 600
        case "config":
            let minimum: CGFloat = !configurationIsEditable ? (selectedProvider == .cloudflare ? 500 : 360)
                : (selectedProvider == .openAI ? Layout.openAIConnectionWindowHeight : 640)
            guard let content = connectionContent else { return minimum }
            let contentHeight = ceil(content.fittingSize.height) + 24
            // Measure the space outside the viewport, including the header, tab strip,
            // feedback and fixed footer. Before attachment, reserve that same chrome.
            let viewportHeight = connectionScrollView?.contentView.bounds.height ?? 0
            let chrome = viewportHeight > 0 && view.bounds.height > viewportHeight
                ? view.bounds.height - viewportHeight : 244
            return max(minimum, ceil(contentHeight + chrome))
        case "settings", "security":
            return Layout.collapsedWindowHeight
        case "preferences":
            return advancedSettingsGroup.isHidden ? 650 : Layout.expandedWindowHeight
        default:
            return 600
        }
    }

    private func updateWindowHeight() {
        guard let window = view.window, !window.styleMask.contains(.resizable) else { return }

        let targetContentHeight = preferredContentHeight
        var contentRect = window.contentRect(forFrameRect: window.frame)
        guard abs(contentRect.height - targetContentHeight) > 0.5 else { return }

        let topEdge = window.frame.maxY
        contentRect.size.height = targetContentHeight
        var targetFrame = window.frameRect(forContentRect: contentRect)
        targetFrame.origin.x = window.frame.origin.x
        targetFrame.origin.y = topEdge - targetFrame.height
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            targetFrame.origin.y = max(visible.minY, min(targetFrame.origin.y, visible.maxY - targetFrame.height))
            targetFrame.origin.x = max(visible.minX, min(targetFrame.origin.x, visible.maxX - targetFrame.width))
        }
        window.setFrame(targetFrame, display: true, animate: true)
    }

    private func advancedChevron(expanded: Bool) -> NSImage? {
        NSImage(
            systemSymbolName: expanded ? "chevron.down" : "chevron.right",
            accessibilityDescription: expanded ? "Collapse advanced options" : "Expand advanced options"
        )
    }

    private func configureRuntime() {
        runtime.onLog = { [weak self] text in
            DispatchQueue.main.async {
                self?.appendLog(text)
            }
        }
        runtime.onCloudHealthChange = { [weak self] health in
            self?.updateCloudHealth(health)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(handleSystemWake(_:)),
            name: NSWorkspace.didWakeNotification, object: nil)
        runtime.onStateChange = { [weak self] state in
            guard let self else { return }
            if state == .starting {
                self.cloudHealth = .awaitingPoll
                self.cloudStalledSince = nil
            }
            self.updateRunButton(state: state)
            self.updateCloudflareActionStates()
            switch state {
            case .running:
                if self.selectedProvider == .cloudflare {
                    self.reconnectDelay = 3
                }
                self.reconnectTask?.cancel()
            case .failed(let message):
                self.showFeedback(message, isError: true)
                self.scheduleAutomaticReconnect()
            case .stopped:
                self.scheduleAutomaticReconnect()
            case .starting, .stopping:
                break
            }
        }
    }

    private func updateRunButton(state: LocalMCPRuntimeState) {
        switch state {
        case .stopped, .failed:
            startButton.title = "Connect"
            startButton.bezelColor = Layout.actionColor
            startButton.isEnabled = true
        case .starting:
            startButton.title = "Cancel connection"
            startButton.bezelColor = Layout.actionColor
            startButton.isEnabled = true
        case .running:
            startButton.title = "Disconnect"
            startButton.bezelColor = Layout.actionColor
            startButton.isEnabled = true
        case .stopping:
            startButton.title = "Disconnecting…"
            startButton.bezelColor = Layout.actionColor
            startButton.isEnabled = false
        }
        switch state {
        case .stopped:
            connectionStatusLabel.stringValue = "Disconnected"
            connectionStatusLabel.textColor = .secondaryLabelColor
        case .starting:
            connectionStatusLabel.stringValue = "Connecting…"
            connectionStatusLabel.textColor = .secondaryLabelColor
        case .running:
            if selectedProvider == .openAI {
                switch cloudHealth {
                case .awaitingPoll:
                    connectionStatusLabel.stringValue = "Connecting to OpenAI…"
                    connectionStatusLabel.textColor = .secondaryLabelColor
                case .connected:
                    connectionStatusLabel.stringValue = "Connected"
                    connectionStatusLabel.textColor = .systemGreen
                case .stalled:
                    connectionStatusLabel.stringValue = "Reconnecting…"
                    connectionStatusLabel.textColor = .systemOrange
                }
            } else {
                connectionStatusLabel.stringValue = "Connected"
                connectionStatusLabel.textColor = .systemGreen
            }
        case .stopping:
            connectionStatusLabel.stringValue = "Disconnecting…"
            connectionStatusLabel.textColor = .secondaryLabelColor
        case .failed:
            connectionStatusLabel.stringValue = "Connection failed"
            connectionStatusLabel.textColor = .systemRed
        }
        startButton.contentTintColor = .white
        // AppKit's tinted bezel does not consistently apply contentTintColor to text.
        let buttonTitle = NSMutableParagraphStyle()
        buttonTitle.alignment = .center
        startButton.attributedTitle = NSAttributedString(string: startButton.title, attributes: [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .paragraphStyle: buttonTitle,
        ])
        updateInteractionState(state)
    }

    private func updateInteractionState(_ state: LocalMCPRuntimeState) {
        switch state {
        case .stopped, .failed: configurationIsEditable = true
        default: configurationIsEditable = false
        }
        for field in [tunnelIDField, apiKeyField, cloudflareTunnelNameField, cloudflareTokenField,
                      cloudflareHostnameField, profileField, portField, directoryField,
                      healthAddressField, gitUserNameField, gitUserEmailField] {
            field.isEnabled = configurationIsEditable
        }
        allowCloudflareURLSecretCheckbox.isEnabled = configurationIsEditable && !cloudflareBusy
        providerPopup.isEnabled = configurationIsEditable && !cloudflareBusy
        chooseDirectoryButton.isEnabled = configurationIsEditable
        commandCapacityMenu.isEnabled = configurationIsEditable && enableCommandsCheckbox.state == .on
        refreshWorkspaceActionButtons()
        overviewChangeButton.isEnabled = configurationIsEditable
        enableCommandsCheckbox.isEnabled = configurationIsEditable
        captureCommandHistoryCheckbox.isEnabled = configurationIsEditable
        persistLongTasksCheckbox.isEnabled = configurationIsEditable
        enableGitPushCheckbox.isEnabled = configurationIsEditable
        enableCodexHistoryCheckbox.isEnabled = configurationIsEditable
        saveConnectionButton.setLoading(false)
        saveSettingsButton.setLoading(false)
        saveConnectionButton.isEnabled = configurationIsEditable && !cloudflareBusy
        saveSettingsButton.isEnabled = configurationIsEditable
        for button in [saveSecurityButton, savePreferencesButton] {
            button.setLoading(false); button.isEnabled = configurationIsEditable
        }
        resetButton.isEnabled = configurationIsEditable && !cloudflareBusy
        deleteKeyButton.isEnabled = configurationIsEditable && hasStoredAPIKey
        deleteCloudflareTokenButton.isEnabled = configurationIsEditable && hasStoredCloudflareCredential
        switch state {
        case .starting:
            activityIndicator.startAnimation(nil)
            connectionDetailLabel.stringValue = "Starting the tunnel. You can cancel at any time."
        case .stopping:
            activityIndicator.startAnimation(nil)
            connectionDetailLabel.stringValue = "Stopping the tunnel and local server…"
        case .running:
            activityIndicator.stopAnimation(nil)
            if selectedProvider == .openAI {
                switch cloudHealth {
                case .awaitingPoll:
                    connectionDetailLabel.stringValue = "Local MCP is ready; verifying the OpenAI tunnel."
                case .connected:
                    connectionDetailLabel.stringValue = "Cloud polling verified. Disconnect stops access."
                case .stalled:
                    connectionDetailLabel.stringValue = "Cloud polling stalled. Retrying without interrupting active tasks."
                }
            } else {
                connectionDetailLabel.stringValue = "Your workspace is shared. Disconnect stops access."
            }
        case .failed:
            activityIndicator.stopAnimation(nil)
            connectionDetailLabel.stringValue = "Review the error or open Activity, then retry."
        case .stopped:
            activityIndicator.stopAnimation(nil)
            connectionDetailLabel.stringValue = "Connect saves your settings automatically."
        }
        startButton.toolTip = configurationIsEditable
            ? "Save your settings and connect to the selected workspace"
            : "Stop sharing the current workspace"
        updateCloudflareActionStates()
        updateConnectionPresentation()
        updateWindowHeight()
    }

    private func refreshLoginItemStatus() {
        let settings = ChatToComputerLaunchAgent.settings()
        loginStartCheckbox.state = settings.enabled ? .on : .off
        loginAutoConnectCheckbox.state = settings.autoConnect ? .on : .off
        loginAlwaysCheckbox.state = settings.always ? .on : .off
        loginItemOptionsChanged()
        loginItemStatusLabel.stringValue = settings.enabled
            ? "Configured for next login. " +
                (ChatToComputerLaunchAgent.isLoaded ? "LaunchAgent is currently loaded." : "LaunchAgent is not loaded in this session.")
            : "Not configured. The app will only open when launched manually."
    }

    @objc private func loginItemOptionsChanged() {
        let enabled = loginStartCheckbox.state == .on
        loginAutoConnectCheckbox.isEnabled = enabled
        loginAlwaysCheckbox.isEnabled = enabled
        applyLoginSettingsButton.isEnabled = true
    }

    @objc private func applyLoginItemSettings() {
        let enabled = loginStartCheckbox.state == .on
        if enabled && loginAutoConnectCheckbox.state == .on {
            let confirm = NSAlert()
            confirm.messageText = "Enable automatic tunnel connection at sign-in?"
            confirm.informativeText = "This uses saved credentials after login and should not share a profile with another active FileMCP instance. Do not proceed until that installation is disabled or configured with a separate profile."
            confirm.addButton(withTitle: "Continue")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
        }
        do {
            try ChatToComputerLaunchAgent.setNextLogin(
                enabled: enabled,
                autoConnect: loginAutoConnectCheckbox.state == .on,
                always: loginAlwaysCheckbox.state == .on)
            refreshLoginItemStatus()
            showFeedback(enabled
                ? "Login item saved. It will take effect at your next sign-in. No running app was restarted."
                : "Login item removed for future logins. Existing running processes were not stopped.")
        } catch {
            showError(error.localizedDescription)
            refreshLoginItemStatus()
        }
    }

    @objc private func workspaceOptionsChanged() {
        commandCapacityMenu.isEnabled = configurationIsEditable && enableCommandsCheckbox.state == .on
        updateWorkspaceSummary()
    }

    private func canonicalApprovedPath(_ value: String) -> String {
        let expanded = NSString(string: value).expandingTildeInPath
        return URL(fileURLWithPath: expanded, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func validateApprovedWorkspacePaths() throws {
        guard additionalWorkspaces.count <= 12 else {
            throw NSError(domain: appName, code: 1, userInfo: [
                NSLocalizedDescriptionKey: "At most 12 additional workspaces can be approved."])
        }
        var roots: [String] = []
        var identifiers: Set<String> = []
        for entry in [WorkspaceDefinition(id: "default", name: "Default",
                                         path: directoryField.stringValue)] + additionalWorkspaces {
            let path = canonicalApprovedPath(entry.path)
            var isDirectory: ObjCBool = false
            guard !entry.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !path.isEmpty, FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
                  isDirectory.boolValue,
                  !identifiers.contains(entry.id),
                  entry.id.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) != nil else {
                throw NSError(domain: appName, code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Each workspace needs a unique name, ID and existing folder."])
            }
            guard !roots.contains(where: {
                $0 == path || $0.hasPrefix(path + "/") || path.hasPrefix($0 + "/")
            }) else {
                throw NSError(domain: appName, code: 3, userInfo: [
                    NSLocalizedDescriptionKey: "Workspace roots cannot overlap (including resolved symlinks)."])
            }
            roots.append(path)
            identifiers.insert(entry.id)
        }
    }

    private func refreshApprovedWorkspaceMenu() {
        let selected = workspaceMenu.indexOfSelectedItem
        workspaceMenu.removeAllItems()
        workspaceMenu.addItem(withTitle: "Default — " +
            ((directoryField.stringValue as NSString).lastPathComponent.isEmpty
                ? "Choose folder" : (directoryField.stringValue as NSString).lastPathComponent))
        for entry in additionalWorkspaces {
            workspaceMenu.addItem(withTitle: entry.name)
        }
        workspaceMenu.selectItem(at: min(max(0, selected), additionalWorkspaces.count))
        workspaceCountLabel.stringValue = "\(1 + additionalWorkspaces.count) approved workspace\(additionalWorkspaces.isEmpty ? "" : "s")"
        workspaceSelectionChanged()
    }

    @objc private func workspaceSelectionChanged() {
        let selected = workspaceMenu.indexOfSelectedItem
        let path = selected <= 0 || selected > additionalWorkspaces.count
            ? directoryField.stringValue : additionalWorkspaces[selected - 1].path
        workspaceSelectedPath.stringValue = path
        workspaceSelectedPath.toolTip = path
        let permissions = selected > 0 && additionalWorkspaces.indices.contains(selected - 1)
            ? additionalWorkspaces[selected - 1].permissions : defaultWorkspacePermissions
        workspacePermissionLabel.stringValue = permissions?.summary ?? "Inherits global permissions"
        refreshWorkspaceActionButtons()
    }

    private func refreshWorkspaceActionButtons() {
        let scoped = workspaceMenu.indexOfSelectedItem > 0
        addWorkspaceButton.isEnabled = canEditAdditionalWorkspaces
        removeWorkspaceButton.isEnabled = scoped && canEditAdditionalWorkspaces
        renameWorkspaceButton.isEnabled = scoped && canEditAdditionalWorkspaces
        workspacePermissionButton.isEnabled = scoped ? canEditAdditionalWorkspaces : configurationIsEditable && !workspaceUpdateBusy
        revealWorkspaceButton.isEnabled = !workspaceSelectedPath.stringValue.isEmpty
        copyWorkspaceScopeButton.isEnabled = scoped
    }

    private func applyAdditionalWorkspaceChange(previous: [WorkspaceDefinition], offlineMessage: String) {
        if configurationIsEditable {
            refreshApprovedWorkspaceMenu(); showFeedback(offlineMessage); return
        }
        guard runtime.state == .running, !workspaceUpdateBusy else {
            additionalWorkspaces = previous; refreshApprovedWorkspaceMenu(); return
        }
        if selectedProvider == .cloudflare && allowCloudflareURLSecretCheckbox.state != .on {
            let confirm = NSAlert()
            confirm.messageText = "Apply live workspace authorization changes?"
            confirm.informativeText = "Cloudflare OAuth clients must authorize again. Active operations must be finished first. The tunnel stays running."
            confirm.addButton(withTitle: "Apply and revoke old grants")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else {
                additionalWorkspaces = previous; refreshApprovedWorkspaceMenu(); return
            }
        }
        let next = additionalWorkspaces
        workspaceUpdateBusy = true
        refreshWorkspaceActionButtons()
        runtime.replaceDesktopWorkspaces(next, persist: {
            let encoded = try JSONEncoder().encode(next)
            UserDefaults.standard.set(encoded, forKey: ConfigKey.additionalWorkspaces)
        }, completion: { [weak self] error in
            guard let self else { return }
            self.workspaceUpdateBusy = false
            if let error { self.additionalWorkspaces = previous; self.showError(error) }
            else { self.showFeedback("Workspace approvals applied online."); self.refreshOAuthClientList() }
            self.refreshApprovedWorkspaceMenu()
            self.updateWorkspaceSummary()
        })
    }

    @objc private func addApprovedWorkspaces() {
        guard canEditAdditionalWorkspaces else { return }
        let dialog = NSOpenPanel()
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.allowsMultipleSelection = true
        dialog.prompt = "Add approved workspaces"
        guard dialog.runModal() == .OK else { return }
        let originals = additionalWorkspaces
        for url in dialog.urls {
            let path = canonicalApprovedPath(url.path)
            additionalWorkspaces.append(WorkspaceDefinition(id: UUID().uuidString.lowercased(),
                name: url.lastPathComponent, path: path, permissions: .readOnly))
        }
        do { try validateApprovedWorkspacePaths() }
        catch {
            additionalWorkspaces = originals
            showError(error.localizedDescription)
            return
        }
        refreshApprovedWorkspaceMenu()
        workspaceMenu.selectItem(at: additionalWorkspaces.count)
        workspaceSelectionChanged()
        applyAdditionalWorkspaceChange(previous: originals, offlineMessage: "Workspace added. Save workspace to apply it on the next connection.")
    }

    @objc private func removeApprovedWorkspace() {
        guard canEditAdditionalWorkspaces else { return }
        let selected = workspaceMenu.indexOfSelectedItem - 1
        guard additionalWorkspaces.indices.contains(selected) else { return }
        let entry = additionalWorkspaces[selected]
        let alert = NSAlert()
        alert.messageText = "Remove \(entry.name) from approved workspaces?"
        alert.informativeText = "This revokes approved access, but never deletes files. Online changes require the selected workspace to be idle."
        alert.addButton(withTitle: "Remove access")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let previous = additionalWorkspaces
        additionalWorkspaces.remove(at: selected)
        applyAdditionalWorkspaceChange(previous: previous, offlineMessage: "Removed workspace approval. Save workspace to apply changes.")
    }

    @objc private func renameApprovedWorkspace() {
        guard canEditAdditionalWorkspaces else { return }
        let selected = workspaceMenu.indexOfSelectedItem - 1
        guard additionalWorkspaces.indices.contains(selected) else { return }
        let alert = NSAlert()
        alert.messageText = "Rename workspace"
        alert.informativeText = "Its stable ID and approved folder will remain unchanged."
        let input = NSTextField(string: additionalWorkspaces[selected].name)
        input.frame = NSRect(x: 0, y: 0, width: 300, height: 25)
        alert.accessoryView = input
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 64 else { showError("Name must be 1–64 characters."); return }
        let previous = additionalWorkspaces
        let old = additionalWorkspaces[selected]
        additionalWorkspaces[selected] = WorkspaceDefinition(id: old.id, name: name, path: old.path, permissions: old.permissions)
        applyAdditionalWorkspaceChange(previous: previous, offlineMessage: "Workspace renamed. Save workspace to apply.")
    }

    @objc private func editWorkspacePermissions() {
        let index = workspaceMenu.indexOfSelectedItem - 1
        let scoped = additionalWorkspaces.indices.contains(index)
        guard scoped ? canEditAdditionalWorkspaces : configurationIsEditable && !workspaceUpdateBusy else { return }
        let current = scoped ? additionalWorkspaces[index].permissions : defaultWorkspacePermissions
        let alert = NSAlert()
        alert.messageText = "Workspace permissions"
        alert.informativeText = "Global switches remain upper bounds. Host Shell uses your OS privileges. An optional isolated Linux Shell requires Docker Desktop and a trusted local image ID, disables host Git push and Codex import, and never falls back to host execution."
        let inherit = NSButton(checkboxWithTitle: "Inherit global settings", target: nil, action: nil)
        let write = NSButton(checkboxWithTitle: "Allow file and local Git changes", target: nil, action: nil)
        let shell = NSButton(checkboxWithTitle: "Allow shell (if globally enabled)", target: nil, action: nil)
        let push = NSButton(checkboxWithTitle: "Allow Git push (if globally enabled)", target: nil, action: nil)
        let codex = NSButton(checkboxWithTitle: "Allow Codex import (if globally enabled)", target: nil, action: nil)
        inherit.state = current == nil ? .on : .off
        write.state = (current?.allowWrite ?? true) ? .on : .off
        shell.state = (current?.allowShell ?? true) ? .on : .off
        push.state = (current?.allowGitPush ?? true) ? .on : .off
        codex.state = (current?.allowCodexHistory ?? true) ? .on : .off
        let isolated = NSButton(checkboxWithTitle: "Use isolated Linux Shell (Docker Desktop)", target: nil, action: nil)
        isolated.state = current?.isolatedShellImage == nil ? .off : .on
        let image = NSTextField(string: current?.isolatedShellImage ?? "")
        image.placeholderString = "sha256:<64 lowercase hex characters>"
        let imageLabel = NSTextField(wrappingLabelWithString: "Locally trusted image with /bin/sh and GNU timeout. No automatic download.")
        imageLabel.font = .systemFont(ofSize: 11)
        imageLabel.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [inherit, write, shell, isolated, image, imageLabel, push, codex])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 8
        stack.frame = NSRect(x: 0, y: 0, width: 410, height: 230)
        image.widthAnchor.constraint(equalToConstant: 400).isActive = true
        imageLabel.widthAnchor.constraint(equalToConstant: 400).isActive = true
        alert.accessoryView = stack
        alert.addButton(withTitle: "Apply")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let chosenImage = image.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let useIsolation = isolated.state == .on && shell.state == .on && write.state == .on && inherit.state != .on
        if useIsolation && chosenImage.range(of: "^sha256:[a-f0-9]{64}$", options: .regularExpression) == nil {
            showError("Enter the full immutable local image ID (sha256: plus 64 lowercase hexadecimal characters).")
            return
        }
        let permission: WorkspacePermissions? = inherit.state == .on ? nil :
            write.state != .on ? .readOnly : WorkspacePermissions(allowWrite: true,
                allowShell: shell.state == .on, allowGitPush: !useIsolation && push.state == .on,
                allowCodexHistory: !useIsolation && codex.state == .on, isolatedShellImage: useIsolation ? chosenImage : nil)
        if scoped {
            let previous = additionalWorkspaces
            additionalWorkspaces[index].permissions = permission
            applyAdditionalWorkspaceChange(previous: previous, offlineMessage: "Permissions edited. Save workspace to apply.")
        } else {
            defaultWorkspacePermissions = permission
            workspaceSelectionChanged()
            showFeedback("Default permissions edited. Save workspace to apply on the next connection.")
        }
    }

    @objc private func revealApprovedWorkspace() {
        let path = workspaceSelectedPath.stringValue
        guard !path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    @objc private func copyApprovedWorkspaceScope() {
        let selected = workspaceMenu.indexOfSelectedItem - 1
        guard additionalWorkspaces.indices.contains(selected) else { return }
        let entry = additionalWorkspaces[selected]
        let instruction = "Use list_workspaces to discover the approved scopes. Pass workspace_id=" + entry.id
            + " directly to each tool call to operate in " + entry.name + ", including command output and cancellation."
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(instruction, forType: .string)
        showFeedback("Workspace scope instructions copied.")
    }

    private func updateWorkspaceSummary() {
        refreshApprovedWorkspaceMenu()
        let path = directoryField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = (path as NSString).lastPathComponent
        let access = enableCommandsCheckbox.state == .on ? "Files + shell commands" : "Read & write files"
        let extras = [enableGitPushCheckbox.state == .on ? "Git push" : "", enableCodexHistoryCheckbox.state == .on ? "Codex history" : ""].filter { !$0.isEmpty }
        let permissionSummary = ([access] + extras).joined(separator: " + ")
        workspaceSummaryLabel.stringValue = path.isEmpty ? "Choose a workspace" : (folder.isEmpty ? path : folder)
        workspaceSummaryLabel.toolTip = path.isEmpty ? "Choose a folder in the Workspace tab" : (path + "\n" + permissionSummary)
        workspaceAccessLabel.stringValue = enableCommandsCheckbox.state == .on ? "Shell enabled" : (extras.isEmpty ? "File access" : "Extended access")
        workspaceAccessLabel.textColor = enableCommandsCheckbox.state == .on ? .systemOrange : .secondaryLabelColor
        workspaceAccessLabel.toolTip = permissionSummary
        directoryField.toolTip = path
        overviewDirectoryLabel.stringValue = path.isEmpty ? "Choose a folder in Workspace to get started." : path
        overviewDirectoryLabel.toolTip = path
        overviewPermissionsLabel.stringValue = "Read, edit & delete files. "
            + "Shell \(enableCommandsCheckbox.state == .on ? "on" : "off"). "
            + "Git push \(enableGitPushCheckbox.state == .on ? "on" : "off"). "
            + "Codex history \(enableCodexHistoryCheckbox.state == .on ? "on" : "off")."
        updateOverviewConnection()
    }

    private func showFeedback(_ message: String, isError: Bool = false) {
        feedbackRevision += 1
        let revision = feedbackRevision
        feedbackLabel.stringValue = message
        feedbackLabel.textColor = isError ? .systemRed : .secondaryLabelColor
        feedbackLabel.toolTip = message
        viewLogsButton.isHidden = !isError
        view.layoutSubtreeIfNeeded()
        updateWindowHeight()
        if !isError && !message.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self, self.feedbackRevision == revision else { return }
                self.feedbackLabel.stringValue = ""
                self.view.layoutSubtreeIfNeeded()
                self.updateWindowHeight()
            }
        }
    }

    @objc private func openActivityAudit() {
        let controller = ActivityAuditViewController(profile: profileField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
        let window = NSWindow(contentViewController: controller)
        window.title = "Activity audit — ChatToComputerMCP"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.setContentSize(NSSize(width: 900, height: 520))
        window.contentMinSize = NSSize(width: 650, height: 400)
        window.isReleasedWhenClosed = false
        activityAuditWindow?.close()
        activityAuditWindow = window
        window.center(); window.makeKeyAndOrderFront(nil)
    }

    @objc private func showActivity() { tabs.selectTabViewItem(withIdentifier: "log") }

    @objc private func copyLogs() {
        flushLogBuffer()
        guard !logView.string.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(logView.string, forType: .string)
        showFeedback("Runtime logs copied.")
    }

    // Bound pending output separately from the displayed text. Only new output is
    // appended during normal updates, avoiding a full text layout every 150 ms.
    private func appendLog(_ text: String) {
        guard !text.isEmpty else { return }
        activityEmptyLabel.isHidden = true
        copyLogsButton.isEnabled = true
        logBuffer.append(text)
        trimLog(logBuffer)
        guard !logFlushScheduled else { return }
        logFlushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.flushLogBuffer()
        }
    }

    private func trimLog(_ text: NSMutableString) {
        guard text.length > maxLogCharacters else { return }
        let marker = "[...older log truncated...]\n"
        let overflow = text.length - maxLogCharacters + (marker as NSString).length
        let range = text.rangeOfComposedCharacterSequences(for: NSRange(location: 0, length: overflow))
        text.replaceCharacters(in: range, with: marker)
    }

    private func flushLogBuffer() {
        logFlushScheduled = false
        guard logBuffer.length > 0, let storage = logView.textStorage else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.textColor,
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
        ]
        storage.beginEditing()
        storage.append(NSAttributedString(string: logBuffer as String, attributes: attributes))
        trimLog(storage.mutableString)
        storage.endEditing()
        logBuffer.setString("")
        if followLogsCheckbox.state == .on {
            logView.scrollToEndOfDocument(nil)
        }
    }

    @objc private func followLogsChanged() {
        if followLogsCheckbox.state == .on { logView.scrollToEndOfDocument(nil) }
    }

    @objc private func clearLogs() {
        logBuffer.setString("")
        logView.string = ""
        activityEmptyLabel.isHidden = false
        copyLogsButton.isEnabled = false
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Check your settings"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var controller: MainViewController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = MainViewController()
        self.controller = controller

        _ = controller.view
        let initialHeight = controller.preferredContentHeight
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Layout.windowWidth, height: initialHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = appName
        window.contentViewController = controller
        window.setContentSize(NSSize(width: Layout.windowWidth, height: max(640, initialHeight)))
        window.contentMinSize = NSSize(width: Layout.compactWindowWidth, height: 510)
        window.setFrameAutosaveName("gateway-main-window-v2")
        window.isReleasedWhenClosed = false
        if !window.setFrameUsingName("gateway-main-window-v2") { window.center() }
        self.window = window

        configureMainMenu()
        showMainWindow()
        // Let AppKit complete the first window presentation before any Keychain
        // query or managed auto-connect. Keep the callback on the main thread.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak controller] in
            controller?.finishSetupAfterWindowIsVisible()
        }
    }

    @objc private func showMainWindow() {
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func showSettingsWindow() {
        showMainWindow()
        controller?.showSettingsTab()
    }

    private func configureMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem(title: appName, action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: appName)
        let aboutItem = NSMenuItem(
            title: "About ChatToComputerMCP",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        aboutItem.target = NSApp
        appMenu.addItem(aboutItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())

        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: "Services")
        servicesItem.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(servicesItem)
        appMenu.addItem(.separator())

        let hideItem = NSMenuItem(title: "Hide ChatToComputerMCP", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hideItem.target = NSApp
        appMenu.addItem(hideItem)

        let hideOthersItem = NSMenuItem(
            title: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.target = NSApp
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)

        let showAllItem = NSMenuItem(title: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        showAllItem.target = NSApp
        appMenu.addItem(showAllItem)
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit ChatToComputerMCP", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        let editMenuItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(.separator())
        let frontItem = NSMenuItem(title: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        frontItem.target = NSApp
        windowMenu.addItem(frontItem)
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdownForTermination()
    }
}
