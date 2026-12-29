import SwiftUI
import AppKit

struct FloNode: Identifiable {
    let id = UUID()
    var position: CGPoint
    var title: String
    var input: String
    var transform: String
    var output: String
}

struct CanvasView: View {
    @State private var nodes: [FloNode] = [
        FloNode(
            position: CGPoint(x: 120, y: 120),
            title: "Hello Transform",
            input: "{\n  \"message\": \"hello\"\n}",
            transform: """
{
  "transform": {
    "select": [
      {
        "if": {
          "p": {
            "equal": [
              { "getmember": { "name": "message" } },
              { "string": "hello" }
            ]
          },
          "then": {
            "setmember": {
              "name": "message",
              "value": { "string": "world" }
            }
          }
        }
      },
      { "cur": {} }
    ]
  }
}
""",
            output: ""
        )
    ]
    @State private var canvasOffset: CGSize = .zero
    @State private var dragOffset: CGSize = .zero
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(NSColor.windowBackgroundColor)
                .ignoresSafeArea()

            GeometryReader { _ in
                ZStack(alignment: .topLeading) {
                    canvasBackground
                    ForEach($nodes) { $node in
                        FloNodeView(node: $node, onRun: { run(node: &node) }, onDelete: { delete(node: node) })
                            .frame(width: 360)
                            .position(
                                x: node.position.x * scale + canvasOffset.width + dragOffset.width,
                                y: node.position.y * scale + canvasOffset.height + dragOffset.height
                            )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(panGesture)
                .gesture(magnificationGesture)
            }

            HStack(spacing: 12) {
                Button("Add Node") {
                    addNode()
                }
                Button("Reset View") {
                    canvasOffset = .zero
                    dragOffset = .zero
                    scale = 1.0
                    lastScale = 1.0
                }
                Text("Pan: drag  Zoom: pinch  Nodes: run flo transforms via C++ interop")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding()
        }
        .onAppear {
            for i in nodes.indices {
                run(node: &nodes[i])
            }
        }
    }

    private var canvasBackground: some View {
        Canvas { context, size in
            let spacing: CGFloat = 40 * scale
            guard spacing > 8 else { return }
            let originX = (canvasOffset.width + dragOffset.width).truncatingRemainder(dividingBy: spacing)
            let originY = (canvasOffset.height + dragOffset.height).truncatingRemainder(dividingBy: spacing)
            var path = Path()
            var x = originX
            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }
            var y = originY
            while y < size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += spacing
            }
            context.stroke(path, with: .color(.gray.opacity(0.15)), lineWidth: 1)
        }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                dragOffset = value.translation
            }
            .onEnded { value in
                canvasOffset.width += value.translation.width
                canvasOffset.height += value.translation.height
                dragOffset = .zero
            }
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 0.4), 2.5)
            }
            .onEnded { _ in
                lastScale = scale
            }
    }

    private func addNode() {
        let center = CGPoint(x: 220 - canvasOffset.width / max(scale, 0.01), y: 220 - canvasOffset.height / max(scale, 0.01))
        var node = FloNode(
            position: center,
            title: "New Transform",
            input: "{\n  \"value\": 1\n}",
            transform: "{\n  \"transform\": { \"cur\": {} }\n}",
            output: ""
        )
        run(node: &node)
        nodes.append(node)
    }

    private func delete(node: FloNode) {
        nodes.removeAll { $0.id == node.id }
    }

    private func run(node: inout FloNode) {
        let transformStr = std.string(node.transform)
        let inputStr = std.string(node.input)
        let transformG = vops.Dict.parseString(transformStr, ".json")
        guard let transformG = transformG.value else {
            node.output = "Error: Failed to parse transform JSON"
            return
        }
        guard vops.Dict.getObject(transformG).value != nil else {
            node.output = "Error: Transform is not an object"
            return
        }
        let inputG = vops.Dict.parseString(inputStr, ".json")
        guard let inputG = inputG.value else {
            node.output = "Error: Failed to parse input JSON"
            return
        }
        var functions = vops.flo.Functions(transformG)
        var processor = vops.flo.Processor(&functions)
        var optInput = FloOptionalDictG()
        optInput.value = inputG
        let result = processor.transform(transformG, optInput)
        guard let result = result.value else {
            node.output = "Error: No result"
            return
        }
        node.output = String(vops.Dict.toString(result, true, ".json"))
    }
}

struct FloNodeView: View {
    @Binding var node: FloNode
    var onRun: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Title", text: $node.title)
                    .font(.headline)
                    .textFieldStyle(.plain)
                Spacer()
                Button("Run") { onRun() }
                Button("Delete", role: .destructive) { onDelete() }
            }

            Text("Input JSON")
                .font(.caption)
                .foregroundStyle(.secondary)
            PlainTextEditor(text: $node.input)
                .frame(height: 90)
                .border(Color.secondary.opacity(0.2))

            Text("Transform JSON")
                .font(.caption)
                .foregroundStyle(.secondary)
            PlainTextEditor(text: $node.transform)
                .frame(height: 140)
                .border(Color.secondary.opacity(0.2))

            Text("Output")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(node.output.isEmpty ? "(no result)" : node.output)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(6)
            }
            .frame(height: 100)
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 4)
    }
}

struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.backgroundColor = .textBackgroundColor
        textView.string = text
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = NSSize(width: 4, height: 4)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        context.coordinator.text = $text
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}
