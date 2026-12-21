import MakeitisieCore
import SwiftUI
import Testing
@testable import Makeitisie

/// The shared rules behind the polish: one haptic per kind of event, the
/// accessibility layout switch, rest words beside rest colours and the
/// chart descriptions VoiceOver plays.
@MainActor
@Suite("Design system")
struct DesignSystemTests {
    @Test("Haptics: each kind of event has one feel")
    func hapticRulebook() {
        #expect(Haptic.success.feedback == .success)
        #expect(Haptic.selection.feedback == .selection)
        #expect(Haptic.delete.feedback == .impact(weight: .medium))
        #expect(Haptic.warning.feedback == .warning)
        #expect(Haptic.error.feedback == .error)
        #expect(Haptic.strongCue.feedback == .impact(weight: .heavy))
        #expect(Haptic.softCue.feedback == .impact(weight: .light))
        // Failures, warnings and deletes never feel like a success.
        let success = Haptic.success.feedback
        #expect(Haptic.allCases.filter { $0.feedback == success } == [.success])
    }

    @Test("Haptics: an alert or notice plays as it appears, not as it goes")
    func turnedOn() {
        #expect(Haptic.turnedOn(false, true))
        #expect(!Haptic.turnedOn(true, false))
        #expect(!Haptic.turnedOn(true, true))
        #expect(!Haptic.turnedOn(false, false))
    }

    @Test("Layout: accessibility sizes stack, use one column and let labels wrap")
    func accessibilityLayout() {
        for size in DynamicTypeSize.allCases {
            let isLarge = size.isAccessibilitySize
            #expect(Theme.Layout.isAccessibilityLayout(size) == isLarge)
            #expect(Theme.Layout.columns(3, for: size) == (isLarge ? 1 : 3))
            #expect(Theme.Layout.lineLimit(2, for: size) == (isLarge ? nil : 2))
        }
        // The largest regular size keeps the side-by-side layout.
        #expect(!Theme.Layout.isAccessibilityLayout(.xxxLarge))
        #expect(Theme.Layout.isAccessibilityLayout(.accessibility1))
        #expect(Theme.Layout.columns(0, for: .large) == 1)
    }

    @Test("Logged rest: a word beside the colour for short and long rests")
    func restNotes() {
        #expect(RestStatus.under.loggedNote == "short")
        #expect(RestStatus.inRange.loggedNote == nil)
        #expect(RestStatus.over.loggedNote == "long")
    }

    @Test("Chart descriptions: the value axis spans the data; an empty chart gets 0…1")
    func chartRange() {
        #expect(DateChartDescriptor.range(of: [82.4, 80.1, 83]) == 80.1...83)
        #expect(DateChartDescriptor.range(of: [5]) == 5...5)
        #expect(DateChartDescriptor.range(of: []) == 0...1)
    }
}
