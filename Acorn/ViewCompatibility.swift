import SwiftUI

extension View {
    /// Applies the Liquid Glass button style on iOS 26 and later, and a translucent
    /// bordered style on earlier versions.
    @ViewBuilder
    func glassButtonStyleIfAvailable() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
                .tint(.white)
        }
    }
}
