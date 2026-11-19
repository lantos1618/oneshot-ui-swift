# OneShotUI for Swift

Native Swift component models, drawing commands, motion, Metal rendering, and AppKit adapters. The package has no external package dependencies and does not depend on Sting.

The shared package can be consumed independently. The complete **177-card gallery**, its window, and its app-specific input, accessibility, and rendering integration still live in Sting. This repository includes a standalone native editing check; it does not yet include that full gallery application.

## Requirements and products

Swift **6.2**. The package declares **macOS 14+** and **iOS 17+**.

| Product / import | Includes | Platform |
| --- | --- | --- |
| `OneShotUI` | Core geometry, state, motion, drawing commands, hit targets, typography, controls, charts, navigation, hierarchy, and workflow models | Shared Apple-platform core |
| `OneShotUIMetal` | Metal renderer with host-supplied color resolution | macOS |
| `OneShotUIAppKit` | Native formatted text editing, hover deadlines, context-menu windows, and window-close observation | macOS |
| `OneShotUIEditingCheck` | Executable consumer of the public editing API | macOS desktop session |

The core is separated from AppKit and accepts generic drawing buffers. Some typography and measurement use CoreText. A complete iOS renderer/editor adapter stack and Linux support are not included.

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

## Read component state

A component's public read-only properties are the state a host app acts on: the user's values and selection, open and focus state, accessibility announcements, errors, pending host requests, generations a host must echo to native-input callbacks, frames where the host mounts native views or children, and the frame-scheduling properties `nextDeadline` and `isAnimating`. Mutate state through the component's methods, which also return or queue effects.

Implementation state is internal. This covers host values the component echoes back (`lastTime`, `visible`, `reducedMotion`, `coarse`), cache keys and counters (`revision`, `generation`, `*Revision`, `*BuildCount`), prepared layout, scroll and viewport geometry, hover and drag state, and motion progress. Tests that check this state use `@testable import OneShotUI`.

## Run the checks

The Sankey chart includes proportional cubic ribbons, source/destination inspection, precise ribbon hit testing, host-controlled reveal and selection, and one batched Metal strip per ribbon. Trace waterfall drawing can be limited to a host viewport when embedded in an outer scroll view.

UIConfidenceField flags values below a configurable confidence threshold. Hosts present its correction options and receive the selected value from resolve(_:). Confirmed fields render their corrected value and checkmark.

UIThinkingSteps supports controlled statuses and visibility-paused autoplay with typed details, source chips, elapsed times, disclosure and replay. UIHoldToConfirm uses host pointer or keyboard down/up events and reports completion exactly once. UIInstallCommand prepares package-manager commands, exposes exact clipboard text and reports copy success or failure.

UIAgentPlan renders controlled step status and progress; its demo uses visibility-scoped logical deadlines. UIInlineEdit exposes controlled values, draft/IME handling, commit/cancel outcomes and saved feedback for a native editor host. UIImageCompare provides an aspect-fitted image comparison, bounded pointer/keyboard/slider input and a finite entrance animation.

UICitation supplies numbered inline triggers, metadata previews, delayed hover/focus intent, pinning and dismissal. UIPermissionRequest captures an editable draft and separates approval from host-confirmed completion, with progress, decline, undo and stale-callback guards; the component performs no I/O. UIDiff prepares cached line differences, syntax runs, unified/split layouts and accessible text, with bounded LCS work, horizontal overflow and exact new-version copy feedback.

UISourcesPanel links inline references to independently expandable source cards, with cached bidirectional glyph layout and host-requested nearest scrolling. UIMotionPlayground exposes the authored spring/ease controls, full bounce range, presets and finite caller-clocked previews. UICarousel supports wrapping arrows/dots, horizontal snapping, keyboard navigation, controlled native content and visibility-aware finite motion; it does not autoplay.

From this repository's root:

```sh
swift test --jobs 2 --no-parallel
```

Code is formatted with `swift format` using the checked-in `.swift-format`; CI runs the lint. To reformat:

```sh
swift format format --in-place --parallel --recursive Sources Tests Examples Package.swift
```

The default tests are headless: they exercise public models, geometry, statistics, chart selection, motion, workflow behavior and editing state without opening windows, moving the cursor or changing focus. In Sting, `bash scripts/checks/check-ui-library.sh` also tests the catalog drawing code headlessly.

The separate native editing executable requires an explicit interactive-testing request, preferably on an isolated test machine. It refuses before creating an application or window unless passed `--allow-desktop`. That flag alone is not authorization to run it on the user's Mac. OS focus and native IME integration are separate from the headless checks.

## Remaining work

The native port does not yet match every contract in the original library. Remaining work includes extracting the full gallery host; additional full-form date/time variants and asynchronous selection flows; richer text editing and collaboration; and additional maps, diagrams, chart variants, and page-level examples. Component presence alone does not imply complete behavioral or visual parity. The reference library's wider variants, formatter/locale behavior, table/export features and chart annotations still require separate verification.

Source provenance is recorded in [NOTICE.md](NOTICE.md) and individual source comments. A license file is not yet included with this package.

Month/year fields now include native month and twelve-year grids, constrained keyboard navigation and signed-year serialization. Magnetic sliders provide point/zone capture, Option bypass, finite snap/bubble motion and rolling readouts. Signature pads retain normalized strokes, pressure/speed widths, Undo/Clear, validation motion and transparent PNG export through CoreGraphics/ImageIO. These components perform no file, clipboard or network side effects; their host owns input, presentation and export destinations.

UIGhostTextInput supplies prefix/suffix completion, composition-aware acceptance, finite feedback and debounced announcements for a host-owned native editor. UISuggestedEdit supplies bounded word differences, cancellable request generations, review/accept/reject/Undo and visibility-aware effects. UITagsOverTime translates eight authored timeline views, lanes, state ribbons and a linked journal with cached annotation geometry, selection and deletion/Undo. Native text editing and asynchronous rewrite providers remain host-owned.

UIUpgradePrompt separates request-only consumer effects from its explicit local showcase preview, with quota feedback, offer transitions and bounded confetti. UICookieConsent exposes controlled decisions and custom category drafts without storage or tracker side effects. UIOfflineIndicator takes real connectivity as host data and emits retry intents without inventing request success; its logical deadlines and finite effects pause when unavailable.

UITabNavigation adds horizontal or vertical roving focus, automatic or manual activation, selected-tab reveal and bounded indicator/panel effects. UITabPanels owns active-only, lazy or kept-mounted panel values, including per-panel force mounting. The reusable UITab, UITabStripLayout and generic UITabs.draw renderer now live in this standalone package; scroll-only layouts omit the workspace chooser. Default drawing intents use choose to select, reset to close and toggle to open the chooser, with explicit host action overrides available. Sting retains its production tab action defaults through a thin drawing adapter.

UIToolbar shares one keyboard stop across buttons, toggles, groups and links; arrows move focus without changing toolbar selection. Standalone UIToggleGroup provides radio or independent pressed-button behavior. UILinkButton and UILinkButtonGroup preserve destinations, router requests, modified/middle activation and deferred link menus without opening a browser or writing a clipboard. Their host owns actual navigation, focus, URL handling and clipboard effects.

Hosts must filter pointer and ordinary keyboard navigation through ControlRegion.acceptsInput. Keep raw hit records for accessibility, including toolbar/radio-group containers and disabled controls. ControlRegion.accessibility groups the record's accessibility metadata in one ControlAccessibility value (built with its memberwise initializer; Codable keeps the flat accessibility* keys). accessibility.only removes a record from pointer and Tab routing; enabled offscreen controls can still receive accessibility actions, while accessibility.enabled governs whether those actions are allowed. UICompositeNavigation.collapsing builds a separate keyboard collection with one stop per composite; do not substitute that collection for the native accessibility tree. New link URL, pressed-toggle and container roles supply transport metadata; native accessibility adapters remain host-owned.

Inline Metal popup materials use DrawCommand.backdrop(rect, cornerRadius, opacity) before the ordinary tint fill. Hosts opt in by setting MetalRenderer.backdropBlurRadius from their Glass and Reduce Transparency policy; its default is zero. The effect reads only pixels already composed by that renderer, never captures the desktop or other windows, and leaves the existing tint/alpha and rounded clip stack in place. Native window backdrops, system focus, accessibility and IME behavior remain separate host integration boundaries.

A zero, disabled, nonfinite or unsupported blur, or a frame without a valid visible backdrop marker, keeps the direct rendering path and releases cached scene/crop textures. Active repeated frames reuse GPU allocations rather than cached scene pixels. Crop caches are bounded by four entries and 32 MiB, allowing one current oversized crop after other crops are evicted. Disabling blur also releases cached kernels. MetalRenderer exposes supportsBackdropBlur, backdropPassCount, backdropTextureAllocationCount and backdropCachedTextureBytes for diagnostics; submitted GPU work may retain released resources until completion.

UIBackdropLayout caps blur radius at 40 logical points and Gaussian sigma at 128 physical pixels. It uses the larger physical axis scale for isotropic sigma, preserves separate x/y sampling scales, and snapshots a fully initialized crop with a four-sigma-plus-two-pixel halo and 64-pixel allocation buckets clamped inside the frame. Metal Performance Shaders supplies an approximate isotropic Gaussian with clamped edges. Premultiplied replacement compositing and the final scene resolve avoid accumulating alpha twice; the shared GPU encoding path serves both live surfaces and offscreen image export. This is bounded native material behavior, not a claim of full browser, native-window or accessibility parity.

## Async options and emoji input (batch 9)

UIAsyncOptions, UIAsyncOptionsLayout and UIAsyncOptionsDrawing provide reusable single and multiple selection with controlled or uncontrolled values, a 200 ms default debounce, request generations, cancellation effects, retry, creation, grouped results and virtual lists. The core performs no network requests: hosts consume takeEffects(), run their own cancellable provider and complete only the matching Request. The shared UIChoiceMenu, SearchQuery, ListScrollState and ChoiceListLayout implementation now lives in this package; Sting uses thin aliases. Lists above 100 options retain bounded visible rows, overscan and active-option metadata rather than drawing every row. Selection labels survive subsequent searches.

UIEmojiCatalog preserves the authored five categories, 160 emoji and sparse substring-search keywords. UIEmojiPicker supplies category/grid navigation, search and Recent; UIEmojiInput owns UTF-16 insertion effects, up to eight unique recent picks and reaction counts. Hosts apply returned edits to their genuine native editor once, preserving selection, undo and marked text. Reaction removal changes counts without editing text or Recent. The package creates no editor, timer, window, persistence or clipboard operation. Caller clocks drive finite popup/chip motion, including retained presentation bounds during wrapped-chip exits and reduced-motion popup fades.

ControlRegion adds combobox, listbox and option roles plus optional controls/active-descendant IDs, busy, set position/count and multiselectable metadata. Existing serialized records remain decodable. Hosts preserve raw accessibility records separately from pointer/Tab routing: acceptsInput excludes AX-only and disabled hits, while enabled virtual offscreen options can retain AX actions. Actual editor accessibility relationships, announcements, native focus, IME and undo remain host integration responsibilities. Popup drawing is a separate overlay pass outside the containing card clip; existing backdrop markers use the opt-in Metal material policy described above.

The async-options batch introduced full-width Async combobox and Async multi-select specimens and an ordinary-column Emoji picker. The gallery's source fixtures and seeded fake provider are app code and are not included in this standalone package. SDK tests cover request cancellation/stale completions, initial empty-query static lists, disabled/clamped input, creation/controlled selection, 10,000-option virtualization, popup and chip lifecycles, exact emoji keyword ordering, UTF-16 edits, grid navigation and accessibility Codable transport. Run the standalone headless suite with swift test --disable-sandbox --manifest-cache local --jobs 2 --no-parallel. These checks do not exercise native accessibility, focus, IME or desktop interaction and do not establish full browser/native visual parity.

UICalendarDate provides proleptic Gregorian day arithmetic for years 1…9999. UIDateCalendar and UIDatePicker add constrained single/range selection, unavailable-but-focusable dates, month/year navigation, Today/Clear, controlled values and finite popup motion. Calendars receive today and the frame clock from their host; they do not read the system clock or open windows.

UIDateSegments, UITypedDateField and UITypedTimeField supply segmented date/time editing, stepping, paste parsing, partial drafts, validation feedback and 12/24-hour clocks. OneShotUIAppKit.NativeDateSegments supplies real NSTextView editors with marked-text handling and native edit transactions. Native focus, IME, Undo and VoiceOver runtime behavior require separate manual or isolated-machine verification; package tests exercise the models and compile the adapter headlessly.

UIZonedDateTime composes those fields with the calendar and compact UITimeZonePicker, retaining wall time when the zone changes and emitting ISO values with offsets. UIZonedClock handles offset paste, explicit DST gap/fold resolution and IANA timezone conversion. Foundation supplies timezone data and abbreviations, which may differ from browser Intl. The authored fixture uses en-GB labels and Monday week starts; configurable locales and the separate full-form TimeZonePicker are not included in this batch.

## Gantt, data flow and graphs as rows

`UIGantt` supplies dependency-aware move/resize, magnets, critical/baseline/link/workload overlays, phase collapse, keyboard editing and injected-clock motion. `UIDataFlow` supplies seeded, bounded streaming particles, pause/speed/trace interaction and visibility-aware logical clocks. Neither component owns a timer or performs I/O. Call prepare with the actual owner visibility; draw consumes prepared geometry.

`UILaneLayout` and `UILaneGraph` provide reusable packed graph lanes, variable row heights, bounded viewport rows, keyboard navigation and scroll anchoring. `UIGitGraph` and `UIGitGraphView` add history filters, search, compare, details loading and callback intents; `UIChatBranches`, `UIAstGraph` and the authored agent/dependency examples use the same lane engine. The gallery mounts five variants: Git, Chat, AST, Agent run and Dependencies. Large Git/chat fixtures are lazy. Providers and copy actions emit typed requests; host callbacks acknowledge results. No Git subprocess, network or clipboard operation is executed by these models.

The Gantt intro uses clipped native glyphs rather than browser text stretching, and lane elbows use sampled portable lines. Native focus, IME, undo, VoiceOver and menu behavior require separate manual or isolated-machine verification. Headless model/layout/draw checks and private-texture PNGs do not establish full browser or variant parity.

## Collaboration

`UIAnchoredComments` supplies wrapped text anchors, controlled/default threads, reply drafts, reactions, resolve/reopen and focus/reveal effects. `UILivePresence` draws externally supplied collaborator cursors with finite gliding and receives local pointer coordinates through injected calls. `UIChatInbox` supplies controlled conversations, selection, responsive panes, message drafts, unread/typing/status state and generation-keyed send/retry requests. `UINotificationBell` supplies controlled notifications, read actions, count/shake/cascade motion and a separately placed popup. These models perform no messaging, presence transport or network I/O.

The gallery uses local sample data and seeded simulations. Its comment replies and inbox search/composer use the existing native text adapter, with independent GPU fallbacks for clipped editors. Native focus, marked text, Undo, VoiceOver and overlay hit behavior are compiled and source-reviewed; runtime verification remains manual or isolated-machine work. Relative-time wording and Foundation timezone formatting are native adaptations.

`UIRollingNumber.drawFormatted(...interpolation:...)` accepts an already-eased sample; the existing progress overload retains its previous curve. The notification badge uses the pinned 600ms source curve and retains fractional digit positions when interrupted.

## Overlays and command search

`UICommandPalette` owns grouped AND search across labels, keywords and hints, nested pages, query restoration, injected recents, cancellable debounced loaders and virtualized result rows. The host supplies native search input and services typed loader effects. A chosen action stays deferred until the host restores its real responder and acknowledges the supplied token with `didRestoreFocus`; `exitComplete` is a separate visual lifecycle event. Routine preparation reuses unchanged row geometry and text measurements.

`UIAsyncAlertDialog` separates a synchronous confirm from a pending request. The least destructive Cancel action receives initial focus; pending confirms disable both actions and Escape. Outside clicks shake the panel. Typed request generations reject stale completions, failures retain the dialog and announce an error, and the host owns actual work. No destructive operation is implemented by the SDK.

`UIOnboardingTour` receives named target rectangles and highlights them inside an owned region. Its tooltip is nonmodal: Next, Skip, Done, arrow keys outside editable fields and Escape emit state/focus effects. The host supplies target geometry, layout changes and focus; the model never samples the OS pointer.

All three use injected clocks, finite motion, Reduce Motion and semantic materials. Dialog roles, modal state, busy state and parent relationships survive drawing transport; the host remains responsible for native responder containment, editor occlusion and accessibility. The catalog dogfoods the shared palette for Browse and Cmd+K with its current native destinations and theme commands. Native focus, IME and VoiceOver runtime checks are separate from model and offscreen validation.

UIPricingTable, UICheckout, UIProfileCard and UIOnboardingChecklist translate the source page blocks with typed local effects and caller-owned clocks. Pricing includes monthly/yearly plans and animated prices; checkout owns cart, validation, promo/payment request generations and completion without processing a payment. Profile supplies follow state and mounted tab content; checklist supplies controlled task proposals, progress metadata and completion effects. Hosts own genuine editors, provider operations, toast presentation and persistence. UIAnimatedNumber supplies right-keyed digit transitions, visibility/Reduce Motion settlement and cached typography; linear-gradient drawing resolves host theme colors before premultiplied interpolation. Native focus, IME and VoiceOver remain manual or isolated-machine checks.

## World map, globe and agent runs (batch 15)

`UIWorldMap` accepts country metrics, metric formats, hubs, display names and an optional `WorldData`. Its default `UIGeographyData.world` retains all 175 source country paths and raw ISO values. `Country.id` is the authored value, including empty or duplicate IDs; `Country.interactionID` is the separate unique identity used by controls, hits and tooltips. Custom duplicate IDs preserve every country and use deterministic name-based interaction identities. Cached M/L/Z contours and nonzero-winding meshes preserve concavity, islands and holes. Source metric switches, five choropleth bands, mirrored ranked rows and en-GB compact labels use prepared geometry and text.

```swift
var map = UIWorldMap(
    data: ["United Kingdom": ["users": 88]],
    metrics: [.init("users", "Users", format: .compact(multiplier: 1300, suffix: " users"))]
)
map.prepare(width: 600, viewportWidth: 1000)
map.advance(at: 0, visible: true, reducedMotion: true) // A static initial pose.
let frame = Rect(20, 20, 600, map.contentSize.height)
var mapDrawing = DrawingList<ControlAction>(width: 1000, height: 800)
map.draw(in: frame, into: &mapDrawing)
// Paint after the host's containing card clips have ended.
map.drawTooltip(in: frame, viewport: Rect(0, 0, 1000, 800), into: &mapDrawing)
```

For pointer input, test `hubIndex(at:in:)` before `countryID(at:in:)`, then forward the resulting `.hub` or `.country` control to `hover(_:point:touch:at:)`. `countryID` returns the interaction identity, not the raw ISO value. Country/hub accessibility records remain available separately from the single exact-geometry pointer surface; AX-only semantic IDs can still receive enabled accessibility actions. The host owns native accessibility and ordinary pointer/keyboard filtering.

`UIGlobe(hubs:routes:land:height:)` accepts custom land or the bundled 2,237 longitude/latitude samples. It caches land/hub vectors and 49-point lifted great-circle routes, preserving the source projection and visibility clipping. `prepare(width:viewportWidth:coarse:)`, `advance(at:visible:reducedMotion:inView:)` and read-only `draw` follow the map's host-clocked lifecycle. Use `beginDrag`, `drag` and `endDrag` for pointer release, cancellation and lost capture; drain `takeEffects()` for typed capture/focus requests. Touch hosts should claim horizontal intent before starting a drag so vertical gestures can scroll their page. Auto-rotation, inertia, route heads and pulses use injected time and visibility; the SDK owns no display link or OS input.

The shared `DrawCommand.marks` batches `UIBatchMark` squares or circles with a common themed ink and per-mark opacity. Mark positions are centers and size is the full side/diameter; globe land uses the source square glyphs and alpha buckets. `DrawCommand.radialGradient` implements the source two-circle radial geometry, with normalized centers and radii relative to the rectangle's smaller dimension. The globe supplies a circular clip around its shaded disc. These drawing commands use the same host color resolution and clip transport as the other components.

`UIAgentRun` supplies typed spans, events, tokens, costs, status and timestamp values. Its adapters accept `UIAgentRunJSON`: `UIAgentRunAdapters.fromOtel`, `fromAISDKResult`, `fromAISDKUIStream` and `fromLangGraphEvents`. Incremental AI SDK/LangGraph mappers, `UIAgentRunStreamParser` (UTF-8 NDJSON/SSE), `UIAgentRunStreamState` and `UIAgentRunReducer` let a host feed typed updates and handle generation-keyed stream/poll effects. The core retains at most 5,000 spans and 2,000 events. The `UITraceWaterfall` bridge permits 5,001 spans including its synthetic run root.

```swift
let recorded = UIAgentRunFixtures.run(.otel) // Also .aiSDK and .langgraph.
var runView = UIAgentRunView(run: recorded, mode: .waterfall)
let runFrame = Rect(0, 0, 900,
    UIAgentRunView.recommendedHeight(run: recorded, mode: .waterfall, width: 900))
runView.prepare(in: runFrame, viewport: Rect(0, 0, 900, 800),
                at: 0, visible: true, reducedMotion: true)
var runDrawing = DrawingList<ControlAction>(width: 900, height: 800)
runView.draw(into: &runDrawing)
```

The same `UIAgentRunView` supports `.waterfall`, `.transit` and `.lanes`, shared selection, details, keyboard navigation and nested scroll remainders. `UIAgentRunReplay(source:speed:rebase:nowMs:)` emits updates through `advance(nowMs:)`; `nextDeadlineMs` remains a logical arrival deadline when visual animation is offscreen or reduced. Run data and replay use milliseconds; map/globe/view frame clocks use monotonic seconds. The recorded catalog demonstrates 2× replay. Hosts schedule these arrivals independently of `isAnimating`, and use `isAnimating`, `nextDeadline` and `preferredFrameInterval` where provided for visual scheduling.

Bundled geography and `UIAgentRunFixtures` are embedded data decoded by Swift, with no JavaScript/TypeScript runtime, SwiftPM resource bundle, filesystem dependency or network provider. The recorded OpenTelemetry, AI SDK and LangGraph payloads and illustrative pricing are examples, not telemetry collection or current provider quotes. These map/globe/run models emit typed host intents; they do not open connections, run tools, collect telemetry, create windows or post input. Sting owns the exact Map/Globe/Live agent run controls and gallery cards 139–141 outside this package.

Sting records batch-15 headless tests, offscreen image review and publication evidence under `dist/component-batch-15/verification`; the APIs and provenance above describe implementation scope. Native focus, IME, VoiceOver and physical/OS input remain manual or isolated-machine checks. Complete reference variants, arbitrary React composition and browser pixel equivalence are not claimed.

Maintainers: the map, globe, and recorded-run payloads come from [OneShot UI for React](https://github.com/lantos1618/oneshot-ui) at the commit in [Scripts/shared-data-source.txt](Scripts/shared-data-source.txt). To update them, change the pin, then regenerate with Node 24 and a React checkout containing that commit:

```sh
npm ci --prefix Scripts --ignore-scripts
node Scripts/sync-shared-data.mjs ../oneshot-ui --write
```

Use `--check` to verify the checked-in output without rewriting it. SwiftPM uses the generated Swift file directly and does not run these tools.

## Kanban, calendar scheduler and org chart (batch 16)

`UIKanban` owns rich cards, column/card reordering, checklist disclosure and completion, add-card drafts, WIP feedback and controlled or default values. Pass `value` for controlled operation and acknowledge `.change` proposals through `synchronize(value:at:)`; `defaultValue` retains local edits. Card handles support arrow navigation, Option/Alt+arrows move cards, and Option/Alt+Shift+left/right reorders columns. Pointer input uses `pointerDown`, `pointerMove`, `pointerUp` and cancellation; touch/pen pickup uses a 350 ms hold with 8-point cancellation slop. WIP limits warn after source add/drop operations rather than blocking a move. The host provides the real add textarea, unique new-card ID, capture, focus, haptics, toast presentation and outer edge scrolling. Enter adds and clears the draft while keeping it open; empty Enter, Escape and genuine blur close it, while Shift+Enter inserts a newline. Host code must preserve marked text and validate the editor generation before applying callbacks.

Prepare Kanban with its content rectangle, readable viewport, monotonic seconds, availability, coarse mode and Reduce Motion. Draw the board in its containing clip and call `drawOverlays` afterward for the retained drag preview. Its source 1.5-degree rotation, scale and landing animation use a cached drawing layer; Reduce Motion settles that presentation. `DragPreview.generation` remains a per-model capture counter, while `contentRevision` fingerprints the captured local commands once and is the layer cache revision. Replacing a model with different card content cannot reuse old ghost pixels solely because both start at capture 1. Horizontal overflow stays inside the board; forward only the vertical scroll remainder and consume typed `.scrollParent` edge-scroll effects once. The host schedules `isAnimating` and `nextDeadline`, including pending holds and drop completion.

`UICalendarScheduler` supplies day, three-day, week, month and year views; 15-minute snapped creation/move/resize; month-chip dragging; details selection; keyboard event moves/resizes; and controlled `.change` proposals or local default events. Narrow layouts initially choose three days unless the user selected a view. Source overlapping time blocks retain full column width and paint priority. An accepted `pointerDown` owns the following `pointerUp` click/create action: do not also call ordinary activation. Touch/pen pickup uses a 380 ms hold, 8-point slop and cancellation. Return only `ScrollResult`'s unconsumed axes to the page once, and call `finishHorizontalSwipe(at:)` on the terminal wheel phase for a narrow week.

Scheduler event dates are `UICalendarDate` civil days (years 1…9999), and `start`/`duration` are floating wall-clock hours. A 09:30 event stays at 09:30 across a daylight-saving boundary; it is not an epoch-duration appointment. Monday-first/en-GB/24-hour labels follow the source. Supply `today` from the host's chosen time zone at initialization and update it explicitly when required by the host's day-rollover policy. `.requestClock` asks the host to sample its wall clock and call `setNow(_:timeZone:at:)`; the separate `at` value remains monotonic frame time in seconds. Honor `nextDeadline` for clock refresh even when no visual animation runs. The SDK neither samples the current time nor owns a timer.

The Scheduler editor names a newly created event. The host mounts its actual single-line input at `editorFieldRect`, forwards title changes, commits on genuine blur/Enter and discards that draft on Escape. Empty commits use “New event”. Keep editor identity and IME state at the native boundary, and pass `nativeEditor: true` only while the real visible input owns the glyphs. Existing-event selection and keyboard movement retain their separate source behavior.

`UIOrgChart` is the authored uncontrolled hierarchy: `defaultCollapsed` initializes its closed set, `replaceRoot(_:at:)` replaces data while retaining that set, and count badges fold/expand branches. Fit/Actual size, Expand all, primary-mouse panning, contained horizontal scrolling and vertical page remainders follow the source. Fit ranges from 55% to 100%; there is no arbitrary zoom or tree-arrow navigation API. Enter/Space activates controls and the host owns Tab/focus/reveal. Call clock-free `prepare(width:viewportWidth:coarse:)`, then `advance(at:visible:reducedMotion:)`, followed by read-only layout/drawing. Bounds are 4,096 indexed nodes, 64 levels, 4,096 display characters per label and 65,536 dot marks. Duplicate IDs, depth and capacity issues are exposed as typed values. Canonical card glyphs are retained in layers; node position, scale and fade animate their destinations. Root content fingerprints plus metric/style bits prevent reused IDs in new models from retaining old names or roles.

### Cached local drawing layers

`DrawCommand.layer(UIDrawingLayer(id:revision:width:height:in:rotation:opacity:commands:))` records immutable commands in local coordinates starting at zero. Give each content identity a renderer-unique `id` and change `revision` whenever local commands/content change, including changed nested-layer content or presentation baked into that parent. A reset counter alone is insufficient across replacement models. Intrinsic width/height determine the raster size; destination size/position, rotation in radians about the destination center, and group opacity are presentation only and do not rerasterize a warm entry.

The shared Metal path records child private-texture prepasses before their parent pass in the same command buffer. It samples premultiplied pixels, applies group opacity once, and retains parent scissor/rounded-clip coverage. There is no per-frame image export, CPU readback or desktop capture. Backdrops inside a cached layer sample already composed local pixels, not the parent scene behind its moved destination. Hits and accessibility metadata remain outside cached pixels and must follow current presentation geometry.

`UIDrawingLayer.Limits` exposes 4,096 physical pixels per axis, depth 8, 100,000 aggregate commands, 16 cached textures, 64 MiB cached payload and 4,096 prepared surfaces per frame. The renderer separately bounds distinct prepared layer payload to 64 MiB per frame, including nested/warm surfaces. Invalid or over-budget requests decline with rejection diagnostics; incomplete nested targets are not admitted as complete cached pixels. Existing frame cache hits are pinned before cold admission, and extra successful surfaces can be frame-only when the bounded cache is full. Submitted GPU work can retain released textures until completion; these limits describe payload accounting rather than total GPU/driver memory.

Cache identity includes intrinsic/pixel dimensions, the resolved semantic palette and sampled literal sentinels, descendant prepared-image generations and local material policy. Keep the color resolver stable for an entire frame. If a custom resolver changes literal colors or role/alpha combinations without changing those sentinels, bump affected layer revisions or call `MetalRenderer.releaseDrawingLayerTextures()` before the next frame. Prepared-image keys are immutable while retained; release/reupload or use a new key for new pixels. `retainPreparedImages(in:)` finds descendants recursively. Ordinary file-image paths keep the renderer's immutable-path cache policy. `drawingLayerRenderCount`, `drawingLayerAllocationCount`, `drawingLayerTextRasterizationCount`, `drawingLayerRejectedCount` and current cached bytes/count expose cold work and retention; warm motion within cache capacity performs no child encode or glyph rasterization.

At batch 16, Sting supplied exact `LAYOUT_BOARD`, `layoutEvents()` and `LAYOUT_ORG` gallery fixtures, their source captions, native editors, pointer/responder integration, feedback queue and deadline scheduling in its **145-card host** (layout cards 142–144). These helpers and the gallery application remain outside the standalone package. Native draft/selection/undo/IME, actual focus acceptance, accessibility announcements and system input remain host responsibilities. Headless model/command checks do not establish those runtime behaviors or browser-pixel parity.

Batch-16 provenance uses OneShot UI 0.13.0 commit `83a885a0c3893547752ca8f33aea8c3add2ede92`, tree `a46cb1a8340a3c3b3a0f3b52a28a43c42bad2beb`. In Sting, `.build/reference-oneshot-v0.13/BATCH16-SOURCE.json` records 16 pinned blobs, mirrored by `dist/component-batch-16/verification/reference-source-proof.json`; the verification directory holds promotion and validation evidence as it is produced. See [NOTICE.md](NOTICE.md) for source paths. This historical section describes batch-16 scope; batch-17 validation and publication status is recorded separately.

## Masonry gallery, Media cards and Avatar upload (batch 17)

`UIMasonryGallery` places ratio-reserved tiles in the shortest column, with two to five columns, category filtering, author/like captions, sibling picture/Save controls and Load more. `Item` uses `UIImageLightbox.ID` (string or finite number), prepared thumbnail/full-image keys and a **height/width** ratio. Pass `saved` for controlled ownership or `defaultSaved` for local ownership. `.saveRequested(SaveRequest)` carries a generation and proposed saved value; `completeSave(generation:success:at:)` clears busy state and applies successful changes only for the local owner. A controlled host acknowledges through `synchronizeSaved(_:at:)`. Saving succeeds with a Saved toast; successful unsaving is silent; failures produce the source save/unsave error toast. `.loadMore` asks the caller to append data through `synchronizeItems`; it does not fetch anything.

Use `measure`, then `prepare(id:in:viewport:lightboxViewport:at:available:reducedMotion:coarse:safeInsets:)`, and read-only `draw`. The ordinary readable viewport and optional full-window Lightbox viewport remain separate. Paint `drawLightbox` after containing card clips. Tile entrance, filter/load reflow, hover/press and exit motion use caller clocks and cached content. Coarse-pointer captions and Save controls remain visible. Source list/keyboard identities stay independent of geometric column placement. Gallery and Lightbox each consider at most 5,000 items and clean invalid/duplicate IDs; those collection bounds are separate from per-photo decode and image-cache limits.

`UIImageLightbox` is independently reusable: `present(items:index:origins:restoreFocus:at:)` opens it, typed `.indexChanged` proposals are acknowledged with `synchronize(items:index:origins:at:)`, and `.closeRequested` reports completed dismissal. Masonry acknowledges its embedded viewer's index proposals internally. The viewer wraps navigation, centers the current thumbnail, reserves its frame from the image ratio, and emits a generation-keyed full-image request on a subsequent host frame. Complete it with `completeImage(generation:ready:at:)`; keep the thumbnail fallback until actual prepared pixels are available. Source modal effects request scroll lock, focus trapping, initial Close focus, pointer capture and focus restoration. The host performs and acknowledges those real native actions.

The Lightbox supports arrow navigation, Escape, +/- zoom, mouse click/double-click, image pan, pinch and touch swipe gestures. Zoom is 1…4; the source pan at zoom greater than one is unbounded. Close/return-to-thumbnail, image-change and zoom motion use the source timing. Its cached image group applies group opacity once; content fingerprints invalidate changed pixels even when replacement models reuse IDs or reset counters. Availability, Reduce Motion, lost capture and teardown are explicit model inputs; no timer, display link or native window is created by the SDK.

`UIMediaCard` accepts typed optional image/title/description/tag/duration/date/author content, loading/index, and controlled `bookmarked` or local `defaultBookmarked`. Only its bookmark is actionable: the article does not invent a link or playback action. `toggleBookmark`/`activate` emit `.bookmarkChange(Bool)`; `synchronize(bookmarked:at:)` acknowledges the prop or returns to retained local state. `measure`/`prepare` cache wrapping, image/badge geometry and canonical drawing commands; hover lift, entrance and bookmark pop transform cached layers. Loading exposes matching skeleton geometry and busy metadata, with shimmer only while visible and motion is allowed. Content strings are bounded to 4,096 characters and index to 0…128.

`UIAvatarCropper` is the source component behind Avatar upload. The host supplies a prepared image key plus oriented natural dimensions. Drag/physical-arrow movement is clamped to keep the 140-unit circular crop covered inside its 160-square area. Zoom is 1…3, with slider, wheel, +/- and pinch input; 48/32/22-unit previews update without PNG encoding. Choose emits a typed current `ChooseRequest`; use `completeChoice`, `failChoice` or `cancelChoice` after the real native outcome. Optional export is disabled unless requested by the host. When enabled, a 250 ms quiet deadline emits an `ExportRequest` describing a transparent 256-square circle in **original oriented image coordinates**. Only a matching image/crop generation may complete; there is no upload endpoint or SDK file chooser/export writer.

Default photo limits are **15 MiB**, **40 million pixels** and **16,384 per axis**. Native code must check type/byte count and image-header dimensions before bounded decode, preserve orientation, reject stale completions, and retain the full accepted original for fractional crop export. A downsampled preview alone cannot establish the exact original crop. Source errors remain typed values/messages. `isAnimating` and `nextDeadline` separate visible motion from logical save, image and export work; stale/nonfinite clocks are rejected before mutation. Hosts also own genuine focus/IME/accessibility, cancellation and deadline scheduling.

### Prepared artwork and native host boundary

`UIMediaArtwork.Recipe(kind:width:height:seed:palette:quality:)` exposes a stable `.key`, dimensions and validation. `commands(for:)` is an explicit preparation API for the five source kinds (mountains, sea, city, dunes, abstract), all eight palettes and source Mulberry32/random-consumption order. Generate each requested resolution separately: source pixel-step geometry changes the random sequence, so scaling a thumbnail is not the full-resolution recipe. Terrain uses safe monotone strips, not concave fan fills. Recipes allow positive dimensions up to 4,096 per axis; the current Metal prepared-image uploader accepts up to **2,048 per axis**. The largest exact gallery full image is 1,100×1,760 and fits that uploader. Quality participates in identity; procedural commands/native cache pixels are pre-JPEG RGBA, without a browser-specific JPEG byte-equivalence claim.

Prepare immutable pixels outside drawing, call `MetalRenderer.prepareImage(_:key:)`, then check **`hasPreparedImage(_:)`** before acknowledging readiness to a model. `retainPreparedImages(in:)` can evict unused textures, so a host must restore residency from retained pixels before drawing a returning key. Never reuse an immutable key for a different chosen photo. Existing layer limits remain 16 cached textures/64 MiB, 4,096 physical pixels per axis and depth 8; those bounds do not promise an unbounded image cache or total driver-memory cap.

Sting owns the exact source fixtures and native adapters outside this package: 16 initial gallery items plus batches of eight up to 40, local 350 ms save completion, the four original Media cards gated by image readiness and 900 ms after once-20%-visible, and city artwork seed 44/palette 2 for Avatar upload. Its worker actor prepares/cache-bounds CPU artwork once per recipe; its native host uploads immutable pixels, opens a genuine single-image sheet only for a Choose effect, validates headers, retains one accepted full original and optionally encodes PNG away from drawing. The worker cache and host pixel store each bound retained artwork to 64 entries/64 MiB; selected originals, returned Data and GPU/in-flight references have separate lifetimes. At batch 17, the gallery contained **148 cards**: Masonry gallery 145, Media cards 146 and Avatar upload 147. These fixtures/adapters perform no network upload or provider request.

Batch 17 uses OneShot UI 0.13.0 commit `83a885a0c3893547752ca8f33aea8c3add2ede92`, tree `a46cb1a8340a3c3b3a0f3b52a28a43c42bad2beb`. The focused manifest has **17 pinned blobs**, including `src/lib/icons.tsx`; see [NOTICE.md](NOTICE.md). Sting records evidence in [dist/component-batch-17/verification](https://github.com/lambda-run/sting-swift/tree/main/dist/component-batch-17/verification) as it is produced. This section does not assert final tests, image review or publication completion. Native focus, IME, VoiceOver, file sheets and physical input remain manual or isolated-machine checks; headless/offscreen checks do not establish full browser-pixel parity.



## Data grids and binary inspection

`UIDataGrid` owns keyed rows/columns, controlled proposals and acknowledgments, recursive AND/OR filtering, text grammar, smart-case rg search, grouped totals, include/exclude selection, edits, column ordering/pinning/visibility, CSV requests and generation-keyed deletion Undo. `UIDataGridView`, `UIDataGridLayout` and `UIDataGridDrawing` prepare visible cells, scroll geometry, Bricks/Text/Blocks, keyboard/pointer interactions and native field descriptors. `UIDataGridServer` is a local injected-clock fake provider with Pages/Infinite modes, captured failures, Retry and stale-generation rejection. Its substring query semantics differ from loaded-cell rg highlighting. `UIDataGridFixtures` supplies the seeded 36/12,000/50,000-row data; large specimens mount lazily and warm scrolling retains query/prefix/cell caches.

Inject `Options.searchClock` or fixture/server `searchClock` to enforce the 120 ms search pass. Queries/cell prefixes are bounded to 200/500 UTF-16 units. Native ICU regex and collation differ from JavaScript RegExp/Intl, and a synchronous individual match cannot be interrupted. CSV requests use BOM/CRLF and formula escaping; hosts acknowledge actual save results. Each deletion's Undo generation restores its own rows while retaining later edits and new rows.

`UIBinaryBuffer`, `UIBinaryAlgorithms`, `UIBinaryHexEditor`, `UIByteMap`, `UIEntropyMap` and `UIBinaryView` provide immutable original bytes, sparse overwrite patches, nibble/ASCII editing, Undo/Redo/Revert, wildcard/text search, addresses, copy formats, endian inspection,70-bit LEB128/zigzag and Hilbert/entropy views. Original-data maps/entropy remain independent of patches; inspection/search/copy use effective edited bytes. Compact layouts use Map/Entropy/Hex tabs. `UIBinaryScrollbar` supplies physical thumb geometry/drawing/hits; `UIBinaryHexEditor.scrollbars`, `isDraggingScrollbar` and `scrollPhysical(to:at:)` connect it to the existing pointer host. The scaled physical scrollbar preserves byte-exact logical wheel/key scrolling beyond 8,000,000 px.

The 100 MiB synthetic specimen is a generation-guarded local CPU job; installation checks ownership. No file is opened or executed. Models use caller time and effects; native text/IME, focus, capture, clipboard writes, context menus and CSV panels belong to the host. Batch 18 maps gallery cards 148/149/150 (151 total). Final headless evidence: `dist/component-batch-18/verification/validation.json`. The repository commit containing these files identifies the published revision. Routine package/catalog checks and optional offscreen rendering create no application/window or desktop input. Native responder/IME/OS interaction and full browser/variant parity remain separate limits.


## Address autocomplete, mega menus and AI canvas

`UIAddressAutocomplete` supplies the local four-field address form and exact suggestion matching. `UIAddressAutocompleteLayout` and its drawing adapter keep real native editor content frames, inline list rows, bottom-only popup reveal, IME-aware selection, retained popup scrolling, and staged 0/90/180 ms autofill with 900 ms feedback. The model owns caller-clock jobs; the host acknowledges actual focus. `UIAddressAutocompleteFixtures` contains ten authored local records. There is no geocoder or network provider.

`UIMegaMenu` prepares caller-measured native panels and safe typed links, with controlled/uncontrolled open state, cached content identity, spatial keyboard navigation, hover close deadlines, panel retention and interruptible motion. Controlled proposals wait for acknowledgment. Hosts own actual responder acceptance and navigation. `prepareFocus(id:at:)` reveals a logical item and emits an intent; it does not acknowledge a native responder. `UIMegaMenuFixtures` supplies Products/Solutions/Resources. The catalog deliberately mounts an interactive uncontrolled specimen because the upstream showcase pins Products without an open-change handler; separate tests retain that literal controlled behavior.

`UIAICanvas` owns document versions, line questions, generation-checked provider requests, reply streaming, edit diffs, draft input, retries and copy intent. Inject monotonic time and random samples; drawing never samples random values. Read-only code lines retain a normal keyboard stop without an assistant; `prepareFocus(id:at:)` prepares their reveal before genuine responder acknowledgment. The source showcase uses exact whole pricing documents and a 700 ms local scripted provider; the shared component performs no network requests or timers. `UIAICanvasHighlight` is the bounded HTML/CSS lexer. `UIAICanvasPreview` prepares sanitized arbitrary HTML/CSS, theme variables and CSP. `UIAICanvasPreviewHost` in OneShotUIAppKit is an isolated, nonpersistent, script-disabled platform content provider. Native Metal draws the component chrome, chat, code and diff; the platform provider renders only authored HTML/CSS content. It supplies no React or TypeScript runtime and does not create a window or activate an app. Actual platform preview, CSS-radio behavior, focus, IME and physical scroll checks remain manual or isolated-machine checks; CPU tests validate the document/security/state contract without instantiating WebKit.

Sting owns catalog mounts 151/152/153, shared card heights, native editor/preview adapters and host effects outside this package. Final headless evidence: `dist/component-batch-19/verification/validation.json`. The repository commit containing these files identifies the published revision. Presence does not certify complete browser/variant or native OS parity.

The native Solutions menu stacks categories when its three 150-point columns cannot fit. Canvas badges use the same monospaced metrics as their drawing. The gallery keeps reply sampling deterministic; callers can inject random samples for the source skipped-word rhythm.


## Tabbed code and inline dates

`UICodeTabs` composes the pinned code-header tabs and highlighted, numbered code rows. It includes the four exact showcase examples (JavaScript, Python, cURL and Response), controlled or default selection, keyboard navigation, cached syntax/metrics, horizontal strip/code scrolling and interrupted height motion. Hosts inject monotonic time, honor focus intents only after actual responder acceptance, and acknowledge exact clipboard requests by generation. Copy feedback starts on successful or failed completion; no clipboard, timer or OS access occurs in the model. The source CodeTabs has no wrap or expand controls.

`UIInlineDatePicker` composes `UITypedDateField` and `UIDateCalendar` for single or ranged dates, typed-month jumps, range dragging, inclusive day counts, clear, constraints and retained calendar state across mode changes. The source itself uses en-GB day/month/year fields and ASCII digits, despite its showcase caption mentioning locale order/digits. Native text adapters own real IME, validation, undo and focus. `UIDateCalendar.prepare(...fillWidth:true)` is an additive layout option; existing calendar callers keep their measured width. Native focus, IME, VoiceOver and physical drag/wheel behavior require manual or isolated-machine runtime checks.

The independent Swift package contains these reusable components; the Sting checkout owns catalog cards 154 and 155 and the native gallery host. Reference: OneShot UI 0.13.0, commit `83a885a0c3893547752ca8f33aea8c3add2ede92`.


## Scripted terminal, model comparison and compact audio

`UITerminal` renders supplied command/output rows with reserved final wrapping, replay generations, sampled 28–68 ms UTF-16 typing delays, command/output pauses and discrete cursor deadlines. It never executes a command. The model receives caller time and delay samples; cached native drawing does no random sampling. The catalog fixture uses deterministic timing.

`UIModelComparison` preserves concurrent first-token/word timing, reserved response space, source metrics, viewport autorun, replay and generation-checked asynchronous voting. Hosts record votes through typed effects; only an acknowledged true result produces success feedback. Restarting streams preserves an existing vote request, matching the reference. The catalog uses the exact three-model fixture and 300 ms local vote callback.

`UIAudioTrack` and `UICompactAudioPlayer` provide shared-track mini controls and independent voice-note controls, rates, seeking, pointer cancellation and genuine provider acknowledgments. Native playback belongs to the host: models never open a decoder or claim successful playback from a request. Sting's AVAudioPlayer adapter enforces one playing audio session, preserves full/mini synchronization, and keeps mounted playback when scrolled offscreen. Its source-generated 24-second local fixture and native adapter remain in the Sting checkout. Headless audio snapshots are explicit layout/provider fixtures, not evidence of physical audio playback. Native focus, VoiceOver, sound-device and physical pointer behavior remain isolated/manual checks.


## Split panes, virtual trees and composable accordions

`UISplitPane` provides measured horizontal/vertical child rectangles and an adjustable separator. It preserves nested composition, container-width stacking, minimum collapse, source magnet stops and Alt bypass, pointer leases, reset and keyboard snaps. Callers prepare and draw arbitrary children within the returned pane rectangles. Focus, capture, announcements and haptics remain typed host effects; the core never changes the system responder.

`UIVirtualTree` indexes immutable nested documents once and caches the expanded-row index and prefix geometry. Scrolling prepares only a bounded mounted window with source overscan and a retained selected row. It supports fold/thread controls, Page/Home/End navigation, selection separate from native focus acknowledgment, coarse targets, scrolling containment and permanent disposal. The catalog includes the exact seeded monorepo fixture: 10,229 nodes and 227 folders.

`UIComposableAccordion<Panel>` supports caller-owned interactive panel values, controlled/default single or multiple selection, collapsible and disabled triggers, retained mounts and clipped panel input. Height, opacity and chevron clocks follow the pinned source's independent timings; open content size changes animate. Cached viewport-visible layer tiles preserve group opacity for wide or tall panels without a whole-panel raster allocation. Native hosts acknowledge actual focus and clear an invalidated panel focus.

These components translate OneShot UI 0.13.0 at `83a885a0c3893547752ca8f33aea8c3add2ede92`. Sting owns catalog cards159–161 and native event adapters; the package contains the reusable models and drawing. Headless model/layout and private-texture checks do not certify native VoiceOver, focus, physical input or every browser variant.

## Form submission and unsaved drafts

`UIForm` registers ordered native field values, including repeated names, tracks required/custom validity, emits first-invalid focus/reveal intents, and produces ordered `Entry` records for submission. Registration preserves the latest defaults for Reset. The host supplies actual values and native focus acknowledgments; the model performs no network request.

`UIFormDraft<Value>` captures a save request's value snapshot and acknowledges it by generation/token. Edits made while that snapshot is saving remain dirty after acknowledgment. Reset and disposal reject stale work. `UIProfileDraft` provides the authored profile fixture and validation; `UIUnsavedChangesBar` supplies finite caller-clocked entry/exit, message fade, validation shake and reduced-motion settlement. The gallery's 800ms save is an explicit local demonstration, not remote persistence.

The native catalog now exposes Form submission, Form with unsaved changes and the basic `UIDataGridFixtures.basic()` example as cards 162–164. The existing reusable grid engine supplies sorting, filtering, grouping, selection, native editing and export intents. Native editors, providers, frame scheduling and real IME/VoiceOver validation remain host responsibilities. Scoped example coverage does not establish every browser/platform variant.

Mega-menu chrome and panel raster revisions use sorted command encoding, so independently prepared equivalent content retains identical GPU cache identity.

## Composed navigation and overlays

`UICollapsibleSidebar` owns controlled/default selection and collapse, responsive icon rails, narrow-frame overlay navigation, source width/label/page motion, moving selection, count badges, and delayed animated tooltips. Hosts supply arbitrary page content through the drawing closure and acknowledge real focus separately. A visible sidebar can handle the bracket hotkey while preserving editable/IME input.

`UIMobileTabBar` is independent of device previews: arbitrary items, controlled/default value, optional raised action, safe-area geometry, current-page accessibility, indicator/icon/badge/action motion and caller-clocked reduced-motion settlement. Its action emits an intent; the gallery displays the authored local toast without creating a post.

`UIOverlayParts.Root<Content>` supplies composable triggers, semantic title/description/header/footer/close/action parts and caller-owned content. Dialog, Sheet, AlertDialog, Popover, Tooltip and HoverCard keep controlled ownership, event veto, placement, nested admission, focus requests with genuine acknowledgment, scroll/reveal and disposal. Per-kind source motion retains continuous poses during interrupted entry/exit; scrims have their own timing. The catalog's 700ms archive provider is explicitly local. Native text clients, actual window focus, IME, VoiceOver, OS input and provider I/O remain host responsibilities.

The native catalog has 168 examples; source fixture coverage is scoped and does not establish every browser/platform/locale variant. The full catalog application still lives in Sting.

## Native editors and caller-defined workflow machines

`UIMentionsInput` and `UIMentionsDocument` preserve authenticated mention/command runs, UTF16 selections, list queries, typed sends and lifecycle generations. `UIMentionsLayout` and finite motion drive CPU/Metal chips; `NativeMentionsInput` supplies real AppKit attachments, IME, selection, plain foreign input and undo. Hosts own actual focus and provider callbacks.

`UIWorkflowMachinesGraph`, `UIWorkflowMachinesEngine` and `UIWorkflowMachinesState` accept ordered caller definitions, guards, fork/join, capacity queues, HITL, emissions, metering and graph replacement. Cached source layout, reversible bounded presentation motion, source queue/log, finite clocks, clipped panning and COW view ownership replace the earlier fixed-fixture limitation.

`UIRichTextEditor` and `UIRichTextNativeEditor` add genuine native WYSIWYG formatting, selection bubble/link, toolbar/Markdown shortcuts, inert HTML sanitization, plain paste/sanitized external drop and revision-checked save intents. Paragraph style and stable quote/list/item ancestry now survive supported native attributed edits and formatting. Foundation-only storage conversion tests nested edits and Return/outdent. Native focus, IME and Undo runtime still require manual or isolated-machine checks.

The native catalog has 177 cards. Tests/rendering are scoped, headless evidence; actual AppKit focus/IME/VoiceOver/Undo runtime remains a manual or isolated-machine boundary. The full native catalog host still lives in Sting.

## Settings and keyboard shortcuts

`UISettingsPage` provides typed settings sections and rows, per-row save sequences, text debounce, failure rollback, and caller prop reconciliation. Its layout/drawing/motion helpers implement responsive roving navigation and finite directional entry. Hosts own actual persistence and theme changes. `UIShortcutSheet` and `UIShortcutSheetDialog` provide inline grouped keycaps and a controlled modal using shared `UIOverlayParts` presence, keyboard handling, and focus effects. Displayed bindings never execute implicitly.

## AI conversations, composer and supplied voice text

`UIAIChatState`, `UIAIChatCoordinator` and `UIAIChatExecution` separate typed stream reduction from real AsyncSequence execution and generation-tagged delivery. `UIAIStreamDecoder` supports source SSE/NDJSON framing, with limits and termination diagnostics. `UIConversation`, `UIChatMessage` and `UIPromptInput` provide reusable virtualized conversations, message parts and prompt attachments. `UIAssistantChat` and `UIAgentComposer` provide scripted or host-driven replies, rich content and a configurable queued composer. `UIVoiceInput` visualizes supplied speech text and listening state; it does not capture a microphone. `UIAITextInput` supplies plain native AppKit editing, readonly selection, file paste/drop and exact wheel remainders.

Gallery providers and tool approvals are local fixtures, not external service operations. Native focus/IME/clipboard/file interaction remains a manual validation boundary. Full Sting adoption and the standalone catalog host remain separate work.

## Message presentation and attachment presence

`UIChatMessage.Header` and the drawing avatar callback configure native assistant names and avatar content. `UIConversation` keeps per-message header metrics in its virtualized measurement cache. `UIAttachmentChip`/`UIAttachmentChipDrawing` share prepared preview, name, decimal byte size, remove and upload-progress presentation between draft and sent files. `UIAttachmentPresence` provides finite host-clocked entry/exit/progress, and `UIPromptInput` retains outgoing presentation without resubmitting removed files. Hosts pass visibility and Reduce Motion and own native files/URLs.

## Numeric Gregorian date presentation

`UIDateSegmentsPresentation(localeIdentifier:)` resolves date order, literal separators and decimal digits once. Pass it to typed date/time fields or segment configuration; internal values and serialized ISO dates/time stay canonical. Unicode decimal insertion, paste and full native undo/committed-text reconciliation share one engine. Existing defaults remain day/month/year with Latin digits. This numeric Gregorian presentation does not imply translated labels/validation, alternate calendar systems or RTL navigation.

## Independent timeline views

`UISwimlanes`, `UIStateRibbon`, `UITagJournal` and `UIChartWithJournal` accept arbitrary tags, kinds and ranges. `UITimelineLink` shares active annotation state without moving focus. Call lanes.prepare(in:), journal.prepare()/synchronize and ribbon.prepare before drawing; cached arrays survive scrolling and linkage updates. Hosts own actions, data mutation, frame clocks and wheel remainder propagation. ChartWithJournal accepts a native chart drawing callback and stacks below640px.

## Shared native math layout

On CoreText platforms, `MathTypesetting` lays out offline TeX expressions and appends shared draw commands to any `ControlDrawing` buffer. `ascent`, `descent`, `width` and `height` let a host align inline formulas with text; height includes six points of vertical padding. Fractions, scripts, roots, boxes and common matrix/aligned environments preserve the native Sting layout. Unsupported syntax retains its literal source. Hosts retain ownership of Markdown delimiters, wrapping, selection and copy actions.

## Shared presentation values and text

`UIAppearanceValues` owns palettes, glass material values and saved appearance fields; applications can keep their own strict settings validation. `DrawCommand.resolvingColors(with:)` bakes a `UIColorTheme` into immutable commands and layers. `UIInlineMarkdown`, `UIInlineMathMarkup` and `UILinkTarget` retain inline styles, exact formula delimiters and the existing link policy.

`UISourceTextRenderer` draws into any `UISelectableDrawing`, including `UISelectableDrawingList<Action>`, with the caller’s action vocabulary. `UISelectableLine`, `UISelectableDocument` and `UITextSelection` preserve logical UTF-16 offsets, tabs and streaming selection reconciliation. Applications retain resource projection, window handling and input dispatch.

## Timeline selection feedback

Call `UISwimlanes.advance`, `UITagJournal.advance`, `UIStateRibbon.prepare`, or `UIChartWithJournal.advance` before drawing to sample finite 150ms selection feedback. `isAnimating` and `nextDeadline` let hosts stop idle frames. Pass visibility and reduced-motion settings; mounting, hiding and reentry settle immediately. Rings and journal backgrounds preserve semantic colors, input regions and immediate accessibility state.

### Localized 12-hour markers

`UIDateSegmentsPresentation(localeIdentifier:)` resolves locale AM/PM symbols alongside numeric date order and digits. Pass the presentation to `UITypedTimeField` or `UIZonedDateTime`. Full committed symbols and unambiguous prefixes work in the period segment; shared prefixes remain drafts until distinguished. Complete paste prefers the longest canonical symbol over overlapping symbols and English aliases. Values remain canonical 0/1 and ASCII ISO time strings. The source presentation still uses `am` / `pm`; older Codable payloads decode with those defaults.

Both period widths are measured once, so changing between them does not shift editor geometry. Calendar language, translated validation/field labels, locale-specific time ordering and full RTL layout are not provided by this change.
