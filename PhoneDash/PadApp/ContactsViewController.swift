import UIKit

final class ContactsViewController: DashViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private var all: [ContactItem] = []
    private var shown: [ContactItem] = []
    private let table = UITableView(frame: .zero, style: .plain)
    private let search = UISearchBar()

    init() {
        super.init(tabTitle: "📞 تماس")
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        table.frame = view.bounds
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.backgroundColor = Theme.bg
        table.separatorColor = Theme.card
        table.rowHeight = 72
        table.dataSource = self
        table.delegate = self
        table.keyboardDismissMode = .onDrag
        view.addSubview(table)

        search.placeholder = "جستجوی مخاطب یا شماره"
        search.barStyle = .black
        search.keyboardAppearance = .dark
        search.delegate = self
        search.sizeToFit()
        table.tableHeaderView = search

        let footer = Theme.label(16, color: Theme.dim)
        footer.text = "با لمس هر مخاطب، آیفون شماره را می‌گیرد.\nاگر اپ PhoneDash روی آیفون باز نباشد، یک اعلان روی آیفون می‌آید که باید آن را لمس کنید.\nبرای صحبت کردن از خود آیپد، قابلیت «Calls from iPhone» را فعال کنید (راهنما را ببینید)."
        footer.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 120)
        footer.autoresizingMask = [.flexibleWidth]
        table.tableFooterView = footer

        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "تازه‌سازی", style: .plain, target: self, action: #selector(refresh))
    }

    override func onConnected() {
        if all.isEmpty {
            refresh()
        }
    }

    @objc private func refresh() {
        guard isConnected else { return }
        send(Msg("contactsReq"))
    }

    override func handle(_ msg: Msg) {
        guard msg.t == "contacts" else { return }
        all = msg.contacts ?? []
        applyFilter()
    }

    private func applyFilter() {
        let q = (search.text ?? "").trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            shown = all
        } else {
            shown = all.filter { item in
                item.name.localizedCaseInsensitiveContains(q) || item.phones.contains { $0.contains(q) }
            }
        }
        table.reloadData()
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        applyFilter()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return shown.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "c") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "c")
        let item = shown[indexPath.row]
        cell.backgroundColor = Theme.bg
        cell.textLabel?.text = item.name
        cell.textLabel?.textColor = Theme.text
        cell.textLabel?.font = UIFont.systemFont(ofSize: 22, weight: .medium)
        cell.detailTextLabel?.text = item.phones.joined(separator: "  ·  ")
        cell.detailTextLabel?.textColor = Theme.dim
        cell.detailTextLabel?.font = UIFont.systemFont(ofSize: 15)
        let selected = UIView()
        selected.backgroundColor = Theme.card
        cell.selectedBackgroundView = selected
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = shown[indexPath.row]
        if item.phones.count == 1 {
            call(item, item.phones[0])
            return
        }
        let sheet = UIAlertController(title: item.name, message: "کدام شماره؟", preferredStyle: .actionSheet)
        for phone in item.phones {
            sheet.addAction(UIAlertAction(title: phone, style: .default) { [weak self] _ in
                self?.call(item, phone)
            })
        }
        sheet.addAction(UIAlertAction(title: "انصراف", style: .cancel))
        if let popover = sheet.popoverPresentationController, let cell = tableView.cellForRow(at: indexPath) {
            popover.sourceView = cell
            popover.sourceRect = cell.bounds
        }
        present(sheet, animated: true)
    }

    private func call(_ item: ContactItem, _ phone: String) {
        send(Msg("call", s: phone, s2: item.name))
    }
}
