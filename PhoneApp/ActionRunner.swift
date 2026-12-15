import UIKit
import UserNotifications

/// Opens tel:// and maps URLs. iOS only lets an app open another app while it is
/// on screen, so when PhoneDash is in the background a notification is shown
/// instead; tapping it opens PhoneDash, which then runs the action.
final class ActionRunner {
    static let shared = ActionRunner()
    private var pending: (url: URL, at: Date)?

    /// Main thread. The completion gets a message for the iPad, or nil.
    func run(_ url: URL, label: String, completion: @escaping (String?) -> Void) {
        if UIApplication.shared.applicationState == .active {
            UIApplication.shared.open(url, options: [:]) { ok in
                completion(ok ? nil : "روی آیفون باز نشد (شاید آن برنامه نصب نیست).")
            }
        } else {
            pending = (url, Date())
            let content = UNMutableNotificationContent()
            content.title = "PhoneDash"
            content.body = label
            content.sound = .default
            let request = UNNotificationRequest(identifier: "pd-action", content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
            completion("اعلانی روی آیفون آمد؛ برای ادامه آن را روی آیفون لمس کنید.")
        }
    }

    func appBecameActive() {
        guard let p = pending else { return }
        pending = nil
        if Date().timeIntervalSince(p.at) < 120 {
            UIApplication.shared.open(p.url, options: [:], completionHandler: nil)
        }
    }

    static func phoneURL(_ raw: String) -> URL? {
        let persian = Array("۰۱۲۳۴۵۶۷۸۹")
        let arabic = Array("٠١٢٣٤٥٦٧٨٩")
        var digits = ""
        for ch in raw {
            var c = ch
            if let i = persian.firstIndex(of: ch) {
                c = Character(String(i))
            } else if let i = arabic.firstIndex(of: ch) {
                c = Character(String(i))
            }
            if "0123456789+".contains(c) {
                digits.append(c)
            }
        }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel://" + digits)
    }

    static func mapURL(app: String, query: String?) -> URL? {
        let q = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=?+#")
        let e = q.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let s: String
        switch app {
        case "apple":
            s = q.isEmpty ? "maps://" : "maps://?daddr=\(e)"
        case "google":
            s = q.isEmpty ? "comgooglemaps://" : "comgooglemaps://?daddr=\(e)&directionsmode=driving"
        case "waze":
            s = q.isEmpty ? "waze://" : "waze://?q=\(e)&navigate=yes"
        default:
            return nil
        }
        return URL(string: s)
    }
}
