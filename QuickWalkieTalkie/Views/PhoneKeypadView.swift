import SwiftUI

struct PhoneKeypadView: View {
    let title: String
    @Binding var value: String
    var maxDigits: Int = 15
    var confirmTitle: String = "Next"
    var onConfirm: () -> Void

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "+", "0", "⌫"]

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 3
            let header: CGFloat = 18
            let confirm: CGFloat = 26
            let keyHeight = max(16, min(30, (geo.size.height - header - confirm - spacing * 5 - 2) / 4))
            VStack(spacing: spacing) {
                HStack {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(value.isEmpty ? "\u{2014}" : value)
                        .font(.headline.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .padding(.horizontal, 4)
                .frame(height: header)

                VStack(spacing: spacing) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<3, id: \.self) { col in
                                keyButton(keys[row * 3 + col], height: keyHeight)
                            }
                        }
                    }
                }

                Button(action: onConfirm) {
                    Text(confirmTitle)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: confirm)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .focusable()
    }

    private func keyButton(_ key: String, height: CGFloat) -> some View {
        Button {
            tap(key)
        } label: {
            Text(key)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: height / 2, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func tap(_ key: String) {
        Haptics.click()
        if key == "⌫" {
            if !value.isEmpty { value.removeLast() }
            return
        }
        if key == "+" {
            if value.isEmpty { value = "+" }
            return
        }
        let digits = value.filter(\.isNumber)
        guard digits.count < maxDigits else { return }
        value.append(key)
    }
}
