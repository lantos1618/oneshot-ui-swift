import Testing
import OneShotUI
#if canImport(CoreText)
    import CoreText
#endif

struct InstallCommandTests {
    @Test func everyManagerCopiesTheSelectedCommandWithoutRewritingPackageArguments() {
        let package = "@scope/ui@next  motion number-flow --save-dev"
        var model = UIInstallCommand(package: package)
        var written: [String] = []
        for manager in UIInstallCommand.PackageManager.allCases {
            _ = model.select(manager, at: 10)
            #expect(model.command == manager.prefix + " " + package)
            let succeeded = model.copy(at: 10) {
                written.append($0)
                return true
            }
            #expect(succeeded)
            #expect(written.last == manager.prefix + " " + package)
            #expect(model.feedback(at: 10.1) == .copied)
        }
        #expect(written.count == 4)
    }

    @Test func failedCopyCanRetryAndFeedbackNeverSurvivesACommandChange() {
        var model = UIInstallCommand(package: "motion number-flow")
        let failedCopy = model.copy(at: 20, using: { _ in false })
        #expect(!failedCopy)
        #expect(model.feedback(at: 20.5) == .failed)
        #expect(model.feedback(at: 22) == .idle)
        let retrySucceeded = model.copy(at: 22, using: { _ in true })
        #expect(retrySucceeded)
        #expect(model.feedback(at: 22.1) == .copied)
        #expect(model.feedbackDeadline == 23.5)
        _ = model.select(.bun, at: 22.2)
        #expect(model.feedback(at: 22.2) == .idle && model.feedbackDeadline == nil)
        let nextCopySucceeded = model.copy(at: 23, using: { _ in true })
        #expect(nextCopySucceeded)
        _ = model.updatePackage("different --flag", at: 23.1)
        #expect(model.feedback(at: 23.1) == .idle)
        #expect(model.command == "bun add different --flag")
        var writes = 0
        let untimedCopySucceeded = model.copy(
            at: .nan,
            using: { _ in
                writes += 1
                return true
            })
        #expect(untimedCopySucceeded)
        #expect(writes == 1 && model.feedback(at: 24) == .idle)
    }

    @Test func rovingTabsWrapAndRevealTheSelectedManagerInsideANarrowStrip() {
        var model = UIInstallCommand(package: "motion")
        _ = model.move(.previous, at: 0)
        #expect(model.manager == .bun)
        _ = model.move(.next, at: 1)
        #expect(model.manager == .npm)
        let bounds = Rect(10, 20, 160, 112)
        for manager in UIInstallCommand.PackageManager.allCases {
            _ = model.select(manager, at: 2)
            let layout = model.layout(in: bounds)
            #expect(layout.tabsViewport.contains(layout.tabs[manager.index]))
            #expect(bounds.contains(layout.copy))
        }
        _ = model.move(.home, at: 3)
        #expect(model.manager == .npm)
        _ = model.move(.end, at: 4)
        #expect(model.manager == .bun)
    }

    @Test func horizontalOverflowPreservesTheWholeCommandAndReturnsToStartOnSelection() {
        let package = "@scope/very-long-package-name café 👩🏽‍💻 --save-dev"
        var model = UIInstallCommand(package: package)
        let bounds = Rect(0, 0, 180, 112), layout = model.layout(in: bounds)
        #expect(layout.maximumCodeScroll > 0)
        let scrolledToEnd = model.scrollCommand(by: 10_000, in: bounds)
        #expect(scrolledToEnd)
        #expect(model.commandScroll == layout.maximumCodeScroll)
        let scrolledPastEnd = model.scrollCommand(by: 10, in: bounds)
        #expect(!scrolledPastEnd)
        #expect(model.command == "npm install " + package)
        _ = model.select(.pnpm, at: 1)
        #expect(model.commandScroll == 0)
        _ = model.scrollCommand(by: 10_000, in: bounds)
        let scrolledToStart = model.scrollCommand(by: -10_000, in: bounds)
        #expect(scrolledToStart)
        #expect(model.commandScroll == 0)
    }

    @Test func drawingExposesTabsCurrentCommandAndTruthfulCopyFeedback() {
        var model = UIInstallCommand(package: "motion number-flow", manager: .pnpm)
        _ = model.copy(at: 1, using: { _ in false })
        var list = DrawingList<ControlAction>(width: 294, height: 112)
        model.draw(id: "install.command", in: Rect(0, 0, 294, 112), at: 1.2, into: &list)
        let selected = list.hits.filter {
            $0.accessibilityRole == .tab && $0.accessibilityChecked == true
        }
        #expect(selected.count == 1 && selected[0].value == "install.command.tab.pnpm")
        #expect(
            list.hits.first { $0.value == "install.command.copy" }?.accessibilityLabel
                == "Couldn’t copy install command")
        #expect(
            list.hits.first { $0.value == "install.command.code" }?.accessibilityLabel
                == "Install command, pnpm add motion number-flow")
        #expect(list.hits.allSatisfy { Rect(0, 0, 294, 112).contains($0.rect) })
        #expect(model.transition(at: 0, reducedMotion: true) == 1)
    }

    @Test func wideFailedCopyMessageFitsItsReservedButtonLabel() {
        #if canImport(CoreText)
            var model = UIInstallCommand(package: "motion")
            _ = model.copy(at: 1, using: { _ in false })
            var list = DrawingList<ControlAction>(width: 480, height: 112)
            model.draw(
                id: "install", in: Rect(0, 0, 480, 112), at: 1.1, compact: false, into: &list)
            let labels = list.commands.compactMap { command -> (Rect, Double)? in
                guard case .centerText(let rect, let text, let size, _, _) = command,
                    text == "Couldn’t copy"
                else { return nil }
                return (rect, size)
            }
            #expect(labels.count == 1)
            for (rect, size) in labels {
                let text = TextTypography.attributed(
                    [StyledTextRun("Couldn’t copy", .text)], size: size)
                let width = CTLineGetTypographicBounds(
                    CTLineCreateWithAttributedString(text), nil, nil, nil)
                #expect(rect.width >= width)
            }
        #endif
    }
}
