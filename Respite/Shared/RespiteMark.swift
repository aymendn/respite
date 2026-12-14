import SwiftUI

/// The Respite mark: the app icon itself (a tree on a hill under an open sky), at any size.
/// `size` is the visible tile; the icon file has the standard macOS margin around it, which is cropped here.
struct RespiteMark: View {
    var size: CGFloat = 120

    var body: some View {
        // macOS icons draw their 824 pt tile inside a 1024 pt canvas.
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size * 1024 / 824, height: size * 1024 / 824)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
