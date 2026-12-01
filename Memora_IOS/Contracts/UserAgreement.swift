//
//  UserAgreement.swift
//  The User Agreement shown before onboarding and in You → User Agreement.
//  `version` mirrors USER_AGREEMENT_VERSION in Memora_backend/functions/src/contracts/agreement.ts.
//  Change the text → bump the version (a date) in BOTH places; everyone is asked to accept again.
//

import Foundation

nonisolated enum UserAgreement {
    static let version = "2026-11-30"
    static let title = "Memora User Agreement"
    /// Shown under the title.
    static let effectiveDate = "Effective November 30, 2026"
    static let contactEmail = "lucas.zyc123@gmail.com"

    struct Section: Identifiable, Hashable, Sendable {
        let title: String
        let body: String
        var id: String { title }
    }

    static let sections: [Section] = [
        Section(title: "1. About this agreement", body: """
        This agreement explains how Memora works, what happens to your information, and the rules for using the app. By tapping "Agree and Continue" you accept it. If you don't agree, please don't use Memora.
        """),
        Section(title: "2. About Memora", body: """
        Memora is a student project that is still in development and testing. Features may change or stop working, the service may be unavailable at times, and during development stored data may be reset. Please keep your own copy of anything you can't afford to lose.
        """),
        Section(title: "3. Who can use Memora", body: """
        You must be at least 18 years old. You're responsible for keeping your sign-in details safe and for activity on your account.
        """),
        Section(title: "4. What Memora stores", body: """
        Your email address and sign-in details, the name and profile picture you choose, your onboarding answers, your conversations and the photos you add, the memories you keep (with their emotions and tags), your Insights, your streak, and your time zone.
        """),
        Section(title: "5. Who can access your data", body: """
        Your data is stored on Google Firebase servers. It is protected in transit and at rest, and other Memora users cannot see it.

        Your data is not end-to-end encrypted. Members of the Memora team can access it from the server side — for example to run the service, investigate and fix problems, keep it secure, or when required by law. We don't sell your data or use it for advertising.
        """),
        Section(title: "6. How AI is used", body: """
        To reply in chat, draft a memory, suggest tags, and write Insights, Memora sends the relevant messages, photos, or kept memories from our server to OpenAI. Your email and account details are not sent, and requests are made with OpenAI's response storage turned off. OpenAI's own policies apply to that processing.

        AI can be wrong. Review a draft before you keep it — you can always edit it.
        """),
        Section(title: "7. Not a health service", body: """
        Memora is for reflection only. It doesn't diagnose, treat, or assess any medical or mental-health condition, and it is not a replacement for professional help. If you're in crisis or might hurt yourself or someone else, contact local emergency services right away. In Canada or the US you can call or text 988.
        """),
        Section(title: "8. Your content", body: """
        What you write and the photos you add stay yours. You give Memora permission to store, process, and show them to you so the app can work. Only add photos you have the right to use, and be thoughtful when writing about other people.
        """),
        Section(title: "9. Acceptable use", body: """
        Don't use Memora to break the law, to store content that harms others, or to attack, overload, or try to get around the security of the service.
        """),
        Section(title: "10. Deleting your data", body: """
        You can edit or delete any memory at any time. You → Delete Account removes your account, conversations, memories, photos, and Insights. Removal from service logs and backups may take some time; those logs record IDs and error codes, not your text.
        """),
        Section(title: "11. Other terms that apply", body: """
        Your use of Memora is also subject to the terms and privacy policies of the services it relies on, including Apple (App Store and iOS), Google (Firebase and Google Sign-In), and OpenAI.
        """),
        Section(title: "12. No warranty", body: """
        Memora is provided "as is", without guarantees of any kind. To the extent the law allows, the Memora team isn't liable for lost data or for decisions made based on the app's content.
        """),
        Section(title: "13. Changes", body: """
        We may update this agreement. When we do, the app will show you the new version and ask you to accept it before you continue.
        """),
        Section(title: "14. Contact", body: """
        Questions about this agreement or your data? Contact the Memora team at \(contactEmail).
        """),
    ]
}
