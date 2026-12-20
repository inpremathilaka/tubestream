import Cocoa

struct ReleaseAsset: Codable, Sendable {
    let name: String
    let browser_download_url: String
}

struct ReleaseInfo: Codable, Sendable {
    let tag_name: String
    let name: String?
    let body: String?
    let html_url: String
    let assets: [ReleaseAsset]
}

@MainActor
final class AppUpdater {
    static let shared = AppUpdater()
    private var isChecking = false

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0.0"
    }

    private var feedURLString: String {
        (Bundle.main.infoDictionary?["TubeStreamUpdateFeedURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func checkForUpdates(silent: Bool, onToast: ((String) -> Void)? = nil) {
        guard !isChecking else { return }
        let feed = feedURLString
        guard !feed.isEmpty, let url = URL(string: feed) else {
            if !silent {
                let alert = NSAlert()
                alert.messageText = "Auto-Updater Setup Karanna Oni"
                alert.informativeText = "GitHub repo eka link karanna Terminal eke me command eka run karanna:\n\n./set_github_repo.sh <github-username> <repo-name>\n\nIta passe ./build.sh run karanna."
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
                        alert.informativeText = "Release info eka fetch karanna bari una. Internet connection eka ho GitHub repo eke release ekak thiyenawada kiyala check karanna."
                        alert.alertStyle = .warning
                        alert.addButton(withTitle: "OK")
                        alert.runModal()
                    }
                    return
                }

                let remoteVer = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                if self?.isVersion(remoteVer, newerThan: localVer) == true {
                    self?.promptInstall(release: release, remoteVersion: remoteVer, onToast: onToast)
                } else if !silent {
                    onToast?("You're up to date (v\(localVer))")
                    let alert = NSAlert()
                    alert.messageText = "TubeStream is Up to Date"
                    alert.informativeText = "TubeStream v\(localVer) thamai latest version eka."
                    alert.alertStyle = .informational
                    alert.addButton(withTitle: "OK")
                    alert.runModal()
                }
            }
        }.resume()
    }

    private func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let rParts = remote.split(separator: ".").compactMap { Int($0) }
        let lParts = local.split(separator: ".").compactMap { Int($0) }
        let count = max(rParts.count, lParts.count)
        for i in 0..<count {
            let rv = i < rParts.count ? rParts[i] : 0
            let lv = i < lParts.count ? lParts[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }

    private func promptInstall(release: ReleaseInfo, remoteVersion: String, onToast: ((String) -> Void)?) {
        let alert = NSAlert()
        alert.messageText = "TubeStream v\(remoteVersion) Available!"
        let notes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shortNotes = notes.isEmpty ? "Aluth update ekak release wela thiyenawa." : String(notes.prefix(350))
        alert.informativeText = "Current: v\(currentVersion) → New: v\(remoteVersion)\n\n\(shortNotes)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Download & Install")
        alert.addButton(withTitle: "Open Release Page")
        alert.addButton(withTitle: "Later")

        let resp = alert.runModal()
        if resp == .alertSecondButtonReturn {
            if let pageURL = URL(string: release.html_url) {
                NSWorkspace.shared.open(pageURL)
            }
            return
        }
        guard resp == .alertFirstButtonReturn else { return }

        let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".pkg") })
            ?? release.assets.first(where: { $0.name.lowercased().contains("macos") && $0.name.lowercased().hasSuffix(".zip") })

        guard let targetAsset = asset, let downloadURL = URL(string: targetAsset.browser_download_url) else {
            if let pageURL = URL(string: release.html_url) {
                NSWorkspace.shared.open(pageURL)
            }
            return
        }

        onToast?("Downloading TubeStream v\(remoteVersion)...")
        URLSession.shared.downloadTask(with: downloadURL) { tempURL, _, err in
            guard err == nil, let tempURL = tempURL else {
                Task { @MainActor in onToast?("Update download failed") }
                return
            }
            let destURL = FileManager.default.temporaryDirectory.appendingPathComponent(targetAsset.name)
            try? FileManager.default.removeItem(at: destURL)
            do {
                try FileManager.default.moveItem(at: tempURL, to: destURL)
                Task { @MainActor in
                    onToast?("Opening installer...")
                    NSWorkspace.shared.open(destURL)
                }
            } catch {
                Task { @MainActor in onToast?("Could not save update file") }
            }
        }.resume()
    }
}
