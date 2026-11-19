import Testing
import CoreText
@testable import OneShotUI

struct ModelComparisonLegibilityTests {
    @Test func narrowDesktopColumnsFitActualMonospacedCostsAndCounters() {
        var model = UIModelComparisonFixtures.model()
        let height = model.measure(width: 672, viewportWidth: 768)
        model.prepare(
            in: Rect(0, 0, 672, height), viewport: Rect(0, 0, 768, 2000), viewportWidth: 768, at: 0,
            reducedMotion: true)
        let values = Set(["$0.0004", "$0.002", "$0.011", "210", "96", "44"])
        var checked = Set<String>()
        for column in model.columnCommands {
            for command in column {
                guard case .styledText(let rect, let runs, let size, let mono) = command,
                    let text = runs.first?.text, values.contains(text)
                else { continue }
                let line = CTLineCreateWithAttributedString(
                    TextTypography.attributed(runs, size: size, mono: mono))
                #expect(CTLineGetTypographicBounds(line, nil, nil, nil) <= rect.width)
                checked.insert(text)
            }
        }
        #expect(checked == values)
    }
}
