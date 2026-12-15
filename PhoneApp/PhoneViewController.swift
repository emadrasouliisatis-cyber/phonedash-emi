import UIKit
import ReplayKit
import Photos
import Contacts
import MediaPlayer
import UserNotifications

final class PhoneViewController: UIViewController {
    private let addressLabel = UILabel()
    private let seenLabel = UILabel()
    private let keepSwitch = UISwitch()
    private var timer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "PhoneDash"
        title.font = .systemFont(ofSize: 34, weight: .bold)
        title.textAlignment = .center

        let addressTitle = UILabel()
        addressTitle.text = "روی آیپد، در Safari این آدرس را باز کنید:"
        addressTitle.font = .systemFont(ofSize: 16)
        addressTitle.textColor = .secondaryLabel
        addressTitle.numberOfLines = 0
        addressTitle.textAlignment = .center

        addressLabel.font = .monospacedSystemFont(ofSize: 22, weight: .bold)
        addressLabel.textColor = .systemBlue
        addressLabel.numberOfLines = 0
        addressLabel.textAlignment = .center

        seenLabel.font = .systemFont(ofSize: 15, weight: .medium)
        seenLabel.textColor = .secondaryLabel
        seenLabel.textAlignment = .center
        seenLabel.numberOfLines = 0

        let permButton = UIButton(type: .system)
        permButton.setTitle("دادن دسترسی‌ها (عکس، مخاطبین، موسیقی، اعلان، موقعیت)", for: .normal)
        permButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        permButton.titleLabel?.numberOfLines = 0
        permButton.titleLabel?.textAlignment = .center
        permButton.addTarget(self, action: #selector(requestPermissions), for: .touchUpInside)

        let keepLabel = UILabel()
        keepLabel.text = "فعال ماندن در پس‌زمینه (هنگام استفاده از نقشه)"
        keepLabel.font = .systemFont(ofSize: 16)
        keepLabel.numberOfLines = 0
        keepSwitch.isOn = KeepAlive.shared.enabled
        keepSwitch.addTarget(self, action: #selector(keepChanged), for: .valueChanged)
        let keepRow = UIStackView(arrangedSubviews: [keepLabel, keepSwitch])
        keepRow.spacing = 12
        keepRow.alignment = .center

        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 70, height: 70))
        picker.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".Broadcast"
        picker.showsMicrophoneButton = false
        picker.translatesAutoresizingMaskIntoConstraints = false
        picker.widthAnchor.constraint(equalToConstant: 70).isActive = true
        picker.heightAnchor.constraint(equalToConstant: 70).isActive = true

        let mirrorLabel = UILabel()
        mirrorLabel.text = "ارسال تصویر صفحه به آیپد\n(دکمهٔ گرد بالا ← PhoneDash ← Start Broadcast)"
        mirrorLabel.font = .systemFont(ofSize: 15, weight: .medium)
        mirrorLabel.numberOfLines = 0
        mirrorLabel.textAlignment = .center

        let info = UILabel()
        info.text = """
        • آیپد و آیفون باید به یک شبکهٔ Wi-Fi وصل باشند: یا یک مودم (اینترنت لازم نیست)، یا Personal Hotspot همین آیفون.
        • در Safari آیپد، دکمهٔ Share ← Add to Home Screen را بزنید تا داشبورد مثل یک اپ باز شود.
        """
        info.font = .systemFont(ofSize: 14)
        info.textColor = .secondaryLabel
        info.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, addressTitle, addressLabel, seenLabel, permButton, keepRow, picker, mirrorLabel, info])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.setCustomSpacing(6, after: addressTitle)
        stack.setCustomSpacing(6, after: addressLabel)
        stack.setCustomSpacing(26, after: seenLabel)
        stack.setCustomSpacing(4, after: picker)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -22),
            info.widthAnchor.constraint(equalTo: stack.widthAnchor),
            keepRow.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])

        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    private func refresh() {
        let list = NetInfo.addresses()
        if list.isEmpty {
            addressLabel.text = "—"
            addressLabel.textColor = .systemOrange
            seenLabel.text = "آیفون به Wi-Fi وصل نیست و Personal Hotspot هم روشن نیست."
            return
        }
        addressLabel.textColor = .systemBlue
        addressLabel.text = list.map { item -> String in
            let kind = item.name.hasPrefix("bridge") ? "هات‌اسپات" : "Wi-Fi"
            return "http://\(item.ip):\(PhoneServer.port)\n(\(kind))"
        }.joined(separator: "\n")

        if let last = PhoneServer.shared.lastRequest {
            let seconds = Int(Date().timeIntervalSince(last))
            seenLabel.text = seconds < 5 ? "✅ آیپد متصل است" : "آخرین ارتباط آیپد: \(seconds) ثانیه پیش"
        } else {
            seenLabel.text = "هنوز آیپدی وصل نشده است."
        }
    }

    @objc private func requestPermissions() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in
            CNContactStore().requestAccess(for: .contacts) { _, _ in
                MPMediaLibrary.requestAuthorization { _ in
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
                        DispatchQueue.main.async {
                            KeepAlive.shared.start()
                            if !KeepAlive.shared.enabled {
                                KeepAlive.shared.stop()
                            }
                        }
                    }
                }
            }
        }
    }

    @objc private func keepChanged() {
        KeepAlive.shared.enabled = keepSwitch.isOn
        if keepSwitch.isOn {
            KeepAlive.shared.start()
        } else {
            KeepAlive.shared.stop()
        }
    }
}
