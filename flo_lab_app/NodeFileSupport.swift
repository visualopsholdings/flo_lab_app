import Foundation
import AppKit
import UniformTypeIdentifiers
import Darwin

final class NodeFileWatcher {
    private let url: URL
    private let onChange: () -> Void
    private var source: DispatchSourceFileSystemObject?

    init(url: URL, onChange: @escaping () -> Void) {
        self.url = url
        self.onChange = onChange
        start()
    }

    deinit {
        stop()
    }

    func start() {
        stop()
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .attrib],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.onChange()
        }
        source.setCancelHandler {
            close(fd)
        }
        self.source = source
        source.resume()
    }

    func stop() {
        source?.cancel()
        source = nil
    }
}

enum NodeFileActions {
    static func readContents(_ url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    static func chooseFile(currentURL: URL?, completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.json]
        if let currentURL {
            panel.directoryURL = currentURL.deletingLastPathComponent()
        }
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }

    static func editFile(at url: URL) {
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser

        var candidates: [URL] = [
            URL(fileURLWithPath: "/Applications/dict_edit_app.app"),
            home.appendingPathComponent("Dev/dict_edit_app/dist/dict_edit_app.app"),
            URL(fileURLWithPath: "/Applications/Utilities/dict_edit_app.app")
        ]
        let derived = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        if let entries = try? fileManager.contentsOfDirectory(at: derived, includingPropertiesForKeys: nil) {
            for entry in entries where entry.lastPathComponent.hasPrefix("dict_edit_app-") {
                candidates.append(entry.appendingPathComponent("Build/Products/Debug/dict_edit_app.app"))
            }
        }

        let appURL = candidates.first(where: { fileManager.fileExists(atPath: $0.path) })
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "devplaceholder.D1CTEDIT.dict-edit-app")

        guard let appURL else {
            NSWorkspace.shared.open(url)
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: configuration) { _, error in
            if error != nil {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

enum LayoutStore {
    static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".flo_lab_layout.json")
    }

    static func save(_ snapshot: SavedLayout) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }

    static func load() -> SavedLayout? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(SavedLayout.self, from: data)
    }
}
