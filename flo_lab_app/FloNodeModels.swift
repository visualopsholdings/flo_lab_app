import SwiftUI

enum FloNodeKind: String, CaseIterable {
    case data
    case transform
    case result

    var defaultFileURL: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .data:
            return home.appendingPathComponent("Dev/flo/test/hello.json")
        case .transform:
            return home.appendingPathComponent("Dev/flo/test/hello-t.json")
        case .result:
            return nil
        }
    }
}

struct FloNode: Identifiable {
    var id: UUID = UUID()
    var position: CGPoint
    var title: String
    var kind: FloNodeKind
    var fileURL: URL?
    var dict: vops.DictG?
    var outputDict: vops.DictG?
    var outputText: String

    var fileName: String {
        fileURL?.lastPathComponent ?? "No file selected"
    }
}

struct FloConnection: Identifiable {
    let id: UUID = UUID()
    let sourceID: UUID
    let targetID: UUID
}

struct IncomingLink: Identifiable {
    let id: UUID
    let label: String
}

struct SavedLayout: Codable {
    struct Node: Codable {
        let id: UUID
        let kind: String
        let x: Double
        let y: Double
        let filePath: String?
    }
    struct Connection: Codable {
        let sourceID: UUID
        let targetID: UUID
    }
    let nodes: [Node]
    let connections: [Connection]
    let offsetWidth: Double
    let offsetHeight: Double
    let scale: Double
}

struct NodeSizeKey: PreferenceKey {
    static let defaultValue: [UUID: CGSize] = [:]
    static func reduce(value: inout [UUID: CGSize], nextValue: () -> [UUID: CGSize]) {
        value.merge(nextValue()) { _, new in new }
    }
}
