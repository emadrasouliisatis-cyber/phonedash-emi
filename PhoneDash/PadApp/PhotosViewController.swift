import UIKit

final class PhotoCell: UICollectionViewCell {
    let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.card
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.frame = contentView.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
    }
}

final class PhotosViewController: DashViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private var ids: [String] = []
    private var indexOf: [String: Int] = [:]
    private let cache = NSCache<NSString, UIImage>()
    private var requested = Set<String>()
    private let layout = UICollectionViewFlowLayout()
    private var collection: UICollectionView!
    private let emptyLabel = Theme.label(20, color: Theme.dim)

    init() {
        super.init(tabTitle: "🖼 عکس‌ها")
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func viewDidLoad() {
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.itemSize = CGSize(width: 150, height: 150)
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.viewDidLoad()

        collection.frame = view.bounds
        collection.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collection.backgroundColor = Theme.bg
        collection.register(PhotoCell.self, forCellWithReuseIdentifier: "cell")
        collection.dataSource = self
        collection.delegate = self
        view.addSubview(collection)

        emptyLabel.text = "منتظر اتصال آیفون…"
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "تازه‌سازی", style: .plain, target: self, action: #selector(refresh))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = collection.bounds.width
        guard width > 0 else { return }
        let columns = max(3, Int(width / 170))
        let side = floor((width - CGFloat(columns - 1) * 4) / CGFloat(columns))
        if layout.itemSize.width != side {
            layout.itemSize = CGSize(width: side, height: side)
            layout.invalidateLayout()
        }
    }

    override func onConnected() {
        if ids.isEmpty {
            refresh()
        }
    }

    @objc private func refresh() {
        guard isConnected else { return }
        requested.removeAll()
        emptyLabel.text = "در حال دریافت فهرست عکس‌ها…"
        emptyLabel.isHidden = false
        send(Msg("photoListReq"))
    }

    override func handle(_ msg: Msg) {
        guard msg.t == "photoList" else { return }
        ids = msg.ids ?? []
        indexOf = [:]
        for (i, id) in ids.enumerated() {
            indexOf[id] = i
        }
        emptyLabel.text = ids.isEmpty ? "عکسی پیدا نشد" : ""
        emptyLabel.isHidden = !ids.isEmpty
        collection.reloadData()
    }

    override func handleImage(flag: ImageFlag, id: String, image: UIImage?) {
        guard flag == .thumb, let image = image else { return }
        cache.setObject(image, forKey: id as NSString)
        if let index = indexOf[id],
           let cell = collection.cellForItem(at: IndexPath(item: index, section: 0)) as? PhotoCell {
            cell.imageView.image = image
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return ids.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! PhotoCell
        let id = ids[indexPath.item]
        if let image = cache.object(forKey: id as NSString) {
            cell.imageView.image = image
        } else if !requested.contains(id) {
            requested.insert(id)
            send(Msg("photoReq", s: id, i: Int(ImageFlag.thumb.rawValue)))
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let viewer = PhotoViewerController(ids: ids, index: indexPath.item, thumbs: cache)
        viewer.modalPresentationStyle = .fullScreen
        present(viewer, animated: true)
    }
}
