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
            let compact = geo.size.height < 170
            let keyHeight: CGFloat = compact ? 22 : 26
            ScrollView {
                VStack(spacing: compact ? 3 : 5) {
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

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                        ForEach(keys, id: \.self) { key in
                            Button {
                                tap(key)
                            } label: {
                                Text(key)
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: keyHeight)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    Button(confirmTitle, action: onConfirm)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .foregroundStyle(.black)
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 4)
            }
            .frame(width: geo.size.width, height: geo.size.height)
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
