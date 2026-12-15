import Foundation
import Contacts

final class ContactsProvider {
    /// Returns nil when access was not granted.
    func fetch(_ done: @escaping ([ContactItem]?) -> Void) {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { granted, _ in
            guard granted else {
                done(nil)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let keys: [CNKeyDescriptor] = [
                    CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                    CNContactPhoneNumbersKey as CNKeyDescriptor
                ]
                let request = CNContactFetchRequest(keysToFetch: keys)
                request.sortOrder = .userDefault
                var items: [ContactItem] = []
                try? store.enumerateContacts(with: request) { contact, _ in
                    let phones = contact.phoneNumbers.map { $0.value.stringValue }
                    guard !phones.isEmpty else { return }
                    let name = CNContactFormatter.string(from: contact, style: .fullName) ?? phones[0]
                    items.append(ContactItem(name: name, phones: phones))
                }
                done(items)
            }
        }
    }
}
