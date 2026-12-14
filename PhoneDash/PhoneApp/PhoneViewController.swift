import UIKit
import ReplayKit
import Photos
import Contacts
import MediaPlayer
import UserNotifications

final class PhoneViewController: UIViewController {
    private let statusLabel = UILabel()
    private let keepSwitch = UISwitch()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "PhoneDash"
        title.font = .systemFont(ofSize: 34, weight: .bold)
        title.textAlignment = .center

        statusLabel.font = .systemFont(ofSize: 18, weight: .medium)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center
        statusLabel.text = PhoneClient.shared.lastStatus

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

        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        picker.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".Broadcast"
        picker.showsMicrophoneButton = false
        picker.translatesAutoresizingMaskIntoConstraints = false
        picker.widthAnchor.constraint(equalToConstant: 80).isActive = true
        picker.heightAnchor.constraint(equalToConstant: 80).isActive = true

        let mirrorLabel = UILabel()
        mirrorLabel.text = "ارسال تصویر صفحه به آیپد\n(دکمهٔ گرد بالا ← Start Broadcast)"
        mirrorLabel.font = .systemFont(ofSize: 16, weight: .medium)
        mirrorLabel.numberOfLines = 0
        mirrorLabel.textAlignment = .center

        let info = UILabel()
        info.text = """
        • Wi-Fi و بلوتوث هر دو دستگاه روشن باشد (وصل بودن به مودم یا اینترنت لازم نیست).
        • اپ PadDash را روی آیپد باز نگه دارید.
        • برای ناوبری: روی آیپد مقصد را بفرستید، سپس «ارسال تصویر» را روشن کنید تا نقشه روی آیپد دیده شود.
        """
        info.font = .systemFont(ofSize: 14)
        info.textColor = .secondaryLabel
        info.numberOfLines = 0
        info.textAlignment = .natural

        let stack = UIStackView(arrangedSubviews: [title, statusLabel, permButton, keepRow, picker, mirrorLabel, info])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 22
        stack.setCustomSpacing(6, after: picker)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            info.widthAnchor.constraint(equalTo: stack.widthAnchor),
            keepRow.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])

        PhoneClient.shared.onStatus = { [weak self] text in
            self?.statusLabel.text = text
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
