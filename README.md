# OneShotUI for Swift

Native Swift component models, drawing commands, motion, Metal rendering, and AppKit adapters. The package has no external package dependencies and does not depend on Sting.

The shared package can be consumed independently. The complete **109-card gallery**, its window, and its app-specific input, accessibility, and rendering integration still live in Sting. This repository includes a standalone native editing check; it does not yet include that full gallery application.

## Requirements and products

Swift **6.2**. The package declares **macOS 14+** and **iOS 17+**.

| Product / import | Includes | Platform |
| --- | --- | --- |
| `OneShotUI` | Core geometry, state, motion, drawing commands, hit targets, typography, controls, charts, navigation, hierarchy, and workflow models | Shared Apple-platform core |
| `OneShotUIMetal` | Metal renderer with host-supplied color resolution | macOS |
| `OneShotUIAppKit` | Native formatted text editing, hover deadlines, context-menu windows, and window-close observation | macOS |
| `OneShotUIEditingCheck` | Executable consumer of the public editing API | macOS desktop session |

The core is separated from AppKit and accepts generic drawing buffers. Some typography and measurement use CoreText; Linux support and iOS renderer/editor adapters are not included.

## Install with Swift Package Manager

Add the repository dependency to your `Package.swift`:

```swift
dependencies: [
    .package(
        url: "https://github.com/lantos1618/oneshot-ui-swift.git",
        branch: "main"
    )
]
```

Then add the products your target uses:

```swift
.target(
    name: "MyApp",
    dependencies: [
        .product(name: "OneShotUI", package: "oneshot-ui-swift"),
        .product(name: "OneShotUIMetal", package: "oneshot-ui-swift"),
        .product(name: "OneShotUIAppKit", package: "oneshot-ui-swift")
    ]
)
```

The example above is for a macOS target. A core-only consumer needs only `OneShotUI`. Access to this private repository requires your usual GitHub authentication. The `main` branch tracks development; no versioned release is assumed here.

## Draw a shared component

```swift
import OneShotUI

var drawing = DrawingList<ControlAction>(width: 320, height: 242)
UICandlestickChart.draw(
    UICandlestickChart.example,
    id: "prices",
    in: Rect(0, 0, 320, 242),
    selectedIndex: 0,
    into: &drawing
)
```

The buffer contains drawing commands and hit regions. The host presents those commands, dispatches input, and updates selection. Native editing belongs to the main actor. Components that animate accept host-supplied time, reveal values, or snapshots; the host owns frame scheduling, reduced-motion settings, layout, theme, and accessibility integration.

Shared behavior includes selection controls, reaction animations, sheets and drawers, tooltips, menus, lists, status indicators, scroll-linked navigation, data cards, ordered JSON trees, financial and statistical charts, squarified treemaps, forecast bands, dual-axis combo charts, standalone sparklines and ticker tables, guarded statecharts, process/network canvases, queued workflows, and phone/currency input state.

The package also includes `UIAgentTransitMap` and `UITransitSimulation` for a synthetic map/train with queues, approvals and six authored workflow fixtures; `UITraceWaterfall` for nested spans, annotations and replay; and `UISubscriptionDiagram` for a guarded subscription lifecycle with history. Hosts provide time, input, visibility and accessibility presentation. These models do not connect to an agent provider or ingest telemetry. Arbitrary workflow-machine definitions remain outside the fixed simulation fixtures.

## Run the checks

The Sankey chart includes proportional cubic ribbons, source/destination inspection, precise ribbon hit testing, host-controlled reveal and selection, and one batched Metal strip per ribbon. Trace waterfall drawing can be limited to a host viewport when embedded in an outer scroll view.

UIConfidenceField flags values below a configurable confidence threshold. Hosts present its correction options and receive the selected value from resolve(_:). Confirmed fields render their corrected value and checkmark.

UIThinkingSteps supports controlled statuses and visibility-paused autoplay with typed details, source chips, elapsed times, disclosure and replay. UIHoldToConfirm uses host pointer or keyboard down/up events and reports completion exactly once. UIInstallCommand prepares package-manager commands, exposes exact clipboard text and reports copy success or failure.

UIAgentPlan renders controlled step status and progress; its demo uses visibility-scoped logical deadlines. UIInlineEdit exposes controlled values, draft/IME handling, commit/cancel outcomes and saved feedback for a native editor host. UIImageCompare provides an aspect-fitted image comparison, bounded pointer/keyboard/slider input and a finite entrance animation.

UICitation supplies numbered inline triggers, metadata previews, delayed hover/focus intent, pinning and dismissal. UIPermissionRequest captures an editable draft and separates approval from host-confirmed completion, with progress, decline, undo and stale-callback guards; the component performs no I/O. UIDiff prepares cached line differences, syntax runs, unified/split layouts and accessible text, with bounded LCS work, horizontal overflow and exact new-version copy feedback.

UISourcesPanel links inline references to independently expandable source cards, with cached bidirectional glyph layout and host-requested nearest scrolling. UIMotionPlayground exposes the authored spring/ease controls, full bounce range, presets and finite caller-clocked previews. UICarousel supports wrapping arrows/dots, horizontal snapping, keyboard navigation, controlled native content and visibility-aware finite motion; it does not autoplay.

From this repository's root:

```sh
swift test --no-parallel
swift run OneShotUIEditingCheck
```

Package tests exercise public models, geometry, statistics, chart selection, motion, workflow behavior, and editing state. The editing executable opens its own temporary native window and exercises synthetic editing input. It requires a macOS desktop session. These commands do not run Sting's full gallery or production-app integration checks.

## Remaining work

The native port does not yet match every contract in the original library. Remaining work includes extracting the full gallery host; additional calendar constraints and asynchronous form/selection flows; large or server-backed data-grid behavior; richer text editing and collaboration; and additional maps, diagrams, chart variants, and page-level examples. Component presence alone does not imply complete behavioral or visual parity. The reference library's wider variants, formatter/locale behavior, table/export features and chart annotations still require separate verification.

Source provenance is recorded in [NOTICE.md](NOTICE.md) and individual source comments. A license file is not yet included with this package.

Month/year fields now include native month and twelve-year grids, constrained keyboard navigation and signed-year serialization. Magnetic sliders provide point/zone capture, Option bypass, finite snap/bubble motion and rolling readouts. Signature pads retain normalized strokes, pressure/speed widths, Undo/Clear, validation motion and transparent PNG export through CoreGraphics/ImageIO. These components perform no file, clipboard or network side effects; their host owns input, presentation and export destinations.
