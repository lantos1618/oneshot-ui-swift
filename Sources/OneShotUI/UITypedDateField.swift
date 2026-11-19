import Foundation

/// DateField's value conversion, incomplete editing and constraints, without a
/// calendar or storage dependency. Synchronization never emits a change.
public struct UITypedDateField: Sendable {
    public enum Effect: Sendable {
        case change(UICalendarDate?)
        case segment(UIDateSegments.Effect)
    }
    public private(set) var segments: UIDateSegments, value: UICalendarDate?,
        defaultValue: UICalendarDate?
    public var minimum: UICalendarDate?, maximum: UICalendarDate?,
        isDateUnavailable: (@Sendable (UICalendarDate) -> Bool)?
    private var externalInvalid = false
    public init(
        value: UICalendarDate?, defaultValue: UICalendarDate? = nil, seed: UICalendarDate,
        minimum: UICalendarDate? = nil, maximum: UICalendarDate? = nil,
        isDateUnavailable: (@Sendable (UICalendarDate) -> Bool)? = nil,
        presentation: UIDateSegmentsPresentation = .source
    ) {
        self.value = value
        self.defaultValue = defaultValue
        self.minimum = minimum
        self.maximum = maximum
        self.isDateUnavailable = isDateUnavailable
        segments = .init(
            configuration: .init(showDate: true, presentation: presentation),
            values: Self.values(value),
            seed: .init(year: seed.year, month: seed.month, day: seed.day))
    }
    public init(
        defaultValue: UICalendarDate? = nil, seed: UICalendarDate, minimum: UICalendarDate? = nil,
        maximum: UICalendarDate? = nil,
        isDateUnavailable: (@Sendable (UICalendarDate) -> Bool)? = nil,
        presentation: UIDateSegmentsPresentation = .source
    ) {
        self.init(
            value: defaultValue, defaultValue: defaultValue, seed: seed, minimum: minimum,
            maximum: maximum, isDateUnavailable: isDateUnavailable, presentation: presentation)
    }
    private static func values(_ date: UICalendarDate?) -> UIDateSegments.Values {
        date.map { .init(year: $0.year, month: $0.month, day: $0.day) } ?? .init()
    }
    private static func caption(_ date: UICalendarDate) -> String {
        let months = [
            "January", "February", "March", "April", "May", "June", "July", "August", "September",
            "October", "November", "December",
        ]
        return "\(date.day) \(months[date.month-1]) \(date.year)"
    }
    public var constraintMessage: String? {
        guard let value else { return nil }
        if let minimum, value < minimum { return "Choose \(Self.caption(minimum)) or later" }
        if let maximum, value > maximum { return "Choose \(Self.caption(maximum)) or earlier" }
        if isDateUnavailable?(value) == true { return "That date isn’t available" }
        return nil
    }
    public var validationMessage: String? {
        constraintMessage ?? segments.validationMessage
            ?? (segments.required && value == nil ? "Please fill out this field." : nil)
    }
    public var serializedValue: String { value?.id ?? "" }
    public mutating func configure(
        disabled: Bool = false, readOnly: Bool = false, required: Bool = false,
        invalid: Bool = false, at now: Double
    ) {
        guard segments.accepts(now) else { return }
        externalInvalid = invalid
        segments.configure(
            disabled: disabled, readOnly: readOnly, required: required, invalid: invalid, at: now)
        updateInvalid(at: now)
    }
    private mutating func updateInvalid(at now: Double) {
        let show =
            externalInvalid
            || (segments.focused == nil
                && (constraintMessage != nil || segments.validationMessage == "Enter a valid date"))
        segments.configure(
            disabled: segments.disabled, readOnly: segments.readOnly, required: segments.required,
            invalid: show, at: now)
    }
    /// The owner commits returned segment edits to the native editor once, and
    /// publishes only .change. An empty echo preserves still-incomplete parts.
    public mutating func edit(
        at now: Double, _ action: (inout UIDateSegments) -> UIDateSegments.Event
    ) -> [Effect] {
        guard segments.accepts(now) else { return [] }
        let event = action(&segments)
        var effects: [Effect] = []
        for effect in event.effects {
            if case let .change(_, wall) = effect {
                let next = wall?.date
                if next != value {
                    value = next
                    effects.append(.change(next))
                }
            } else {
                effects.append(.segment(effect))
            }
        }
        updateInvalid(at: segments.lastTime)
        return effects
    }
    public mutating func synchronize(_ date: UICalendarDate?, at now: Double, force: Bool = false) {
        guard segments.accepts(now) else { return }
        if force || date != value {
            value = date
            segments.synchronize(Self.values(date), at: now)
        }
        updateInvalid(at: now)
    }
    public mutating func reset(at now: Double) { synchronize(defaultValue, at: now, force: true) }
    public mutating func select(_ date: UICalendarDate?, at now: Double) -> [Effect] {
        guard segments.accepts(now), !segments.locked else { return [] }
        return edit(at: now) { $0.setValues(Self.values(date), at: now) }
    }
}

public extension UITypedDateField {
    mutating func prepare(width: Double, coarse: Bool = false) {
        updateInvalid(at: segments.lastTime)
        segments.prepare(width: width, coarse: coarse, icon: .calendar)
    }
    mutating func advance(at now: Double, visible: Bool, reducedMotion: Bool) {
        segments.advance(at: now, visible: visible, reducedMotion: reducedMotion)
        if segments.accepts(now) { updateInvalid(at: now) }
    }
}
