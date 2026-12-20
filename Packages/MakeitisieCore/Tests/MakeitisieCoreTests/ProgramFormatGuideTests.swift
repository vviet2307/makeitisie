import Foundation
import Testing
@testable import MakeitisieCore

@Suite("ProgramFormatGuide")
struct ProgramFormatGuideTests {
    @Test("The example in the AI prompt imports cleanly")
    func exampleIsValid() throws {
        #expect(ProgramDocumentValidator.validate(ProgramFormatGuide.example).isEmpty)
        let document = try ProgramDocumentCodec.decode(text: ProgramFormatGuide.aiPrompt)
        #expect(document == ProgramFormatGuide.example)
    }

    @Test("The prompt lists every allowed enum value")
    func listsEnumValues() {
        let prompt = ProgramFormatGuide.aiPrompt
        for value in MuscleGroup.allCases.map(\.rawValue)
            + Equipment.allCases.map(\.rawValue)
            + ExerciseCategory.allCases.map(\.rawValue) {
            #expect(prompt.contains(value), "\(value) missing from prompt")
        }
    }

    @Test("The prompt states the current format marker and version")
    func header() {
        let prompt = ProgramFormatGuide.aiPrompt
        #expect(prompt.contains("\"format\": \"makeitisie.program\""))
        #expect(prompt.contains("\"schemaVersion\": 1"))
        #expect(prompt.contains("2:00–4:00"))
    }
}
