import Foundation
import SwiftData

@Model final class SavedAttempt {
  @Attribute(.unique) var id: UUID
  var payload: Data
  init(id: UUID, payload: Data) {
    self.id = id
    self.payload = payload
  }
}

@MainActor @Observable final class LessonStore {
  private var database: ModelContainer?
  private var context: ModelContext? { database?.mainContext }
  private(set) var history = [Lesson]()
  private(set) var failed = false
  init() {
    do {
      var configuration = ModelConfiguration()
      #if DEBUG
        if CommandLine.arguments.contains("-isolated") {
          if let id = UUID(
            uuidString: ProcessInfo.processInfo.environment["EASYSTEP_TEST_STORE"] ?? "")
          {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(
              id.uuidString + ".store")
            configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
          } else {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true)
          }
        }
      #endif
      database = try ModelContainer(for: SavedAttempt.self, configurations: configuration)
      guard let context else { throw CocoaError(.fileReadUnknown) }
      context.autosaveEnabled = false
      for row in try context.fetch(FetchDescriptor<SavedAttempt>()) {
        var value = try JSONDecoder().decode(Lesson.self, from: row.payload)
        if value.end == .active {
          value.end = .interrupted
          row.payload = try JSONEncoder().encode(value)
        }
        history.append(value)
      }
      history.sort { $0.date > $1.date }
      try context.save()
      #if DEBUG
        if DebugFixture.current == .statistics && history.isEmpty {
          for sample in DebugFixture.historyExamples() { write(sample) }
        }
      #endif
    } catch { failed = true }
  }
  func write(_ a: Lesson) {
    guard let context else {
      failed = true
      return
    }
    let uid = a.id
    do {
      let query = FetchDescriptor<SavedAttempt>(predicate: #Predicate { $0.id == uid })
      let data = try JSONEncoder().encode(a)
      if let row = try context.fetch(query).first {
        row.payload = data
      } else {
        context.insert(SavedAttempt(id: uid, payload: data))
      }
      #if DEBUG
        if DebugFixture.current == .saveFailure && a.end != .active {
          throw CocoaError(.fileWriteOutOfSpace)
        }
      #endif
      try context.save()
      if a.end != .active {
        history.removeAll { $0.id == uid }
        history.insert(a, at: 0)
      }
      failed = false
    } catch {
      context.rollback()
      failed = true
    }
  }
  func clear() {
    guard let context else {
      failed = true
      return
    }
    do {
      for entry in try context.fetch(FetchDescriptor<SavedAttempt>()) { context.delete(entry) }
      try context.save()
      history = []
      failed = false
    } catch {
      context.rollback()
      failed = true
    }
  }
}
