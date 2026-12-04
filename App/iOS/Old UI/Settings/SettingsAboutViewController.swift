//
//  SettingsAboutViewController.swift
//  Aidoku (iOS)
//
//  Created by Skitty on 2/12/22.
//

import UIKit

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
            })
        }
        menu.addAction(UIAlertAction(title: "Done", style: .cancel))
        present(menu, animated: true)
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
