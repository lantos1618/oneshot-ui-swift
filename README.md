# OneShotUI for Swift

Native Swift components for charts, data grids, editors, navigation, and agent workflows. OneShotUI supplies component state, drawing commands, and hit regions. Your app controls presentation and input.

[Install](#install) · [Agent Ops](#agent-ops) · [Earth](#earth) · [Kanban](#kanban)

## Demos

### Agent Ops

Trace simulated jobs across agent teams and see what happens when a human approval clears.

![Agent transit map with moving jobs, queue counts, and an approval event.](media/agent-ops.gif)

### Earth

Spin the globe and highlight a route to see its path and latency.

![Rotating dot globe with animated routes between cities and a latency list.](media/earth.gif)

### Kanban

Move a card into Review and watch the board reflow.

![A Kanban card lifts from Backlog and settles into Review.](media/kanban.gif)

## Install

Requires Swift 6.2, macOS 14+ or iOS 17+. OneShotUI has no external package dependencies.

Add the package and select the products your target uses in `Package.swift`:

```swift
// In the package's dependencies array
.package(url: "https://github.com/lantos1618/oneshot-ui-swift.git", branch: "main")

// In your target's dependencies array
.product(name: "OneShotUI", package: "oneshot-ui-swift")
```

| Product | Use it for |
| --- | --- |
| `OneShotUI` | Shared component state, layout, drawing, and motion |
| `OneShotUIMetal` | Rendering drawing commands with Metal on macOS |
| `OneShotUIAppKit` | Native text editing and window adapters on macOS |

On iOS, use the shared core with your own renderer.

## Draw a chart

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

The result contains `drawing.commands` for the renderer and `drawing.hits` for the host to route input. To change the highlighted candle, update `selectedIndex` and draw again.

## Package and host boundary

Your app chooses a renderer and supplies its theme, animation clock, native input, and accessibility integration. Use `ControlRegion.acceptsInput` for pointer and keyboard routing, and retain the full hit list for accessibility.

The interactive catalog and offscreen renderer live in the Sting checkout under `impl/swift/Examples`. To run the package's headless tests from the package root:

```sh
swift test --jobs 2 --no-parallel
```

See [NOTICE.md](NOTICE.md) for source attribution. This package includes no license file.
