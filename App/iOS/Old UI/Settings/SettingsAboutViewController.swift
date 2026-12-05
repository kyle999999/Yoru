//
//  SettingsAboutViewController.swift
//  Aidoku (iOS)
//
//  Created by Skitty on 2/12/22.
//

import UIKit
import SwiftUI

class SettingsAboutViewController: UITableViewController {
    private var versionTapCount = 0
    private var lastVersionTap = Date.distantPast
    private func versionTapped() {
        if Date().timeIntervalSince(lastVersionTap) > 10 { versionTapCount = 0 }
        lastVersionTap = Date()
        versionTapCount += 1
        guard versionTapCount == 15 else { return }
        versionTapCount = 0
        let prompt = UIAlertController(title: "Developer mode", message: "Enter password", preferredStyle: .alert)
        prompt.addTextField { field in
            field.isSecureTextEntry = true
            field.keyboardType = .numberPad
            field.placeholder = "Password"
            field.textContentType = .password
        }
        prompt.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        prompt.addAction(UIAlertAction(title: "Unlock", style: .default) { [weak self, weak prompt] _ in
            guard prompt?.textFields?.first?.text == "7080" else { return }
            self?.showDeveloperControls()
        })
        present(prompt, animated: true)
    }
    private func showDeveloperControls() {
        if UserDefaults.standard.bool(forKey: "yoru.developer.enabled") {
            navigationController?.pushViewController(developerLabController(), animated: true)
            return
        }
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: "yoru.developer.enabled")
        let menu = UIAlertController(title: "Developer mode", message: enabled ? "Enabled. Your streak is protected from dropping below its saved value. Disabling restores the streak calculated from your actual activity." : "Enable to protect your current streak. Your activity history stays unchanged.", preferredStyle: .alert)
        if enabled {
            menu.addAction(UIAlertAction(title: "Disable developer mode", style: .destructive) { _ in
                defaults.set(false, forKey: "yoru.developer.enabled")
                defaults.removeObject(forKey: "yoru.developer.frozenStreak")
            })
        } else {
            menu.addAction(UIAlertAction(title: "Enable and freeze streak", style: .default) { _ in
                let current = Library().streak().current
                defaults.set(current, forKey: "yoru.developer.frozenStreak")
                defaults.set(true, forKey: "yoru.developer.enabled")
                self.navigationController?.pushViewController(self.developerLabController(), animated: true)
            })
        }
        menu.addAction(UIAlertAction(title: "Done", style: .cancel))
        present(menu, animated: true)
    }

    private func developerLabController() -> UIViewController {
        UIHostingController(rootView: NavigationStack { DeveloperLab() })
    }


    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = NSLocalizedString("ABOUT", comment: "")

        if #available(iOS 15.0, *) {
            tableView.sectionHeaderTopPadding = 0
        }
    }
}

// MARK: - Table View Data Source
extension SettingsAboutViewController {

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        4
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        var cell: UITableViewCell? = tableView.dequeueReusableCell(withIdentifier: "AboutCell")
        if cell == nil {
            cell = UITableViewCell(style: .value1, reuseIdentifier: "AboutCell")
        }

        cell?.accessoryType = .none
        cell?.textLabel?.numberOfLines = 1
        switch indexPath.row {
        case 0:
            cell?.textLabel?.text = NSLocalizedString("VERSION", comment: "")
            cell?.detailTextLabel?.text = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                                            ?? NSLocalizedString("UNKNOWN", comment: "")
        case 1:
            cell?.textLabel?.text = NSLocalizedString("BUILD", comment: "")
            cell?.detailTextLabel?.text = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
                                            ?? NSLocalizedString("UNKNOWN", comment: "")
        case 2:
            cell?.textLabel?.text = "Open-source notices"
            cell?.detailTextLabel?.text = nil
            cell?.accessoryType = .disclosureIndicator
        case 3:
            cell?.textLabel?.text = "Yoru + Aidoku made by: v0rx"
            cell?.textLabel?.numberOfLines = 0
            cell?.detailTextLabel?.text = nil
            cell?.accessoryType = .none
        default: break
        }
        cell?.detailTextLabel?.textColor = .secondaryLabel
        cell?.selectionStyle = indexPath.row == 2 ? .default : .none

        return cell ?? UITableViewCell()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == 0 { versionTapped(); return }
        versionTapCount = 0
        guard indexPath.row == 2 else { return }
        let controller = UIViewController()
        controller.title = "Open-source notices"
        let text = UITextView()
        text.isEditable = false
        text.font = .preferredFont(forTextStyle: .footnote)
        text.textColor = .label
        text.backgroundColor = .systemBackground
        text.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        if let url = Bundle.main.url(forResource: "LegalNotices", withExtension: "txt") { text.text = try? String(contentsOf: url, encoding: .utf8) }
        controller.view = text
        navigationController?.pushViewController(controller, animated: true)
    }
}

struct DeveloperLab: View {
    @AppStorage("yoru.developer.enabled") private var enabled = false
    @AppStorage("yoru.developer.blur") private var blur = 2.0
    @AppStorage("yoru.developer.motion") private var motion = 0.24
    @AppStorage("yoru.developer.spring") private var spring = 6.0
    @AppStorage("yoru.developer.bounce") private var bounce = 0.15
    @AppStorage("yoru.developer.theme") private var theme = "default"
    @AppStorage("yoru.developer.glass") private var glass = true
    @AppStorage("yoru.developer.oled") private var oled = false
    @AppStorage("yoru.developer.performance") private var performance = false
    @AppStorage("yoru.developer.offline") private var offline = false
    @State private var queue: [Download] = []
    @State private var message: String?
    @State private var preview = false
    @State private var resetting = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section("Animation playground") {
                Text("Blur: \(blur, specifier: "%.1f")")
                Slider(value: $blur, in: 0...8)
                Text("Duration: \(motion, specifier: "%.2f") s")
                Slider(value: $motion, in: 0.12...0.6)
                Text("Bounce: \(bounce, specifier: "%.2f")")
                Slider(value: $bounce, in: 0...0.5)
                Text("Travel: \(spring, specifier: "%.0f") pt")
                Slider(value: $spring, in: 0...24)
                Text("Yoru").font(.largeTitle.bold()).frame(maxWidth: .infinity)
                    .blur(radius: preview ? blur : 0).offset(x: preview ? spring : 0)
                    .animation(.spring(duration: motion, bounce: bounce), value: preview)
                Button("Preview") { preview.toggle() }
                Button("Restore motion defaults") { blur = 2; motion = 0.24; spring = 6; bounce = 0.15 }
            }
            Section("Appearance") {
                Picker("Accent", selection: $theme) {
                    Text("Original").tag("default"); Text("Ocean").tag("ocean")
                    Text("Rose").tag("rose"); Text("Amber").tag("amber")
                }
                Toggle("Glass badges", isOn: $glass)
                Toggle("OLED reader background", isOn: $oled)
                Button("Use original app icon") { changeIcon(nil) }
                Button("Use classic Aidoku icon") { changeIcon("Classic") }
            }
            Section("Performance") {
                Toggle("Live FPS and memory", isOn: $performance)
                Text("Visible while Yoru is active. Image load time appears on posters.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Offline reading preview") {
                Toggle("Block new manga requests", isOn: $offline)
                Text("Downloaded chapters stay readable. Existing requests may finish. Switch off before browsing or downloading.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Download inspector") {
                Button("Refresh queue") { Task { await refreshQueue() } }
                ForEach(Array(queue.enumerated()), id: \.offset) { _, download in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(download.chapter?.title ?? download.chapterId).font(.headline)
                        Text("\(download.progress)/\(download.total) pages · \(String(describing: download.status))").font(.caption)
                        if let failedPage = download.failedPage { Text("Page \(failedPage) failed to download").foregroundStyle(.orange).font(.caption) }
                        if let chapter = download.chapter {
                            Button("Cancel chapter", role: .destructive) { DownloadManager.shared.cancelDownload(for: chapter); Task { await refreshQueue() } }
                            if download.failedPage != nil {
                                Button("Retry failed page") { DownloadManager.shared.resumeDownloads(); Task { await refreshQueue() } }
                            }
                        }
                    }
                }
                if queue.isEmpty { Text("No queued downloads").foregroundStyle(.secondary) }
                Button(DownloadManager.shared.downloadsPaused ? "Resume queue" : "Pause queue") {
                    if DownloadManager.shared.downloadsPaused { DownloadManager.shared.resumeDownloads() }
                    else { DownloadManager.shared.pauseDownloads() }
                    Task { await refreshQueue() }
                }
            }
            Section {
                NavigationLink("Aidoku experiments") { AidokuDeveloperSettings() }
                NavigationLink("Explore the extras") { DeveloperExtras() }
                Button("Reset experiments", role: .destructive) { resetting = true }
                Button("Disable developer mode", role: .destructive) {
                    resetExperiments(); enabled = false
                    UserDefaults.standard.removeObject(forKey: "yoru.developer.frozenStreak")
                    dismiss()
                }
            }
            if let message { Section { Text(message).font(.caption) } }
        }.navigationTitle("Developer lab")
            .task { await refreshQueue() }
            .confirmationDialog("Reset all experiments? Your library and reading history are kept.", isPresented: $resetting) {
                Button("Reset experiments", role: .destructive) { resetExperiments() }
            }
    }
    private func changeIcon(_ name: String?) {
        guard UIApplication.shared.supportsAlternateIcons else { message = "Alternate icons are unavailable on this device."; return }
        UIApplication.shared.setAlternateIconName(name) { error in
            Task { @MainActor in message = error?.localizedDescription ?? "Icon updated." }
        }
    }
    @MainActor private func refreshQueue() async { queue = await DownloadManager.shared.getDownloadQueue().values.flatMap { $0 } }
    private func resetExperiments() {
        if UIApplication.shared.alternateIconName != nil { changeIcon(nil) }
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("yoru.developer.") && key != "yoru.developer.enabled" && key != "yoru.developer.frozenStreak" { defaults.removeObject(forKey: key) }
    }
}

private struct DeveloperExtras: View {
    private let options: [(String, String)] = [
        ("stars", "A few stars"), ("quiet", "Quiet night"), ("serif", "Paperback headings"),
        ("compact", "Pocket posters"), ("mono", "Ink studies"), ("borders", "Silver edges"),
        ("wide", "Room to breathe"), ("warm", "Warm light"), ("clock", "Midnight clock"),
        ("badge", "A different moon"), ("round", "Soft corners"), ("greeting", "A personal hello")
    ]
    @AppStorage("yoru.developer.extras") private var values = ""
    var body: some View {
        Form {
            ForEach(options, id: \.0) { key, title in
                Toggle(title, isOn: Binding(get: { values.split(separator: ",").contains(Substring(key)) }, set: { selected in
                    var keys = Set(values.split(separator: ",").map(String.init))
                    if selected { keys.insert(key) } else { keys.remove(key) }
                    values = keys.sorted().joined(separator: ",")
                }))
            }
        }.navigationTitle("After hours")
    }
}

private struct AidokuDeveloperSettings: View {
    @AppStorage("yoru.developer.reader.pageBadge") private var pages = false
    @AppStorage("yoru.developer.reader.sessionClock") private var clock = false
    @AppStorage("yoru.developer.reader.chapterFeedback") private var feedback = false
    @AppStorage("yoru.developer.reader.confirmClose") private var confirm = false
    @AppStorage("yoru.developer.reader.dim") private var dim = 0.0
    @AppStorage("yoru.developer.reader.hideTitles") private var hideTitles = false
    @AppStorage("yoru.developer.reader.lockTaps") private var lockTaps = false
    var body: some View {
        Form {
            Section("Reading tools") {
                Toggle("Floating page counter", isOn: $pages)
                Toggle("Reading session clock", isOn: $clock)
                Toggle("Gentle chapter feedback", isOn: $feedback)
                Toggle("Confirm before closing reader", isOn: $confirm)
            }
            Section("Focus") {
                Text("Page dimming: \(Int(dim * 100))%")
                Slider(value: $dim, in: 0...0.5, step: 0.05)
                Text("Dims the reading area without changing system brightness or page files.").font(.caption).foregroundStyle(.secondary)
                Toggle("Hide title in reader toolbar", isOn: $hideTitles)
                Toggle("Lock tap-to-toggle controls", isOn: $lockTaps)
                Text("With tap toggling locked, open reader settings from the toolbar. Turn it off here if you want tapping to hide controls again.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Reset reader experiments", role: .destructive) {
                    pages=false;clock=false;feedback=false;confirm=false;dim=0;hideTitles=false;lockTaps=false
                }
                Text("Changes apply when you return to the reader or open one. All experiments require developer mode.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Aidoku experiments")
    }
}
