import SwiftUI
import SideSign

struct TwoFactorSheet: View {
    @EnvironmentObject var model: HubModel
    @State private var code = ""

    var body: some View {
        NavigationStack {
            Group {
                if let prompt = model.twoFactorPrompt {
                    content(for: prompt.request)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Two-factor authentication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancelSignIn() }
                }
            }
        }
        .interactiveDismissDisabled()
        .onChange(of: model.twoFactorPrompt?.request) { _ in
            code = ""
        }
    }

    @ViewBuilder
    private func content(for request: TwoFactorRequest) -> some View {
        switch request {
        case .trustedDevice(let error):
            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundColor(Theme.accent)
                Text("Approve the sign-in on your trusted device")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("A code also appears on that device. Enter it below.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                if let error, !error.isEmpty {
                    errorText(error)
                }
                codeField
                Button("Submit code") { submitCode() }
                    .buttonStyle(.borderedProminent)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(24)

        case .selectDeliveryMethod(_, let phoneNumbers):
            VStack(spacing: 14) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 44))
                    .foregroundColor(Theme.accent)
                Text("How should Apple send your code?")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                ForEach(phoneNumbers, id: \.id) { phone in
                    Button("Text me at \(phone.number)") {
                        model.submitTwoFactor(.requestSMS(phoneID: phone.id))
                    }
                    .buttonStyle(.bordered)
                    Button("Call \(phone.number)") {
                        model.submitTwoFactor(.requestVoice(phoneID: phone.id))
                    }
                    .buttonStyle(.bordered)
                }
                Button("Use trusted device") {
                    model.submitTwoFactor(.requestTrustedDevice)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(24)

        case .sms(let phoneNumbers, let activeID, let error):
            phoneCodeView(phoneNumbers: phoneNumbers, activeID: activeID, error: error, isVoice: false)

        case .voice(let phoneNumbers, let activeID, let error):
            phoneCodeView(phoneNumbers: phoneNumbers, activeID: activeID, error: error, isVoice: true)
        }
    }

    private func phoneCodeView(phoneNumbers: [TrustedPhoneNumber], activeID: String, error: String?, isVoice: Bool) -> some View {
        let active = phoneNumbers.first(where: { $0.id == activeID })
        return VStack(spacing: 16) {
            Image(systemName: isVoice ? "phone.arrow.up.right.fill" : "message.fill")
                .font(.system(size: 44))
                .foregroundColor(Theme.accent)
            Text(isVoice ? "Apple is calling \(active?.number ?? "your phone")" : "Apple sent a code to \(active?.number ?? "your phone")")
                .font(.headline)
                .multilineTextAlignment(.center)
            if let error, !error.isEmpty {
                errorText(error)
            }
            codeField
            Button("Submit code") { submitCode() }
                .buttonStyle(.borderedProminent)
                .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            ForEach(phoneNumbers, id: \.id) { phone in
                if phone.id != activeID {
                    Button(isVoice ? "Call \(phone.number) instead" : "Text \(phone.number) instead") {
                        model.submitTwoFactor(isVoice ? .requestVoice(phoneID: phone.id) : .requestSMS(phoneID: phone.id))
                    }
                    .buttonStyle(.bordered)
                    .font(.footnote)
                }
            }
        }
        .padding(24)
    }

    private var codeField: some View {
        TextField("6-digit code", text: $code)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .multilineTextAlignment(.center)
            .font(.title2.monospacedDigit())
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: 260)
    }

    private func errorText(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundColor(.red)
            .multilineTextAlignment(.center)
    }

    private func submitCode() {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        code = ""
        model.submitTwoFactor(.verificationCode(trimmed))
    }
}
