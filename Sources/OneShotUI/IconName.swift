import Foundation

/// Semantic icons; the macOS adapter alone resolves system symbol names.
public enum IconName: String, Codable, CaseIterable, Sendable {
    case workspace
    case project
    case machine
    case folder
    case agent
    case conversation
    case message
    case process
    case artifact
    case note
    case send
    case stop
    case play
    case pause
    case add
    case close
    case chevronDown
    case chevronRight
    case arrowDown
    case chart
    case shield
    case hand
    case check
    case microphone
    case search
    case settings
    case bell
    case information
    case warning
    case refresh
    case spinner
    case eye, eyeSlash
    case star, heart, heartFilled, confetti
    case rocket
    case pin, pinFilled, openInPane, mapPin
    case code, image, stackedPanes, copy

    case calendar, clock, globe
    case database, card, cloud, webhook, stream, warehouse
    case edit, branch, tag, stash
    case phone, person, chevronLeft
    case sun, moon, keyboard, sliders, panel, monitor
}
