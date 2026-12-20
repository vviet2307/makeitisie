import Foundation
import Testing
@testable import MakeitisieCore

@Suite("ProgramDocumentCodec")
struct ProgramDocumentCodecTests {
    private let minimalJSON = """
    {
      "format": "makeitisie.program",
      "schemaVersion": 1,
      "name": "  Minimal  ",
      "days": [
        {
          "name": "Full Body",
          "exercises": [
            {
              "name": "Back Squat",
              "primaryMuscle": "quads",
              "category": "heavyCompound",
              "sets": 3,
              "repRange": { "min": 5, "max": 8 }
            },
            {
              "name": "Lateral Raise",
              "primaryMuscle": "shoulders",
              "category": "isolation",
              "sets": 2,
              "repRange": { "min": 12, "max": 15 }
            }
          ]
        }
      ]
    }
    """

    @Test("Seed program survives an encode/decode round trip unchanged")
    func seedRoundTrip() throws {
        let data = try ProgramDocumentCodec.encode(DefaultProgram.document)
        let decoded = try ProgramDocumentCodec.decode(data)
        #expect(decoded == DefaultProgram.document)
    }

    @Test("Optional fields fall back to evidence-based defaults")
    func minimalDocumentUsesDefaults() throws {
        let document = try ProgramDocumentCodec.decode(Data(minimalJSON.utf8))
        let defaults = TrainingDefaults.evidenceBased

        #expect(document.name == "Minimal")
        let squat = try #require(document.days.first?.exercises.first)
        #expect(squat.resolvedEquipment == .other)
        #expect(squat.resolvedRestRange(using: defaults) == RestRange(min: 120, target: 180, max: 240))
        #expect(squat.resolvedLoadIncrementKg(using: defaults) == 5)

        let raise = try #require(document.days.first?.exercises.last)
        #expect(raise.resolvedRestRange(using: defaults) == RestRange(min: 60, target: 90, max: 120))
        #expect(raise.resolvedLoadIncrementKg(using: defaults) == 2.5)

        #expect(document.days.first?.resolvedMuscleGroups == [.quads, .shoulders])
    }

    @Test("Exports write every optional field explicitly")
    func exportIsExplicit() throws {
        let document = try ProgramDocumentCodec.decode(Data(minimalJSON.utf8))
        var explicit = document
        explicit.days = document.days.map { day in
            var day = day
            day.muscleGroups = day.resolvedMuscleGroups
            day.exercises = day.exercises.map { exercise in
                var exercise = exercise
                exercise.equipment = exercise.resolvedEquipment
                exercise.restSeconds = exercise.resolvedRestRange(using: .evidenceBased)
                exercise.loadIncrementKg = exercise.resolvedLoadIncrementKg(using: .evidenceBased)
                return exercise
            }
            return day
        }
        let json = try #require(String(data: ProgramDocumentCodec.encode(explicit), encoding: .utf8))
        #expect(json.contains("\"restSeconds\""))
        #expect(json.contains("\"loadIncrementKg\""))
        #expect(json.contains("\"muscleGroups\""))
        #expect(json.contains("\"format\" : \"makeitisie.program\""))
    }

    @Test("Empty data is rejected")
    func emptyData() {
        #expect(throws: ProgramTransferError.empty) {
            try ProgramDocumentCodec.decode(Data())
        }
    }

    @Test("Oversized data is rejected before parsing")
    func tooLarge() {
        let data = Data(repeating: 0x20, count: ProgramDocumentCodec.maximumByteCount + 1)
        #expect(throws: ProgramTransferError.tooLarge(
            byteCount: data.count,
            limit: ProgramDocumentCodec.maximumByteCount
        )) {
            try ProgramDocumentCodec.decode(data)
        }
    }

    @Test("Malformed JSON reports invalidJSON")
    func malformedJSON() {
        do {
            _ = try ProgramDocumentCodec.decode(Data("{ \"format\": ".utf8))
            Issue.record("Expected an error")
        } catch let error as ProgramTransferError {
            guard case .invalidJSON = error else {
                Issue.record("Unexpected error \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected error type \(error)")
        }
    }

    @Test("JSON without the format marker is not a program", arguments: [
        #"{ "name": "x" }"#,
        #"{ "format": "something.else", "schemaVersion": 1 }"#,
        #"[1, 2, 3]"#,
        #"{ "format": 42 }"#,
    ])
    func unrecognizedFormat(json: String) {
        #expect(throws: ProgramTransferError.unrecognizedFormat) {
            try ProgramDocumentCodec.decode(Data(json.utf8))
        }
    }

    @Test("Newer schema versions are rejected with a clear error")
    func newerVersion() {
        let json = #"{ "format": "makeitisie.program", "schemaVersion": 7, "name": "x", "days": [] }"#
        #expect(throws: ProgramTransferError.unsupportedSchemaVersion(found: 7, supported: 1)) {
            try ProgramDocumentCodec.decode(Data(json.utf8))
        }
    }

    @Test("Missing schemaVersion is reported")
    func missingVersion() {
        let json = #"{ "format": "makeitisie.program", "name": "x", "days": [] }"#
        #expect(throws: ProgramTransferError.schemaMismatch(path: "schemaVersion", message: "Missing required field.")) {
            try ProgramDocumentCodec.decode(Data(json.utf8))
        }
    }

    @Test("Unknown enum values report the path and the allowed values")
    func unknownEnumValue() throws {
        let json = minimalJSON.replacingOccurrences(of: "\"heavyCompound\"", with: "\"compound\"")
        do {
            _ = try ProgramDocumentCodec.decode(Data(json.utf8))
            Issue.record("Expected an error")
        } catch let ProgramTransferError.schemaMismatch(path, message) {
            #expect(path == "days[0].exercises[0].category")
            #expect(message.contains("heavyCompound, accessoryCompound, isolation"))
        }
    }

    @Test("Missing required fields report their path")
    func missingField() throws {
        let json = minimalJSON.replacingOccurrences(of: "\"sets\": 2,", with: "")
        do {
            _ = try ProgramDocumentCodec.decode(Data(json.utf8))
            Issue.record("Expected an error")
        } catch let ProgramTransferError.schemaMismatch(path, message) {
            #expect(path == "days[0].exercises[1].sets")
            #expect(message == "Missing required field.")
        }
    }

    @Test("Wrong value types are reported")
    func typeMismatch() throws {
        let json = minimalJSON.replacingOccurrences(of: "\"sets\": 3", with: "\"sets\": \"three\"")
        do {
            _ = try ProgramDocumentCodec.decode(Data(json.utf8))
            Issue.record("Expected an error")
        } catch let ProgramTransferError.schemaMismatch(path, message) {
            #expect(path == "days[0].exercises[0].sets")
            #expect(message == "Expected a whole number.")
        }
    }

    @Test("Semantic problems surface as validationFailed")
    func validationFailure() throws {
        let json = minimalJSON.replacingOccurrences(of: "\"sets\": 3", with: "\"sets\": 0")
        do {
            _ = try ProgramDocumentCodec.decode(Data(json.utf8))
            Issue.record("Expected an error")
        } catch let ProgramTransferError.validationFailed(issues) {
            #expect(issues.map(\.path) == ["days[0].exercises[0].sets"])
        }
    }

    @Test("Pasted text from an AI chat is unwrapped and decoded")
    func pastedFromChat() throws {
        let pasted = """
        Here's your program:

        ```json
        \(minimalJSON)
        ```

        Let me know if you'd like changes!
        """
        let document = try ProgramDocumentCodec.decode(text: pasted)
        #expect(document.name == "Minimal")
    }

    @Test("Typographic quotes from Notes/Messages are repaired")
    func typographicQuotes() throws {
        let curly = minimalJSON
            .replacingOccurrences(of: "\"", with: "\u{201C}")
        let document = try ProgramDocumentCodec.decode(text: curly)
        #expect(document.exerciseCount == 2)
    }

    @Test("Error descriptions are user-facing")
    func errorDescriptions() {
        let issues = [ProgramValidationIssue(path: "days[0].name", message: "Too long.")]
        let error = ProgramTransferError.validationFailed(issues)
        #expect(error.errorDescription == "The program has 1 problem.")
        #expect(error.recoverySuggestion == "days[0].name: Too long.")
        #expect(ProgramTransferError.unsupportedSchemaVersion(found: 2, supported: 1).errorDescription?
            .contains("version 2") == true)
    }
}
