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
            let compact = geo.size.height < 175
            let spacing: CGFloat = compact ? 3 : 4
            // Fit the header, four key rows and the confirm button into the visible height.
            let keyHeight = max(18, min(compact ? 24 : 28, (geo.size.height - 22 - 30 - spacing * 6) / 4))
            VStack(spacing: spacing) {
                HStack {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(value.isEmpty ? "—" : value)
                        .font(.headline.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .padding(.horizontal, 4)
                .frame(height: 20)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: spacing) {
                    ForEach(keys, id: \.self) { key in
                        Button {
                            tap(key)
                        } label: {
                            Text(key)
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: keyHeight, maxHeight: keyHeight)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(Theme.accent)
                    .foregroundStyle(.black)
            }
            .padding(.horizontal, 2)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .focusable()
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
