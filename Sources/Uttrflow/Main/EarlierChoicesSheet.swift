// The one-time notice about privacy choices Settings has no control for, centred over a veiled main window.

import UttrflowUX
import SwiftUI

/// Tells the person which of their choices went, and asks the one that is left; only a button puts it away.
struct EarlierChoicesSheet: View {
    let notice: EarlierChoicesNotice
    var onIntent: (MainIntent) -> Void

    @FocusState private var focusesKeep: Bool

    var body: some View {
        ZStack {
            ConfirmationBackdrop()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Takes every click, so nothing behind the notice can be pressed before it is answered.
            PagePalette.scrim
                .contentShape(.rect)
                .onTapGesture {}
                .accessibilityHidden(true)
            card
        }
        .transition(.opacity)
    }

    /// The question itself, without the veil behind it.
    var card: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                MainTintedTile(symbolName: "clock", color: PagePalette.info)
                VStack(alignment: .leading, spacing: 0) {
                    Text(notice.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(PagePalette.text)
                        .accessibilityAddTraits(.isHeader)
                    paragraph(notice.message)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(notice.choices, id: \.self) { choice in
                            Text(choice)
                                .font(.system(size: 12.5))
                                .foregroundStyle(PagePalette.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PagePalette.quietFill, in: .rect(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(PagePalette.controlEdge, lineWidth: 1)
                    }
                    .padding(.vertical, 10)
                    paragraph(notice.closing)
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(notice.deleteTitle) { answer(deletingOldDictations: true) }
                    .buttonStyle(MainSecondaryButtonStyle())
                // The default keeps everything and starts focused, so neither Return nor Space deletes a dictation.
                Button(notice.keepTitle) { answer(deletingOldDictations: false) }
                    .buttonStyle(MainPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .focused($focusesKeep)
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(PagePalette.sheetGlass, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(PagePalette.controlEdge, lineWidth: 1)
        }
        .shadow(color: PagePalette.floatShadow, radius: 30, y: 30)
        .defaultFocus($focusesKeep, true)
        .onAppear { focusesKeep = true }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5))
            .lineSpacing(3)
            .foregroundStyle(PagePalette.text.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func answer(deletingOldDictations: Bool) {
        onIntent(.answerEarlierChoices(deletingOldDictations: deletingOldDictations))
    }
}
