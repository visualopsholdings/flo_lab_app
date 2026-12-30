import SwiftUI

struct FloNodeView: View {
    @Binding var node: FloNode
    var incomingLinks: [IncomingLink]
    var onRun: () -> Void
    var onChooseFile: () -> Void
    var onEditFile: () -> Void
    var onDelete: () -> Void
    var onMoveChanged: (CGSize) -> Void
    var onMoveEnded: (CGSize) -> Void
    var onDisconnect: (UUID) -> Void
    var onConnectionDragChanged: (CGPoint) -> Void
    var onConnectionDragEnded: (CGPoint) -> Void

    private var moveGesture: some Gesture {
        DragGesture(coordinateSpace: .named("canvas"))
            .onChanged { onMoveChanged($0.translation) }
            .onEnded { onMoveEnded($0.translation) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if node.kind == .result {
                    Text("result")
                        .font(.headline)
                } else {
                    Text(node.fileName)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(node.fileURL?.path ?? "No file selected")
                }
                Spacer(minLength: 4)
                if node.kind == .transform {
                    Button { onRun() } label: {
                        Image(systemName: "play.fill")
                    }
                    .controlSize(.small)
                    .hoverHint("Run")
                    .accessibilityLabel("Run")
                }
                Button(role: .destructive) { onDelete() } label: {
                    Image(systemName: "trash")
                }
                .controlSize(.small)
                .hoverHint("Delete")
                .accessibilityLabel("Delete")
            }

            if node.kind == .result {
                ScrollView {
                    Text(node.outputText.isEmpty ? "(no result)" : node.outputText)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(6)
                }
                .frame(height: 220)
                .background(Color.secondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                HStack(spacing: 8) {
                    Button { onChooseFile() } label: {
                        Image(systemName: "folder")
                    }
                    .controlSize(.small)
                    .hoverHint("Choose…")
                    .accessibilityLabel("Choose…")
                    Button { onEditFile() } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .controlSize(.small)
                    .disabled(node.fileURL == nil)
                    .hoverHint("Edit", enabled: node.fileURL != nil)
                    .accessibilityLabel("Edit")
                    Spacer()
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.regularMaterial)
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .highPriorityGesture(moveGesture)
        )
        .shadow(radius: 4)
        .overlay(alignment: .leading) {
            if node.kind != .data {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
                    .offset(x: -7)
                    .contextMenu {
                        if incomingLinks.isEmpty {
                            Text("No incoming connections")
                        } else {
                            ForEach(incomingLinks) { link in
                                Button(link.label) { onDisconnect(link.id) }
                            }
                        }
                    }
                    .hoverHint("Input port (right-click to disconnect)")
            }
        }
        .overlay(alignment: .trailing) {
            if node.kind != .result {
                Circle()
                    .fill(Color.green)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
                    .offset(x: 7)
                    .highPriorityGesture(
                        DragGesture(coordinateSpace: .named("canvas"))
                            .onChanged { onConnectionDragChanged($0.location) }
                            .onEnded { onConnectionDragEnded($0.location) }
                    )
                    .hoverHint("Drag to connect to another node")
            }
        }
    }
}
