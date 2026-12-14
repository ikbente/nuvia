import SwiftUI

/// Nuvia's standard colours and surfaces, repeated here because this app shares no code with Nuvia.
extension Color {
    static let page = Color(light: 0xF4F5F2, dark: 0x0D0F0E)
    static let surface = Color(light: 0xFFFFFF, dark: 0x191C1A)
    static let brand = Color(light: 0x1E7355, dark: 0x58C79C)
    static let onBrand = Color(light: 0xFFFFFF, dark: 0x06281C)

    private init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

extension View {
    func surface(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

struct DurationLabel: View {
    let duration: Duration

    var body: some View {
        Text(text(.narrow))
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Color.brand)
            .accessibilityLabel("Processing time")
            .accessibilityValue(text(.wide))
    }

    private func text(_ width: Duration.UnitsFormatStyle.UnitWidth) -> String {
        duration.formatted(.units(allowed: [.seconds], width: width, fractionalPart: .show(length: 1)))
    }
}

struct FailureNotice: View {
    let failure: RecognitionFailure

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(failure.title).font(.subheadline.weight(.semibold))
                Text(failure.detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
