import Testing
@testable import Makeitisie

@Suite("Program export file names")
struct ProgramExportFileTests {
    @Test("Unsafe characters are replaced", arguments: [
        ("Upper/Lower 4-Day", "Upper-Lower 4-Day.json"),
        ("PPL: Week 1", "PPL- Week 1.json"),
        ("  Plain  ", "Plain.json"),
        ("///", "Program.json"),
        ("", "Program.json"),
    ])
    func fileNames(name: String, expected: String) {
        #expect(ProgramExportFile.fileName(for: name) == expected)
    }

    @Test("Long names are truncated")
    func longName() {
        let name = String(repeating: "a", count: 200)
        #expect(ProgramExportFile.fileName(for: name).count == 60 + ".json".count)
    }
}
