import UIKit

enum Theme {
    static let bg = UIColor(white: 0.06, alpha: 1)
    static let card = UIColor(white: 0.14, alpha: 1)
    static let text = UIColor.white
    static let dim = UIColor(white: 0.62, alpha: 1)
    static let accent = UIColor(red: 0.25, green: 0.78, blue: 0.98, alpha: 1)
    static let ok = UIColor(red: 0.30, green: 0.85, blue: 0.45, alpha: 1)
    static let warn = UIColor(red: 1.0, green: 0.62, blue: 0.25, alpha: 1)

    static func button(_ title: String, size: CGFloat = 22, filled: Bool = true) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: size, weight: .semibold)
        b.setTitleColor(filled ? .black : accent, for: .normal)
        b.backgroundColor = filled ? accent : card
        b.layer.cornerRadius = 14
        b.contentEdgeInsets = UIEdgeInsets(top: 12, left: 22, bottom: 12, right: 22)
        return b
    }

    static func label(_ size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = Theme.text) -> UILabel {
        let l = UILabel()
        l.font = UIFont.systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.textAlignment = .center
        l.numberOfLines = 0
        return l
    }
}
