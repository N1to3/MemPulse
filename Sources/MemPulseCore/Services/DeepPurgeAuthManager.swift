import Foundation

public struct DeepPurgeAuthOutcome: Sendable, Equatable {
    public let success: Bool
    public let cancelled: Bool
    public let errorMessage: String?

    public init(success: Bool, cancelled: Bool = false, errorMessage: String? = nil) {
        self.success = success
        self.cancelled = cancelled
        self.errorMessage = errorMessage
    }
}

public enum DeepPurgeAuthManager {
    public static let sudoersFilePath = "/etc/sudoers.d/mempulse-purge"

    public static func currentUsername() -> String {
        NSUserName()
    }

    public static func isSafeUsername(_ username: String) -> Bool {
        guard !username.isEmpty, username.count <= 64 else { return false }
        return username.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return (v >= 0x30 && v <= 0x39) // 0-9
                || (v >= 0x41 && v <= 0x5A) // A-Z
                || (v >= 0x61 && v <= 0x7A) // a-z
                || v == 0x2E // .
                || v == 0x5F // _
                || v == 0x2D // -
        }
    }

    public static func buildSudoersRule(username: String) -> String? {
        guard isSafeUsername(username) else { return nil }
        // Restrict strictly to /usr/sbin/purge with empty argument list ("")
        return "\(username) ALL=(root) NOPASSWD: /usr/sbin/purge \"\"\n"
    }

    public static func isPasswordlessConfigured() -> Bool {
        FileManager.default.fileExists(atPath: sudoersFilePath)
    }

    /// Attempts to run `/usr/sbin/purge` non-interactively via `sudo -n`.
    /// Returns `true` if purge executed cleanly with zero password prompt.
    public static func runPasswordlessPurgeIfAvailable() async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            process.arguments = ["-n", "/usr/sbin/purge"]
            process.standardOutput = Pipe()
            process.standardError = Pipe()

            process.terminationHandler = { proc in
                continuation.resume(returning: proc.terminationStatus == 0)
            }

            do {
                try process.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }

    /// Requests ONE native macOS Touch ID / administrator authorization to write a tightly scoped,
    /// `visudo`-validated rule at `/etc/sudoers.d/mempulse-purge`, and optionally executes `/usr/sbin/purge` immediately.
    public static func enablePasswordlessPurge(
        andRunPurgeNow: Bool,
        language: AppLanguage
    ) async -> DeepPurgeAuthOutcome {
        let username = currentUsername()
        guard let rule = buildSudoersRule(username: username) else {
            return DeepPurgeAuthOutcome(success: false, errorMessage: "Invalid username for sudoers rule.")
        }

        let escapedRuleForSingleQuotes = rule.replacingOccurrences(of: "'", with: "'\\''")
        var shellLines: [String] = [
            "set -e",
            "TMPF=$(/usr/bin/mktemp /tmp/mempulse-purge.XXXXXX)",
            "trap '/bin/rm -f \"$TMPF\"' EXIT",
            "printf '%s' '\(escapedRuleForSingleQuotes)' > \"$TMPF\"",
            "/usr/sbin/visudo -cf \"$TMPF\" >/dev/null",
            "/bin/chmod 0440 \"$TMPF\"",
            "/usr/sbin/chown root:wheel \"$TMPF\"",
            "/bin/mkdir -p /etc/sudoers.d",
            "/bin/mv \"$TMPF\" \(sudoersFilePath)"
        ]
        if andRunPurgeNow {
            shellLines.append("/usr/sbin/purge")
        }

        let shellCommand = shellLines.joined(separator: "; ")
        let prompt = language == .chinese
            ? "MemPulse 需要一次性管理员授权，仅放行系统命令 /usr/sbin/purge，之后深度清理无需再输入密码。"
            : "MemPulse needs a one-time administrator authorization to allow /usr/sbin/purge without future password prompts."

        return await runAdminAppleScript(shellCommand: shellCommand, prompt: prompt)
    }

    /// Revokes passwordless Deep Purge by removing `/etc/sudoers.d/mempulse-purge`.
    public static func disablePasswordlessPurge(language: AppLanguage) async -> DeepPurgeAuthOutcome {
        guard isPasswordlessConfigured() else {
            return DeepPurgeAuthOutcome(success: true)
        }
        let shellCommand = "/bin/rm -f \(sudoersFilePath)"
        let prompt = language == .chinese
            ? "移除 MemPulse 深度清理免密授权规则（/etc/sudoers.d/mempulse-purge）。"
            : "Remove MemPulse passwordless Deep Purge rule (/etc/sudoers.d/mempulse-purge)."

        return await runAdminAppleScript(shellCommand: shellCommand, prompt: prompt)
    }

    /// Runs a one-off privileged `/usr/sbin/purge` without persisting any sudoers rule.
    public static func runOneOffPrivilegedPurge(language: AppLanguage) async -> DeepPurgeAuthOutcome {
        let prompt = language == .chinese
            ? "MemPulse 需要管理员权限以执行系统缓存清理（/usr/sbin/purge）。"
            : "MemPulse needs administrator privileges to flush disk cache (/usr/sbin/purge)."
        return await runAdminAppleScript(shellCommand: "/usr/sbin/purge", prompt: prompt)
    }

    private static func runAdminAppleScript(shellCommand: String, prompt: String) async -> DeepPurgeAuthOutcome {
        func escapeForAppleScriptString(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
             .replacingOccurrences(of: "\n", with: "\\n")
        }

        let script = "do shell script \"\(escapeForAppleScriptString(shellCommand))\" with prompt \"\(escapeForAppleScriptString(prompt))\" with administrator privileges"

        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]

            let errPipe = Pipe()
            process.standardError = errPipe
            process.standardOutput = Pipe()

            process.terminationHandler = { proc in
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: DeepPurgeAuthOutcome(success: true))
                } else if errText.contains("-128") || errText.localizedCaseInsensitiveContains("cancel") {
                    continuation.resume(returning: DeepPurgeAuthOutcome(success: false, cancelled: true))
                } else {
                    continuation.resume(returning: DeepPurgeAuthOutcome(success: false, errorMessage: errText.isEmpty ? "Authorization failed" : errText))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(returning: DeepPurgeAuthOutcome(success: false, errorMessage: error.localizedDescription))
            }
        }
    }
}
