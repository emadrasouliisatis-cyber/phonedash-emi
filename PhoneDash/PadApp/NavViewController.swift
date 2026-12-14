import UIKit

/// Navigation tab: send a destination to a maps app on the iPhone,
/// and watch the iPhone screen (screen mirroring) below it.
final class NavViewController: DashViewController, UITextFieldDelegate {
    private let field = UITextField()
    private let mirror = MirrorView()
    private let hint = Theme.label(20, color: Theme.dim)
    private var topBar: UIStackView!
    private var fullscreen = false
    private var normalBottom: NSLayoutConstraint!
    private var fullBottom: NSLayoutConstraint!

    init() {
        super.init(tabTitle: "🧭 ناوبری")
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        field.placeholder = "مقصد (اختیاری) — مثلاً: میدان آزادی تهران"
        field.borderStyle = .roundedRect
        field.font = UIFont.systemFont(ofSize: 20)
        field.keyboardAppearance = .dark
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 52).isActive = true

        let apple = Theme.button("Apple Maps", size: 18)
        apple.tag = 0
        let google = Theme.button("Google Maps", size: 18)
        google.tag = 1
        let waze = Theme.button("Waze", size: 18)
        waze.tag = 2
        for b in [apple, google, waze] {
            b.addTarget(self, action: #selector(mapTapped(_:)), for: .touchUpInside)
            b.setContentCompressionResistancePriority(.required, for: .horizontal)
        }

        topBar = UIStackView(arrangedSubviews: [field, apple, google, waze])
        topBar.spacing = 10
        topBar.alignment = .center
        topBar.isLayoutMarginsRelativeArrangement = true
        topBar.layoutMargins = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)

        mirror.onFirstFrame = { [weak self] in
            self?.hint.isHidden = true
        }
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleFullscreen))
        doubleTap.numberOfTapsRequired = 2
        mirror.addGestureRecognizer(doubleTap)

        let stack = UIStackView(arrangedSubviews: [topBar, mirror])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        hint.text = "تصویر صفحهٔ آیفون اینجا نمایش داده می‌شود.\n\nدر اپ PhoneDash روی آیفون، دکمهٔ گرد «ارسال تصویر» را بزنید\nو «Start Broadcast» را انتخاب کنید.\n\nبرای تمام‌صفحه، دو بار روی تصویر بزنید."
        hint.translatesAutoresizingMaskIntoConstraints = false
        mirror.addSubview(hint)

        normalBottom = stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        fullBottom = stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            normalBottom,
            hint.centerXAnchor.constraint(equalTo: mirror.centerXAnchor),
            hint.centerYAnchor.constraint(equalTo: mirror.centerYAnchor),
            hint.leadingAnchor.constraint(greaterThanOrEqualTo: mirror.leadingAnchor, constant: 24),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: mirror.trailingAnchor, constant: -24)
        ])

        let mirrorView = mirror
        PadServer.shared.setVideoSink { kind, data in
            mirrorView.handle(kind: kind, data: data)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(videoStateChanged), name: .pdVideoState, object: nil)
    }

    @objc private func videoStateChanged() {
        if !PadServer.shared.isVideoActive {
            hint.isHidden = false
        }
    }

    @objc private func mapTapped(_ sender: UIButton) {
        let apps = ["apple", "google", "waze"]
        guard apps.indices.contains(sender.tag) else { return }
        field.resignFirstResponder()
        guard isConnected else {
            showAlert("آیفون هنوز وصل نشده است.")
            return
        }
        send(Msg("nav", s: apps[sender.tag], s2: field.text))
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    @objc private func toggleFullscreen() {
        fullscreen.toggle()
        navigationController?.setNavigationBarHidden(fullscreen, animated: true)
        tabBarController?.tabBar.isHidden = fullscreen
        topBar.isHidden = fullscreen
        normalBottom.isActive = !fullscreen
        fullBottom.isActive = fullscreen
        UIView.animate(withDuration: 0.25) {
            self.view.layoutIfNeeded()
        }
    }
}
