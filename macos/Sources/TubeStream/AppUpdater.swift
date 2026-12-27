import Cocoa
import TubeStreamCore

@MainActor
final class AppUpdater {
    static let shared = AppUpdater()
    private var isChecking = false

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.0"
    }

    private var feedURLString: String {
        (Bundle.main.infoDictionary?["TubeStreamUpdateFeedURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func checkForUpdates(silent: Bool, onToast: ((String) -> Void)? = nil) {
        guard !isChecking else { return }
        let feed = feedURLString
        guard !feed.isEmpty,
              let url = URL(string: feed),
              URLValidator.isTrustedGitHubAPIURL(url) else {
            if !silent {
                let alert = NSAlert()
                alert.messageText = "Auto-Updater Not Configured"
                alert.informativeText = "Configure your GitHub repository with:\n\n./set_github_repo.sh <github-username> <repo-name>\n\nThen run ./build.sh."
                alert.alertStyle = .informational
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
            return
        }

        isChecking = true
        if !silent { onToast?("Checking for updates...") }

        var req = URLRequest(url: url)
        req.setValue("TubeStream-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 10

        let localVer = currentVersion
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            Task { @MainActor in
                self?.isChecking = false
                guard error == nil,
                      let http = response as? HTTPURLResponse, http.statusCode == 200,
                      let data = data,
                      let release = try? JSONDecoder().decode(ReleaseInfo.self, from: data) else {
                    if !silent {
                        onToast?("Update check failed")
                        let alert = NSAlert()
                        alert.messageText = "Could Not Check for Updates"
                        alert.informativeText = "Could not fetch release information. Check your internet connection or verify that a GitHub release exists."
                        alert.alertStyle = .warning
                        alert.addButton(withTitle: "OK")
                        alert.runModal()
                    }
                    return
                }

                let remoteVer = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                if UpdateVerifier.isVersion(remoteVer, newerThan: localVer) {
                    self?.promptInstall(release: release, remoteVersion: remoteVer, onToast: onToast)
                } else if !silent {
                    onToast?("You're up to date (v\(localVer))")
                    let alert = NSAlert()
                    alert.messageText = "TubeStream is Up to Date"
                    alert.informativeText = "You are running the latest version (v\(localVer))."
                    alert.alertStyle = .informational
                    alert.addButton(withTitle: "OK")
                    alert.runModal()
                }
            }
        }.resume()
    }

    private func openTrustedReleasePage(_ urlString: String) {
        if let pageURL = URL(string: urlString),
           URLValidator.isTrustedGitHubReleaseURL(pageURL) {
            NSWorkspace.shared.open(pageURL)
        }
    }

    private func promptInstall(release: ReleaseInfo, remoteVersion: String, onToast: ((String) -> Void)?) {
        let alert = NSAlert()
        alert.messageText = "TubeStream v\(remoteVersion) Available!"
        let notes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shortNotes = notes.isEmpty ? "A new release is available." : String(notes.prefix(350))
        alert.informativeText = "Current: v\(currentVersion) → New: v\(remoteVersion)\n\n\(shortNotes)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Download & Install")
        alert.addButton(withTitle: "Open Release Page")
        alert.addButton(withTitle: "Later")

        let resp = alert.runModal()
        if resp == .alertSecondButtonReturn {
            openTrustedReleasePage(release.html_url)
            return
        }
        guard resp == .alertFirstButtonReturn else { return }

        let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".pkg") })
            ?? release.assets.first(where: { $0.name.lowercased().contains("macos") && $0.name.lowercased().hasSuffix(".zip") })

        guard let targetAsset = asset,
              let downloadURL = URL(string: targetAsset.browser_download_url),
              URLValidator.isTrustedGitHubReleaseURL(downloadURL) else {
            openTrustedReleasePage(release.html_url)
            return
        }

        guard let safeFilename = UpdateVerifier.sanitizeAssetFilename(targetAsset.name) else {
            onToast?("Invalid update filename")
            return
        }

        let inlineDigest = UpdateVerifier.extractDigestSHA256(targetAsset.digest)
        let checksumAsset: ReleaseAsset? = inlineDigest != nil ? nil : (
            release.assets.first(where: { $0.name.lowercased() == "\(safeFilename.lowercased()).sha256" })
            ?? release.assets.first(where: {
                let lower = $0.name.lowercased()
                return lower == "sha256sums.txt" || lower == "checksums.txt"
            })
        )

        var checksumURL: URL?
        if let csAsset = checksumAsset,
           let parsed = URL(string: csAsset.browser_download_url),
           URLValidator.isTrustedGitHubReleaseURL(parsed) {
            checksumURL = parsed
        }

        guard inlineDigest != nil || checksumURL != nil else {
            let warn = NSAlert()
            warn.messageText = "Unverified Update Blocked"
            warn.informativeText = "SHA-256 verification metadata is unavailable for TubeStream v\(remoteVersion). Please download it manually from the release page."
            warn.alertStyle = .warning
            warn.addButton(withTitle: "Open Release Page")
            warn.addButton(withTitle: "Cancel")
            if warn.runModal() == .alertFirstButtonReturn {
                openTrustedReleasePage(release.html_url)
            }
            return
        }

        if let expectedHash = inlineDigest {
            downloadAndVerify(
                downloadURL: downloadURL,
                safeFilename: safeFilename,
                expectedHash: expectedHash,
                remoteVersion: remoteVersion,
                onToast: onToast
            )
            return
        }

        guard let csURL = checksumURL else { return }
        onToast?("Fetching checksum for v\(remoteVersion)...")
        URLSession.shared.dataTask(with: csURL) { [weak self] data, response, err in
            guard err == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  data.count <= 1_000_000,
                  let text = String(data: data, encoding: .utf8),
                  let expectedHash = UpdateVerifier.parseExpectedSHA256(from: text, matchingFilename: safeFilename) else {
                Task { @MainActor in
                    onToast?("Checksum verification unavailable")
                    let warn = NSAlert()
                    warn.messageText = "Update Verification Failed"
                    warn.informativeText = "Could not retrieve a valid SHA-256 checksum for \(safeFilename). The update was not installed."
                    warn.alertStyle = .warning
                    warn.addButton(withTitle: "Open Release Page")
                    warn.addButton(withTitle: "Cancel")
                    if warn.runModal() == .alertFirstButtonReturn {
                        self?.openTrustedReleasePage(release.html_url)
                    }
                }
                return
            }
            Task { @MainActor in
                self?.downloadAndVerify(
                    downloadURL: downloadURL,
                    safeFilename: safeFilename,
                    expectedHash: expectedHash,
                    remoteVersion: remoteVersion,
                    onToast: onToast
                )
            }
        }.resume()
    }

    private func downloadAndVerify(
        downloadURL: URL,
        safeFilename: String,
        expectedHash: String,
        remoteVersion: String,
        onToast: ((String) -> Void)?
    ) {
        onToast?("Downloading TubeStream v\(remoteVersion)...")
        URLSession.shared.downloadTask(with: downloadURL) { tempURL, response, err in
            guard err == nil,
                  let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let tempURL = tempURL else {
                Task { @MainActor in onToast?("Update download failed") }
                return
            }

            let actualHash: String
            do {
                actualHash = try UpdateVerifier.sha256Hex(ofFileAt: tempURL)
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                Task { @MainActor in onToast?("Could not verify update file") }
                return
            }

            guard actualHash.lowercased() == expectedHash.lowercased() else {
                try? FileManager.default.removeItem(at: tempURL)
                Task { @MainActor in
                    onToast?("Update checksum mismatch!")
                    let failAlert = NSAlert()
                    failAlert.messageText = "Update Verification Failed"
                    failAlert.informativeText = "SHA-256 checksum mismatch for \(safeFilename). The downloaded file was deleted for your safety."
                    failAlert.alertStyle = .critical
                    failAlert.addButton(withTitle: "OK")
                    failAlert.runModal()
                }
                return
            }

            let updatesDir = FileManager.default.temporaryDirectory.appendingPathComponent("TubeStreamUpdates", isDirectory: true)
            try? FileManager.default.createDirectory(at: updatesDir, withIntermediateDirectories: true)
            let destURL = updatesDir.appendingPathComponent(safeFilename)
            try? FileManager.default.removeItem(at: destURL)
            do {
                try FileManager.default.moveItem(at: tempURL, to: destURL)
                Task { @MainActor in
                    onToast?("Verified! Opening installer...")
                    NSWorkspace.shared.open(destURL)
                }
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                Task { @MainActor in onToast?("Could not save update file") }
            }
        }.resume()
    }
}
