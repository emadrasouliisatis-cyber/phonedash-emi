import UIKit

final class MusicViewController: DashViewController {
    private let artwork = UIImageView()
    private let titleLabel = Theme.label(30, weight: .bold)
    private let artistLabel = Theme.label(21, color: Theme.dim)
    private let progress = UIProgressView(progressViewStyle: .default)
    private let timeLabel = Theme.label(16, color: Theme.dim)
    private let playButton = Theme.button("▶︎", size: 44)
    private var playing = false
    private var position: Double = 0
    private var duration: Double = 0
    private var tick: Timer?

    init() {
        super.init(tabTitle: "🎵 موسیقی")
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        artwork.contentMode = .scaleAspectFill
        artwork.backgroundColor = Theme.card
        artwork.layer.cornerRadius = 18
        artwork.clipsToBounds = true
        artwork.translatesAutoresizingMaskIntoConstraints = false
        artwork.widthAnchor.constraint(equalToConstant: 240).isActive = true
        artwork.heightAnchor.constraint(equalToConstant: 240).isActive = true

        progress.progressTintColor = Theme.accent
        progress.trackTintColor = Theme.card
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.widthAnchor.constraint(equalToConstant: 460).isActive = true

        let prev = Theme.button("⏮", size: 40, filled: false)
        let next = Theme.button("⏭", size: 40, filled: false)
        prev.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        next.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        playButton.translatesAutoresizingMaskIntoConstraints = false
        playButton.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let controls = UIStackView(arrangedSubviews: [prev, playButton, next])
        controls.spacing = 28
        controls.alignment = .center

        let shuffle = Theme.button("🔀  پخش تصادفی همهٔ آهنگ‌ها", size: 18, filled: false)
        shuffle.addTarget(self, action: #selector(shuffleTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [artwork, titleLabel, artistLabel, progress, timeLabel, controls, shuffle])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.setCustomSpacing(28, after: timeLabel)
        stack.setCustomSpacing(28, after: controls)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20)
        ])

        titleLabel.text = "—"
        artistLabel.text = isConnected ? "" : "منتظر اتصال آیفون…"
        render()

        tick = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, self.playing else { return }
            self.position += 0.5
            self.render()
        }
    }

    override func onConnected() {
        send(Msg("musicReq"))
    }

    override func handle(_ msg: Msg) {
        guard msg.t == "music", let m = msg.music else { return }
        if !m.authorized {
            titleLabel.text = "دسترسی به موسیقی داده نشده"
            artistLabel.text = "در اپ PhoneDash روی آیفون «دادن دسترسی‌ها» را بزنید"
        } else {
            titleLabel.text = m.title ?? "چیزی در حال پخش نیست"
            let parts = [m.artist, m.album].compactMap { $0 }.filter { !$0.isEmpty }
            artistLabel.text = parts.joined(separator: " — ")
        }
        playing = m.playing
        position = m.position
        duration = m.duration
        render()
    }

    override func handleImage(flag: ImageFlag, id: String, image: UIImage?) {
        guard flag == .artwork else { return }
        artwork.image = image
    }

    private func render() {
        playButton.setTitle(playing ? "⏸" : "▶︎", for: .normal)
        if duration > 0 {
            progress.progress = Float(min(max(position / duration, 0), 1))
        } else {
            progress.progress = 0
        }
        timeLabel.text = "\(format(position))  /  \(format(duration))"
    }

    private func format(_ t: Double) -> String {
        guard t.isFinite, t > 0 else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    @objc private func playTapped() {
        playing.toggle()
        render()
        send(Msg("musicCmd", s: "toggle"))
    }

    @objc private func nextTapped() {
        send(Msg("musicCmd", s: "next"))
    }

    @objc private func prevTapped() {
        send(Msg("musicCmd", s: "prev"))
    }

    @objc private func shuffleTapped() {
        send(Msg("musicCmd", s: "shuffleAll"))
    }
}
