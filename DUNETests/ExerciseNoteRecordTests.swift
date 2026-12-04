import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite("WorkoutNotePolicy")
struct WorkoutNotePolicyTests {
    @Test("Notes trim outer whitespace and preserve internal lines")
    func trimsWhitespace() {
        #expect(WorkoutNotePolicy.normalized(" \n 발 위치\n 천천히 \n ") == "발 위치\n 천천히")
        #expect(WorkoutNotePolicy.normalized(" \n\t ").isEmpty)
    }

    @Test("The limit counts complete Unicode characters")
    func limitsUnicodeCharacters() {
        let character = "👨‍👩‍👧‍👦"
        let note = WorkoutNotePolicy.normalized(String(repeating: character, count: 501))
        #expect(note.count == 500)
        #expect(note == String(repeating: character, count: 500))
        let clippedAtSpace = WorkoutNotePolicy.normalized(String(repeating: "a", count: 499) + " extra")
        #expect(WorkoutNotePolicy.normalized(clippedAtSpace) == clippedAtSpace)
    }
}

@Suite("ExerciseNoteRecord")
@MainActor
struct ExerciseNoteRecordTests {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: ExerciseNoteRecord.self, configurations: ModelConfiguration(
            isStoredInMemoryOnly: true, cloudKitDatabase: .none
        ))
    }

    @Test("Latest note has deterministic identity ordering and stays exercise-specific")
    func selectsLatestNote() throws {
        let container = try makeContainer()
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let low = ExerciseNoteRecord(exerciseDefinitionID: "squat", text: "First")
        let high = ExerciseNoteRecord(exerciseDefinitionID: "squat", text: "Second")
        low.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        high.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        low.updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        high.updatedAt = low.updatedAt
        let other = ExerciseNoteRecord(exerciseDefinitionID: "bench-press", text: "Other")
        for note in [high, low, other] { context.insert(note) }
        try context.save()
        #expect(try ExerciseNoteRecord.latest(for: "squat", in: context)?.id == high.id)
        low.updatedAt = high.updatedAt.addingTimeInterval(1)
        #expect(try ExerciseNoteRecord.latest(for: "squat", in: context)?.id == low.id)
        #expect(try ExerciseNoteRecord.latest(for: "missing", in: context) == nil)
    }

    @Test("Staging preserves caller rollback and identical text does not dirty the store")
    func stagesChangesAndPreservesNoOp() throws {
        let container = try makeContainer()
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        try ExerciseNoteRecord.set("  Brace before lifting  ", for: "squat", in: context)
        #expect(context.hasChanges)
        try context.save()
        let note = try #require(try ExerciseNoteRecord.latest(for: "squat", in: context))
        let baselineDate = note.updatedAt
        try ExerciseNoteRecord.set("Brace before lifting", for: "squat", in: context)
        #expect(!context.hasChanges)
        #expect(note.updatedAt == baselineDate)
        try ExerciseNoteRecord.set("New guidance", for: "squat", in: context)
        context.rollback()
        #expect(try ExerciseNoteRecord.latest(for: "squat", in: context)?.text == "Brace before lifting")
    }

    @Test("Clearing keeps the newest tombstone even when the clock moves backwards")
    func clearDoesNotExposeOlderDuplicate() throws {
        let container = try makeContainer()
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        let older = ExerciseNoteRecord(exerciseDefinitionID: "squat", text: "Old")
        let newest = ExerciseNoteRecord(exerciseDefinitionID: "squat", text: "New")
        older.updatedAt = Date().addingTimeInterval(100)
        newest.updatedAt = older.updatedAt.addingTimeInterval(1)
        context.insert(older)
        context.insert(newest)
        try context.save()
        try ExerciseNoteRecord.set(" \n ", for: "squat", in: context)
        try context.save()
        let winner = try #require(try ExerciseNoteRecord.latest(for: "squat", in: context))
        #expect(winner.id == newest.id)
        #expect(winner.text.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<ExerciseNoteRecord>()) == 2)
        try ExerciseNoteRecord.set("", for: "unused", in: context)
        #expect(!context.hasChanges)
    }

    @Test("Blank exercise identifiers cannot create notes")
    func rejectsBlankExerciseID() throws {
        let container = try makeContainer()
        defer { withExtendedLifetime(container) {} }
        let context = container.mainContext
        #expect(throws: ExerciseNoteRecord.ValidationError.self) {
            try ExerciseNoteRecord.set("Guidance", for: " \n ", in: context)
        }
        #expect(!context.hasChanges)
    }
}
