import SwiftUI

/// Pressure-lettered ink inspired by a handwritten prescription.
struct StudyWordmark: View {
    static let compactSize = CGSize(width: 158, height: 35)
    var compact = false

    var body: some View {
        Image("StudyWordmark")
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .foregroundStyle(StudyTheme.menu.ink)
            .frame(maxWidth: compact ? Self.compactSize.width : 280,
                   maxHeight: compact ? Self.compactSize.height : 64)
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .accessibilityLabel("Stethoscore")
            .accessibilityAddTraits(.isHeader)
            .allowsHitTesting(false)
    }
}
