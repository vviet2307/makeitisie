import Foundation
import MakeitisieCore
import Observation
import UIKit

@MainActor
@Observable
final class ProgramDetailViewModel {
    let program: Program
    private(set) var exportFile: ProgramExportFile?
    private(set) var weightUnit: WeightUnit = .kg
    /// Incremented after a successful copy or activation; drives haptics.
    private(set) var feedbackCount = 0
    var errorAlert = ErrorAlert()

    private let programs: ProgramRepository
    private let transfer: ProgramTransferService
    private let settings: SettingsRepository

    init(program: Program, services: AppServices) {
        self.program = program
        self.programs = services.programs
        self.transfer = services.programTransfer
        self.settings = services.settings
    }

    /// Rebuilt on every appearance so the export always reflects the latest edits.
    func load() {
        do {
            weightUnit = try settings.current().weightUnit
            let data = try transfer.exportData(for: program)
            exportFile = ProgramExportFile(programName: program.name, data: data)
        } catch {
            exportFile = nil
            errorAlert.show(error)
        }
    }

    func copyJSONToPasteboard() {
        guard let exportFile else { return }
        UIPasteboard.general.string = exportFile.jsonText
        feedbackCount += 1
    }

    func makeActive() {
        do {
            try programs.setActive(program)
            feedbackCount += 1
        } catch {
            errorAlert.show(error)
        }
    }

    func incrementText(for planned: PlannedExercise) -> String {
        "+\(WeightFormatter.string(fromKilograms: planned.loadIncrementKg, unit: weightUnit))"
    }
}
