import MessageUI
import SwiftUI

struct MessageComposeView: UIViewControllerRepresentable {
    let draft: InviteMessageDraft
    var onFinish: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        guard MFMessageComposeViewController.canSendText() else {
            let fallback = UIActivityViewController(activityItems: [draft.body], applicationActivities: nil)
            fallback.completionWithItemsHandler = { _, _, _, _ in onFinish() }
            return fallback
        }
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = context.coordinator
        composer.recipients = [draft.phone]
        composer.body = draft.body
        return composer
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true)
            onFinish()
        }
    }
}
