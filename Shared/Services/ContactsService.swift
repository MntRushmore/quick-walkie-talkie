import Contacts
import Foundation

struct PhoneContact: Identifiable, Hashable {
    let id: String
    let name: String
    let phone: String
}

enum ContactsService {
    static func requestAccess() async -> Bool {
        let store = CNContactStore()
        do {
            return try await store.requestAccess(for: .contacts)
        } catch {
            return false
        }
    }

    static func loadPhoneContacts() -> [WatchContact] {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        var results: [PhoneContact] = []
        do {
            try store.enumerateContacts(with: request) { contact, _ in
                let name = [contact.givenName, contact.familyName]
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                for labeled in contact.phoneNumbers {
                    if let e164 = PhoneNumber.toE164(labeled.value.stringValue) {
                        results.append(
                            PhoneContact(
                                id: "\(contact.identifier)-\(e164)",
                                name: name.isEmpty ? e164 : name,
                                phone: e164
                            )
                        )
                    }
                }
            }
        } catch {
            return []
        }
        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

typealias WatchContact = PhoneContact

