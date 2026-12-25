import SwiftUI

/// Why the last change did not happen.
struct SettingsRejectionView: View {
    let reason: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(PagePalette.clipboard)
                .accessibilityHidden(true)
            Text(reason)
                .font(.system(size: 12))
                .foregroundStyle(PagePalette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PagePalette.clipboard.opacity(0.1), in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PagePalette.clipboard.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}
