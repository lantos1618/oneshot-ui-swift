import AppKit
import OneShotUI
import OneShotUIAppKit

@MainActor private final class CheckWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

/// An independent native consumer: no Sting modules, accounts, storage or network.
@main enum EditingCheck {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.contains("--allow-desktop") else {
            FileHandle.standardError.write(
                Data(
                    "Desktop editing checks require an explicit user request and --allow-desktop. Run swift test --jobs 2 --no-parallel for headless validation.\n"
                        .utf8))
            exit(2)
        }
        _ = NSApplication.shared
        let window = CheckWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 140), styleMask: [.borderless],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSView(frame: window.contentView!.bounds)
        window.contentView = host
        defer { window.close() }
        func wait(_ condition: () -> Bool, line: Int = #line) async throws {
            for _ in 0..<150 {
                if condition() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            preconditionFailure("Independent native editing check timed out at \(line)")
        }
        var phone = UIPhoneInputState(), amount = UICurrencyInputState()
        var color = NSColor.systemPurple
        let phoneInput = NativeFormattedInput(
            in: host, label: "Phone", placeholder: phone.placeholder, textColor: { color })
        let currencyInput = NativeFormattedInput(
            in: host, label: "Amount", placeholder: amount.placeholder, monospaced: true,
            textColor: { color })
        phoneInput.transform = { raw, range, old, oldRange in
            phone.edit(raw, selection: range, original: old, originalSelection: oldRange)
        }
        currencyInput.transform = { raw, range, old, oldRange in
            amount.edit(raw, selection: range, original: old, originalSelection: oldRange)
        }
        let phoneRect = Rect(12, 78, 396, 24), amountRect = Rect(12, 30, 396, 24)
        phoneInput.place(in: phoneRect, hidden: false)
        currencyInput.place(in: amountRect, hidden: false)
        precondition(phoneInput.field.textColor == color)
        window.makeKeyAndOrderFront(nil)
        phoneInput.focus()
        let editor = phoneInput.field.currentEditor() as! NSTextView
        editor.insertText("+44 7700 900123", replacementRange: NSRange(location: 0, length: 0))
        try await wait {
            phone.internationalValue == "+447700900123" && phoneInput.text == "7700 900123"
        }
        editor.setSelectedRange(NSRange(location: 5, length: 0))
        editor.deleteBackward(nil)
        try await wait { phone.digits == "770900123" && phoneInput.text == "7709 00123" }
        precondition(editor.selectedRange() == NSRange(location: 3, length: 0))
        editor.breakUndoCoalescing()
        editor.undoManager?.removeAllActions()
        editor.insertText("8", replacementRange: NSRange(location: 1, length: 0))
        editor.breakUndoCoalescing()
        try await wait { phone.internationalValue == "+447870900123" }
        editor.undoManager?.undo()
        try await wait {
            phone.internationalValue == "+44770900123" && phoneInput.text == "7709 00123"
        }
        editor.undoManager?.redo()
        try await wait { phone.internationalValue == "+447870900123" }
        let selection = editor.selectedRange()
        color = .systemTeal
        phoneInput.place(in: phoneRect, hidden: false)
        precondition(phoneInput.field.textColor == color && editor.selectedRange() == selection)
        phoneInput.place(in: phoneRect, hidden: true)
        precondition(
            !phoneInput.focused, "A plain NSView host must also release a hidden native editor")

        currencyInput.focus()
        let money = currencyInput.field.currentEditor() as! NSTextView
        money.insertText(
            "1,234.50", replacementRange: NSRange(location: 0, length: money.string.utf16.count))
        try await wait { amount.amount == "1234.50" && currencyInput.text == "1’234.50" }
        money.insertText(
            "-12", replacementRange: NSRange(location: 0, length: money.string.utf16.count))
        try await wait {
            amount.message != nil && amount.amount == "1234.50" && currencyInput.text == "1’234.50"
        }
        amount.choose(UICurrency.examples[1])
        currencyInput.synchronize(amount.display)
        money.setMarkedText(
            "１２", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: 0, length: money.string.utf16.count))
        precondition(money.hasMarkedText())
        money.insertText(
            "１２,５０", replacementRange: NSRange(location: 0, length: money.string.utf16.count))
        try await wait { amount.amount == "12.50" && currencyInput.text == "12,50" }
        currencyInput.place(in: amountRect, hidden: true)
        precondition(!currencyInput.focused)
        print(
            "OneShotUI independent native check passed: paste, caret, grouping deletion, exact amount, undo/redo, rejected edits, IME, injected theme and hidden-field focus."
        )
    }
}
