import SwiftUI

struct HoverHint: ViewModifier {
    let text: String
    var enabled: Bool = true
    @AppStorage("hoverHintDelay") private var delay: Double = 0.35
    @State private var hovering = false
    @State private var showHint = false
    @State private var pendingWork: DispatchWorkItem?

    func body(content: Content) -> some View {
        content
            .help(text)
            .onHover { isHovering in
                let active = isHovering && enabled
                hovering = active
                pendingWork?.cancel()
                if active {
                    let work = DispatchWorkItem {
                        if hovering {
                            showHint = true
                        }
                    }
                    pendingWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: work)
                } else {
                    showHint = false
                    pendingWork = nil
                }
            }
            .overlay(alignment: .bottom) {
                if showHint {
                    Text(text)
                        .font(.caption)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 0.5)
                        )
                        .shadow(radius: 2)
                        .offset(y: 24)
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    func hoverHint(_ text: String, enabled: Bool = true) -> some View {
        modifier(HoverHint(text: text, enabled: enabled))
    }
}
