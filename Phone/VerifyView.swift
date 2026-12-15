import SwiftUI

/// «Проверь почту»: an account made with an email and a password confirms its
/// address by the link in Firebase's email. Right after making it, with
/// «Позже»; when the server answers 403 email_not_verified (or with
/// AppModel.appRequiresVerify), without it: the app waits for the link.
/// Coming back to the app checks by itself (AppModel.becameActive).
struct VerifyView: View {
    @EnvironmentObject var model: AppModel
    @State private var checking = false
    /// Under the buttons: what went wrong, or that the email went again.
    @State private var note: String?
    @State private var noteIsProblem = true

    /// Firebase refuses more than a few emails in a row: one a minute from here.
    private static let resendAfter: TimeInterval = 60

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 72)
                Image(systemName: "envelope.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Theme.heart)
                    .frame(width: 88, height: 88)
                    .background(Theme.heartSoft, in: Circle())
                    .accessibilityHidden(true)
                Text(tr("Проверь почту"))
                    .font(.app(28, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .padding(.top, 22)
                Text(lead)
                    .font(.app(17))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("verifyText")
                Spacer(minLength: 36)

                VStack(spacing: 12) {
                    Button {
                        confirm()
                    } label: {
                        Text(checking ? tr("Проверяем…") : tr("Я подтвердил(а)"))
                    }
                    .buttonStyle(WideButton())
                    .disabled(checking)
                    .accessibilityIdentifier("verifyDone")
                    // The countdown on «Отправить ещё раз».
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let left = max(0, model.verifySentAt.addingTimeInterval(Self.resendAfter).timeIntervalSince(context.date))
                        Button {
                            resend()
                        } label: {
                            Text(left > 0
                                 ? tr("Отправить ещё раз через {time}", ["time": String(format: "0:%02d", Int(left.rounded(.up)))])
                                 : tr("Отправить ещё раз"))
                        }
                        .buttonStyle(WideButton(filled: false))
                        .disabled(left > 0)
                        .opacity(left > 0 ? 0.6 : 1)
                        .accessibilityIdentifier("verifyResend")
                    }
                    if let note {
                        Text(note)
                            .font(.app(15))
                            .foregroundStyle(noteIsProblem ? Theme.danger : Theme.muted)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("verifyNote")
                    }
                    Text(tr("Письма нет? Загляни в «Спам»."))
                        .font(.app(14))
                        .foregroundStyle(Theme.faint)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }

                Spacer(minLength: 28)
                HStack {
                    Button {
                        Task { await model.signOutHere() }
                    } label: {
                        Text(tr("Не та почта? Выйти"))
                            .font(.app(15, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("verifySignOut")
                    // Alone, without «Позже», the way out is in the middle like the rest.
                    if model.verifyCanWait {
                        Spacer()
                        Button {
                            model.laterVerify()
                        } label: {
                            Text(tr("Позже"))
                                .font(.app(15, weight: .semibold))
                                .foregroundStyle(Theme.link)
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("verifyLater")
                    }
                }
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.paper.ignoresSafeArea())
        .accessibilityIdentifier("verifyScreen")
    }

    /// The address stands out: it is the thing to check.
    private var lead: AttributedString {
        let mark = "\u{1}"
        let text = model.verifyMade
            ? tr("Отправили письмо на {email}. Нажми ссылку в нём, чтобы подтвердить, что почта твоя.", ["email": mark])
            : tr("Осталось подтвердить почту: нажми ссылку в письме, которое пришло на {email}.", ["email": mark])
        let parts = text.components(separatedBy: mark)
        var result = AttributedString(parts[0])
        var address = AttributedString(model.email ?? "")
        address.foregroundColor = Theme.ink
        address.font = .app(17, weight: .semibold)
        result += address
        if parts.count > 1 { result += AttributedString(parts[1]) }
        return result
    }

    private func confirm() {
        checking = true
        note = nil
        Task {
            let said = await model.checkVerified()
            checking = false
            note = said
            noteIsProblem = true
        }
    }

    private func resend() {
        note = nil
        Task {
            let problem = await model.sendVerification()
            note = problem ?? tr("Отправили ещё раз")
            noteIsProblem = problem != nil
        }
    }
}
