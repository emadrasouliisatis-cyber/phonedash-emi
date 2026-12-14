import UIKit

/// Base class for every tab: shows the connection status and forwards messages.
class DashViewController: UIViewController {
    let statusLabel = UILabel()

    init(tabTitle: String) {
        super.init(nibName: nil, bundle: nil)
        title = tabTitle
        let item = UITabBarItem(title: tabTitle, image: nil, tag: 0)
        item.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -14)
        item.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 18, weight: .semibold)], for: .normal)
        tabBarItem = item
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    var isConnected: Bool {
        return PadServer.shared.isConnected
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        statusLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: statusLabel)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(connectionChanged), name: .pdConnection, object: nil)
        nc.addObserver(self, selector: #selector(messageArrived(_:)), name: .pdMessage, object: nil)
        nc.addObserver(self, selector: #selector(imageArrived(_:)), name: .pdImage, object: nil)
        updateStatus()
        if isConnected {
            onConnected()
        }
    }

    @objc private func connectionChanged() {
        updateStatus()
        if isConnected {
            onConnected()
        }
    }

    private func updateStatus() {
        if isConnected {
            statusLabel.text = "● متصل به آیفون"
            statusLabel.textColor = Theme.ok
        } else {
            statusLabel.text = "○ در انتظار آیفون…"
            statusLabel.textColor = Theme.warn
        }
        statusLabel.sizeToFit()
    }

    @objc private func messageArrived(_ note: Notification) {
        guard let msg = note.userInfo?["msg"] as? Msg else { return }
        if msg.t == "notice" || msg.t == "error" {
            if view.window != nil {
                showAlert(msg.s ?? "")
            }
            return
        }
        handle(msg)
    }

    @objc private func imageArrived(_ note: Notification) {
        guard let raw = note.userInfo?["flag"] as? UInt8,
              let flag = ImageFlag(rawValue: raw),
              let id = note.userInfo?["id"] as? String else { return }
        handleImage(flag: flag, id: id, image: note.userInfo?["image"] as? UIImage)
    }

    // Overridden by tabs.
    func handle(_ msg: Msg) {}
    func handleImage(flag: ImageFlag, id: String, image: UIImage?) {}
    func onConnected() {}

    func send(_ msg: Msg) {
        PadServer.shared.send(msg)
    }

    func showAlert(_ text: String) {
        guard presentedViewController == nil, !text.isEmpty else { return }
        let alert = UIAlertController(title: "آیفون", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "باشه", style: .default))
        present(alert, animated: true)
    }
}
