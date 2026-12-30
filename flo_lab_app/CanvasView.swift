import SwiftUI
import AppKit

struct CanvasView: View {
    private let nodeWidth: CGFloat = 260
    private let nodeSpacing: CGFloat = 40

    @State private var nodes: [FloNode] = [
        FloNode(
            position: CGPoint(x: 150, y: 300),
            title: "data",
            kind: .data,
            fileURL: FloNodeKind.data.defaultFileURL,
            dict: nil,
            outputDict: nil,
            outputText: ""
        ),
        FloNode(
            position: CGPoint(x: 450, y: 300),
            title: "transform",
            kind: .transform,
            fileURL: FloNodeKind.transform.defaultFileURL,
            dict: nil,
            outputDict: nil,
            outputText: ""
        ),
        FloNode(
            position: CGPoint(x: 750, y: 300),
            title: "result",
            kind: .result,
            fileURL: nil,
            dict: nil,
            outputDict: nil,
            outputText: ""
        )
    ]
    @State private var connections: [FloConnection] = []
    @State private var nodeSizes: [UUID: CGSize] = [:]
    @State private var pendingConnection: (sourceID: UUID, endPoint: CGPoint)? = nil
    @State private var didConnectDefaults = false
    @State private var lastNodeDragTranslation: CGSize = .zero
    @State private var fileWatchers: [String: NodeFileWatcher] = [:]
    @State private var reloadWorkItem: DispatchWorkItem? = nil

    @State private var canvasOffset: CGSize = .zero
    @State private var dragOffset: CGSize = .zero
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var scrollMonitor: Any? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(NSColor.windowBackgroundColor)
                .ignoresSafeArea()

            GeometryReader { _ in
                ZStack(alignment: .topLeading) {
                    canvasBackground
                    connectionCanvas
                    ForEach($nodes) { $node in
                        FloNodeView(
                            node: $node,
                            incomingLinks: incomingLinks(for: node.id),
                            onRun: { evaluate() },
                            onChooseFile: { chooseFile(for: node.id) },
                            onEditFile: { editFile(for: node.id) },
                            onDelete: { delete(node: node) },
                            onMoveChanged: { moveNode(node.id, translation: $0) },
                            onMoveEnded: { _ in
                                lastNodeDragTranslation = .zero
                                saveLayout()
                            },
                            onDisconnect: { connectionID in disconnect(connectionID) },
                            onConnectionDragChanged: { location in
                                pendingConnection = (sourceID: node.id, endPoint: location)
                            },
                            onConnectionDragEnded: { location in
                                finishConnection(from: node.id, at: location)
                            }
                        )
                        .frame(width: nodeWidth)
                        .scaleEffect(scale, anchor: .center)
                        .background(
                            GeometryReader { nodeGeometry in
                                Color.clear.preference(
                                    key: NodeSizeKey.self,
                                    value: [node.id: nodeGeometry.size]
                                )
                            }
                        )
                        .position(
                            x: node.position.x * scale + canvasOffset.width + dragOffset.width,
                            y: node.position.y * scale + canvasOffset.height + dragOffset.height
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .coordinateSpace(name: "canvas")
                .gesture(panGesture)
                .gesture(magnificationGesture)
            }

            HStack(spacing: 12) {
                Button { addNode(kind: .data) } label: {
                    Image(systemName: "doc.badge.plus")
                }
                .hoverHint("Add Data")
                .accessibilityLabel("Add Data")

                Button { addNode(kind: .transform) } label: {
                    Image(systemName: "wand.and.stars")
                }
                .hoverHint("Add Transform")
                .accessibilityLabel("Add Transform")

                Button { addNode(kind: .result) } label: {
                    Image(systemName: "doc.text.magnifyingglass")
                }
                .hoverHint("Add Result")
                .accessibilityLabel("Add Result")

                Button { evaluate() } label: {
                    Image(systemName: "play.circle.fill")
                }
                .hoverHint("Run All")
                .accessibilityLabel("Run All")

                Button {
                    canvasOffset = .zero
                    dragOffset = .zero
                    scale = 1.0
                    lastScale = 1.0
                    saveLayout()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .hoverHint("Reset the canvas pan and zoom to their defaults")
                .accessibilityLabel("Reset the canvas pan and zoom to their defaults")
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .padding()
        }
        .onPreferenceChange(NodeSizeKey.self) { nodeSizes = $0 }
        .onAppear {
            if !didConnectDefaults {
                didConnectDefaults = true
                if !loadLayout(),
                   let data = nodes.first(where: { $0.kind == .data }),
                   let transform = nodes.first(where: { $0.kind == .transform }),
                   let result = nodes.first(where: { $0.kind == .result }) {
                    connections = [
                        FloConnection(sourceID: data.id, targetID: transform.id),
                        FloConnection(sourceID: transform.id, targetID: result.id)
                    ]
                }
            }
            reloadFileContents()
            evaluate()
            syncFileWatchers()
            installScrollMonitor()
        }
        .onDisappear {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
            reloadWorkItem?.cancel()
            reloadWorkItem = nil
            for watcher in fileWatchers.values { watcher.stop() }
            fileWatchers = [:]
        }
    }

    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            let app = NSApplication.shared
            guard let window = event.window ?? app.keyWindow ?? app.mainWindow ?? app.windows.first,
                  let contentView = window.contentView else { return event }
            let windowPoint = event.locationInWindow
            if let hitView = contentView.hitTest(windowPoint), isInsideScrollView(hitView) {
                return event
            }
            let point = CGPoint(x: windowPoint.x, y: contentView.bounds.height - windowPoint.y)
            let delta = event.scrollingDeltaY
            guard abs(delta) > 0.001 else { return event }
            let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.006 : 0.05
            let newScale = min(max(scale * exp(delta * sensitivity), 0.25), 3.0)
            let ratio = newScale / scale
            canvasOffset = CGSize(
                width: point.x - (point.x - canvasOffset.width) * ratio,
                height: point.y - (point.y - canvasOffset.height) * ratio
            )
            scale = newScale
            lastScale = newScale
            saveLayout()
            return nil
        }
    }

    private func isInsideScrollView(_ view: NSView) -> Bool {
        var current: NSView? = view
        while let candidate = current {
            if candidate is NSScrollView { return true }
            current = candidate.superview
        }
        return false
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

    private var connectionCanvas: some View {
        Canvas { context, _ in
            for connection in connections {
                guard let start = portPosition(nodeID: connection.sourceID, isOutput: true),
                      let end = portPosition(nodeID: connection.targetID, isOutput: false) else { continue }
                drawConnection(in: &context, from: start, to: end, dashed: false)
            }
            if let pending = pendingConnection, let start = portPosition(nodeID: pending.sourceID, isOutput: true) {
                drawConnection(in: &context, from: start, to: pending.endPoint, dashed: true)
            }
        }
        .allowsHitTesting(false)
    }

    private func drawConnection(in context: inout GraphicsContext, from start: CGPoint, to end: CGPoint, dashed: Bool) {
        let dx = max(60, abs(end.x - start.x) * 0.4)
        let control1 = CGPoint(x: start.x + dx, y: start.y)
        let control2 = CGPoint(x: end.x - dx, y: end.y)
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: control1, control2: control2)
        let color: Color = dashed ? .orange : .accentColor
        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: dashed ? [6, 4] : [])
        )

        let vx = end.x - control2.x
        let vy = end.y - control2.y
        let length = max(1, hypot(vx, vy))
        let ux = vx / length
        let uy = vy / length
        let headLength: CGFloat = 10
        var arrow = Path()
        arrow.move(to: end)
        arrow.addLine(to: CGPoint(x: end.x - ux * headLength - uy * headLength * 0.55, y: end.y - uy * headLength + ux * headLength * 0.55))
        arrow.addLine(to: CGPoint(x: end.x - ux * headLength + uy * headLength * 0.55, y: end.y - uy * headLength - ux * headLength * 0.55))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(color))
    }

    private func portPosition(nodeID: UUID, isOutput: Bool) -> CGPoint? {
        guard let node = nodes.first(where: { $0.id == nodeID }) else { return nil }
        let center = screenPoint(forWorld: node.position)
        return CGPoint(
            x: center.x + (isOutput ? nodeWidth / 2 : -nodeWidth / 2) * scale,
            y: center.y
        )
    }

    private func cardFrame(for node: FloNode) -> CGRect? {
        guard let size = nodeSizes[node.id] else { return nil }
        let center = screenPoint(forWorld: node.position)
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    private func screenPoint(forWorld point: CGPoint) -> CGPoint {
        CGPoint(
            x: point.x * scale + canvasOffset.width + dragOffset.width,
            y: point.y * scale + canvasOffset.height + dragOffset.height
        )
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
                saveLayout()
            }
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 0.4), 2.5)
            }
            .onEnded { _ in
                lastScale = scale
                saveLayout()
            }
    }

    private func incomingLinks(for nodeID: UUID) -> [IncomingLink] {
        connections
            .filter { $0.targetID == nodeID }
            .map { connection in
                let sourceTitle = nodes.first(where: { $0.id == connection.sourceID })?.title ?? "node"
                return IncomingLink(id: connection.id, label: "Disconnect \(sourceTitle)")
            }
    }

    private func addNode(kind: FloNodeKind) {
        let rightmost = nodes.max { $0.position.x < $1.position.x }
        let worldPoint = CGPoint(
            x: (rightmost?.position.x ?? 150) + nodeWidth + nodeSpacing,
            y: rightmost?.position.y ?? 300
        )
        let node = FloNode(
            position: worldPoint,
            title: kind.rawValue,
            kind: kind,
            fileURL: kind.defaultFileURL,
            dict: nil,
            outputDict: nil,
            outputText: ""
        )
        nodes.append(node)
        reloadFileContents()
        syncFileWatchers()
        evaluate()
        saveLayout()
    }

    private func delete(node: FloNode) {
        nodes.removeAll { $0.id == node.id }
        connections.removeAll { $0.sourceID == node.id || $0.targetID == node.id }
        syncFileWatchers()
        evaluate()
        saveLayout()
    }

    private func saveLayout() {
        LayoutStore.save(
            SavedLayout(
                nodes: nodes.map {
                    SavedLayout.Node(
                        id: $0.id,
                        kind: $0.kind.rawValue,
                        x: Double($0.position.x),
                        y: Double($0.position.y),
                        filePath: $0.fileURL?.path
                    )
                },
                connections: connections.map { SavedLayout.Connection(sourceID: $0.sourceID, targetID: $0.targetID) },
                offsetWidth: Double(canvasOffset.width),
                offsetHeight: Double(canvasOffset.height),
                scale: Double(scale)
            )
        )
    }

    private func loadLayout() -> Bool {
        guard let snapshot = LayoutStore.load() else { return false }
        let restoredNodes: [FloNode] = snapshot.nodes.compactMap { saved in
            guard let kind = FloNodeKind(rawValue: saved.kind) else { return nil }
            return FloNode(
                id: saved.id,
                position: CGPoint(x: saved.x, y: saved.y),
                title: kind.rawValue,
                kind: kind,
                fileURL: saved.filePath.map { URL(fileURLWithPath: $0) } ?? kind.defaultFileURL,
                dict: nil,
                outputDict: nil,
                outputText: ""
            )
        }
        guard !restoredNodes.isEmpty else { return false }
        let validIDs = Set(restoredNodes.map(\.id))
        let kindsByID = Dictionary(uniqueKeysWithValues: restoredNodes.map { ($0.id, $0.kind) })
        var filtered: [FloConnection] = []
        for saved in snapshot.connections {
            guard validIDs.contains(saved.sourceID), validIDs.contains(saved.targetID) else { continue }
            guard let sourceKind = kindsByID[saved.sourceID], let targetKind = kindsByID[saved.targetID],
                  sourceKind != .result, targetKind != .data, saved.sourceID != saved.targetID else { continue }
            filtered.removeAll { $0.sourceID == saved.sourceID && $0.targetID != saved.targetID }
            filtered.removeAll { $0.targetID == saved.targetID && $0.sourceID != saved.sourceID }
            guard !filtered.contains(where: { $0.sourceID == saved.sourceID && $0.targetID == saved.targetID }) else { continue }
            filtered.append(FloConnection(sourceID: saved.sourceID, targetID: saved.targetID))
        }
        nodes = restoredNodes
        connections = filtered
        canvasOffset = CGSize(width: snapshot.offsetWidth, height: snapshot.offsetHeight)
        dragOffset = .zero
        scale = min(max(CGFloat(snapshot.scale), 0.25), 3.0)
        lastScale = scale
        return true
    }

    private func reloadFileContents() {
        for index in nodes.indices {
            guard let url = nodes[index].fileURL else { continue }
            if let dict = DictLoader.load(url: url) {
                nodes[index].dict = dict
            } else {
                nodes[index].dict = nil
                nodes[index].outputText = "Error: Failed to load \(url.lastPathComponent)"
            }
        }
    }

    private func syncFileWatchers(restartAll: Bool = false) {
        let desiredPaths = Set(nodes.compactMap { $0.fileURL?.standardizedFileURL.path })
        for key in fileWatchers.keys where !desiredPaths.contains(key) {
            fileWatchers[key]?.stop()
            fileWatchers.removeValue(forKey: key)
        }
        if restartAll {
            for watcher in fileWatchers.values { watcher.stop() }
            fileWatchers = [:]
        }
        for node in nodes {
            guard let url = node.fileURL?.standardizedFileURL else { continue }
            let key = url.path
            guard fileWatchers[key] == nil else { continue }
            fileWatchers[key] = NodeFileWatcher(url: url) {
                scheduleFileReload()
            }
        }
    }

    private func scheduleFileReload() {
        reloadWorkItem?.cancel()
        let item = DispatchWorkItem {
            syncFileWatchers(restartAll: true)
            reloadFileContents()
            evaluate()
        }
        reloadWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    private func chooseFile(for nodeID: UUID) {
        let currentURL = nodes.first(where: { $0.id == nodeID })?.fileURL
        NodeFileActions.chooseFile(currentURL: currentURL) { url in
            guard let index = nodes.firstIndex(where: { $0.id == nodeID }) else { return }
            nodes[index].fileURL = url
            if let dict = DictLoader.load(url: url) {
                nodes[index].dict = dict
                nodes[index].outputText = ""
            } else {
                nodes[index].dict = nil
                nodes[index].outputText = "Error: Failed to load \(url.lastPathComponent)"
            }
            syncFileWatchers()
            evaluate()
            saveLayout()
        }
    }

    private func editFile(for nodeID: UUID) {
        guard let url = nodes.first(where: { $0.id == nodeID })?.fileURL else { return }
        NodeFileActions.editFile(at: url)
    }

    private func moveNode(_ id: UUID, translation: CGSize) {
        guard let index = nodes.firstIndex(where: { $0.id == id }) else { return }
        let dx = (translation.width - lastNodeDragTranslation.width) / max(scale, 0.01)
        let dy = (translation.height - lastNodeDragTranslation.height) / max(scale, 0.01)
        nodes[index].position.x += dx
        nodes[index].position.y += dy
        lastNodeDragTranslation = translation
    }

    private func finishConnection(from sourceID: UUID, at location: CGPoint) {
        defer { pendingConnection = nil }
        guard let target = nodes.last(where: { node in
            guard node.id != sourceID, node.kind != .data, let frame = cardFrame(for: node) else { return false }
            return frame.insetBy(dx: -10, dy: -10).contains(location)
        }) else {
            connections.removeAll { $0.sourceID == sourceID }
            evaluate()
            saveLayout()
            return
        }
        connect(sourceID: sourceID, targetID: target.id)
    }

    private func connect(sourceID: UUID, targetID: UUID) {
        guard sourceID != targetID else { return }
        guard let source = nodes.first(where: { $0.id == sourceID }),
              let target = nodes.first(where: { $0.id == targetID }),
              source.kind != .result, target.kind != .data else { return }
        connections.removeAll { $0.sourceID == sourceID && $0.targetID != targetID }
        connections.removeAll { $0.targetID == targetID && $0.sourceID != sourceID }
        guard !connections.contains(where: { $0.sourceID == sourceID && $0.targetID == targetID }) else { return }
        connections.append(FloConnection(sourceID: sourceID, targetID: targetID))
        evaluate()
        saveLayout()
    }

    private func disconnect(_ connectionID: UUID) {
        connections.removeAll { $0.id == connectionID }
        evaluate()
        saveLayout()
    }

    private func evaluate() {
        let validIDs = Set(nodes.map(\.id))
        let activeConnections = connections.filter { validIDs.contains($0.sourceID) && validIDs.contains($0.targetID) }
        let incoming = Dictionary(grouping: activeConnections, by: \.targetID).mapValues { $0.map(\.sourceID) }

        var inDegree = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        for connection in activeConnections {
            inDegree[connection.targetID, default: 0] += 1
        }
        var queue = nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)
        var order: [UUID] = []
        while !queue.isEmpty {
            let id = queue.removeFirst()
            order.append(id)
            for next in activeConnections.filter({ $0.sourceID == id }).map(\.targetID) {
                inDegree[next, default: 0] -= 1
                if inDegree[next] == 0 {
                    queue.append(next)
                }
            }
        }
        for node in nodes where !order.contains(node.id) {
            order.append(node.id)
        }

        var outputs: [UUID: vops.DictG] = [:]
        for id in order {
            guard let index = nodes.firstIndex(where: { $0.id == id }) else { continue }
            switch nodes[index].kind {
            case .data:
                if let dict = nodes[index].dict {
                    outputs[id] = dict
                    nodes[index].outputDict = dict
                    nodes[index].outputText = ""
                } else {
                    nodes[index].outputDict = nil
                    if nodes[index].outputText.isEmpty, nodes[index].fileURL != nil {
                        nodes[index].outputText = "Error: Failed to load \(nodes[index].fileName)"
                    }
                }
            case .transform:
                guard let transform = nodes[index].dict else {
                    nodes[index].outputDict = nil
                    nodes[index].outputText = "Error: No transform loaded"
                    continue
                }
                let input = incoming[id]?.lazy.compactMap { outputs[$0] }.first
                let outcome = runTransform(transform: transform, input: input)
                if let result = outcome.dict {
                    nodes[index].outputDict = result
                    nodes[index].outputText = DictLoader.toText(result)
                    outputs[id] = result
                } else {
                    nodes[index].outputDict = nil
                    nodes[index].outputText = outcome.error ?? "Error: No result"
                }
            case .result:
                let sourceIDs = incoming[id] ?? []
                var texts: [String] = []
                var lastDict: vops.DictG?
                for sourceID in sourceIDs {
                    if let out = outputs[sourceID] {
                        texts.append(DictLoader.toText(out))
                        lastDict = out
                    } else if let sourceIndex = nodes.firstIndex(where: { $0.id == sourceID }) {
                        let text = nodes[sourceIndex].outputText
                        if !text.isEmpty {
                            texts.append(text)
                        }
                    }
                }
                nodes[index].outputDict = lastDict
                nodes[index].outputText = texts.joined(separator: "\n")
                if let lastDict {
                    outputs[id] = lastDict
                }
            }
        }
    }
}
