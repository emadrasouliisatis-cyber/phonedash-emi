import UIKit

/// Full screen photo viewer. Swipe left/right for next/previous photo.
final class PhotoViewerController: UIViewController {
    private let ids: [String]
    private var index: Int
    private let thumbs: NSCache<NSString, UIImage>
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)
    private let counter = Theme.label(16, color: Theme.dim)

    init(ids: [String], index: Int, thumbs: NSCache<NSString, UIImage>) {
        self.ids = ids
        self.index = index
        self.thumbs = thumbs
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        imageView.contentMode = .scaleAspectFit
        imageView.frame = view.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(imageView)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        let close = Theme.button("✕  بستن", size: 18, filled: false)
        close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        close.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(close)

        counter.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(counter)

        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            close.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            counter.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            counter.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])

        let left = UISwipeGestureRecognizer(target: self, action: #selector(swipedLeft))
        left.direction = .left
        let right = UISwipeGestureRecognizer(target: self, action: #selector(swipedRight))
        right.direction = .right
        view.addGestureRecognizer(left)
        view.addGestureRecognizer(right)

        NotificationCenter.default.addObserver(self, selector: #selector(imageArrived(_:)), name: .pdImage, object: nil)
        show()
    }

    private func show() {
        guard ids.indices.contains(index) else { return }
        let id = ids[index]
        imageView.image = thumbs.object(forKey: id as NSString)
        spinner.startAnimating()
        counter.text = "\(index + 1) از \(ids.count)"
        PadServer.shared.send(Msg("photoReq", s: id, i: Int(ImageFlag.full.rawValue)))
    }

    @objc private func imageArrived(_ note: Notification) {
        guard let raw = note.userInfo?["flag"] as? UInt8, raw == ImageFlag.full.rawValue,
              let id = note.userInfo?["id"] as? String,
              ids.indices.contains(index), id == ids[index] else { return }
        spinner.stopAnimating()
        if let image = note.userInfo?["image"] as? UIImage {
            imageView.image = image
        }
    }

    @objc private func swipedLeft() {
        guard index + 1 < ids.count else { return }
        index += 1
        show()
    }

    @objc private func swipedRight() {
        guard index > 0 else { return }
        index -= 1
        show()
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}
