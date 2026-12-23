import Foundation
import SwiftData

enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Row.self, Device.self] }

    @Model final class Row {
        var key: String = ""
        var edited: Date = Date()
        @Attribute(.externalStorage) var payload: Data?
        init(key: String) { self.key = key }
    }
    @Model final class Device {
        var payload: Data?
        init() {}
    }
}

enum Migrations: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

actor Database: Repository {
    private let cloudID: String?
    private let ephemeral: Bool
    private let directory: URL?
    private var container: ModelContainer?

    init(cloudID: String? = nil, ephemeral: Bool = false, directory: URL? = nil) {
        self.directory = directory
        self.cloudID = cloudID
        self.ephemeral = ephemeral
    }

    private func context() throws -> ModelContext {
        if let container { return ModelContext(container) }
        let schema = Schema(versionedSchema: SchemaV1.self)
        func config(_ name: String, _ schema: Schema, cloud: String? = nil) -> ModelConfiguration {
            if let directory {
                return ModelConfiguration(
                    name, schema: schema, url: directory.appending(path: name + ".store"),
                    cloudKitDatabase: .none)
            }
            return ModelConfiguration(
                name, schema: schema, isStoredInMemoryOnly: ephemeral, groupContainer: .none,
                cloudKitDatabase: cloud.map { .private($0) } ?? .none)
        }
        let content = config("Planner", Schema([SchemaV1.Row.self]), cloud: cloudID)
        let privateData = config("Device", Schema([SchemaV1.Device.self]))
        let store = try ModelContainer(
            for: schema, migrationPlan: Migrations.self, configurations: [content, privateData])
        container = store
        return ModelContext(store)
    }

    private func rows(_ context: ModelContext) throws -> [String: SchemaV1.Row] {
        let fetched = try context.fetch(FetchDescriptor<SchemaV1.Row>())
        return Dictionary(fetched.map { ($0.key, $0) }, uniquingKeysWith: { $0.edited > $1.edited ? $0 : $1 })
    }

    func load() throws -> Book {
        let context = try context()
        var book = Book()
        let decoder = JSONDecoder()
        let values = try rows(context)
        for row in values.values {
            guard let data = row.payload else { throw DataIssue.invalid }
            switch try decoder.decode(Record.self, from: data) {
            case .item(let value): book.items.append(value)
            case .category(let value): book.categories.append(value)
            case .tag(let value): book.tags.append(value)
            case .session(let value): book.sessions.append(value)
            }
        }
        if let local = try context.fetch(FetchDescriptor<SchemaV1.Device>()).first?.payload {
            let device = try decoder.decode(DeviceData.self, from: local)
            book.prefs = device.prefs
            book.clock = device.clock
        }
        let ids = Set(book.items.map(\.id))
        let categories = Set(book.categories.map(\.id))
        let tags = Set(book.tags.map(\.id))
        for index in book.items.indices {
            if let id = book.items[index].category, !categories.contains(id) { book.items[index].category = nil }
            book.items[index].tags.removeAll { !tags.contains($0) }
            if let id = book.items[index].task.goalID, !ids.contains(id) { book.items[index].task.goalID = nil }
        }
        if let id = book.clock.taskID, !ids.contains(id) { book.clock.taskID = nil }
        book.items.sort { $0.created < $1.created }
        book.categories.sort { $0.name < $1.name }
        book.tags.sort { $0.name < $1.name }
        book.sessions.sort { $0.finish < $1.finish }
        try book.validate()
        return book
    }

    func save(_ book: Book, since baseline: Book, replacing: Bool = false) throws {
        try book.validate()
        let previous = Record.index(baseline)
        let context = try context()
        context.autosaveEnabled = false
        let target = Record.index(book)
        let encoder = JSONEncoder()
        let all = try context.fetch(FetchDescriptor<SchemaV1.Row>())
        var existing = Dictionary(all.map { ($0.key, $0) }, uniquingKeysWith: { a, b in a.edited > b.edited ? a : b })
        let keys = replacing ? Set(existing.keys).union(target.keys) : Set(previous.keys).union(target.keys)
        for key in keys where replacing || previous[key] != target[key] {
            if !replacing {
                // Compare against the exact revision the editor saw, even if a remote refresh raced this write.
                try Record.verifyWrite(existing: existing[key]?.payload, previous: previous[key], target: target[key])
            }
            if let record = target[key] {
                let row = existing[key] ?? SchemaV1.Row(key: key)
                if existing[key] == nil { context.insert(row) }
                row.payload = try encoder.encode(record)
                row.edited = .now
                existing[key] = row
            } else {
                existing[key] = nil
            }
        }
        for row in all where existing[row.key] !== row { context.delete(row) }
        let device = try context.fetch(FetchDescriptor<SchemaV1.Device>()).first ?? SchemaV1.Device()
        if device.modelContext == nil { context.insert(device) }
        device.payload = try encoder.encode(DeviceData(prefs: book.prefs, clock: book.clock))
        try context.save()
    }
}
