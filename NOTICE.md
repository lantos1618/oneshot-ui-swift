# Source provenance

OneShotUI for Swift was extracted from Sting as a standalone Swift package. It includes native adaptations of component behavior, chart geometry, statistical formulas, and example data from [lantos1618/oneshot-ui](https://github.com/lantos1618/oneshot-ui).

The source comments identify these reference revisions. At OneShot UI 0.13.0, commit 83a885a0c3893547752ca8f33aea8c3add2ede92, UISankeyChart adapts src/lib/network.tsx, UIConfidenceField and UIThinkingSteps adapt src/lib/ai.tsx, UIHoldToConfirm adapts src/lib/feedback.tsx, and UIInstallCommand adapts src/lib/code.tsx. UIAgentPlan adapts src/lib/ai.tsx, UIInlineEdit adapts src/lib/overlay.tsx, and UIImageCompare adapts src/lib/media.tsx. UICitation and UIPermissionRequest adapt src/lib/ai.tsx; UIDiff adapts src/lib/code.tsx. UISourcesPanel adapts src/lib/ai.tsx, UICarousel adapts src/lib/media.tsx, and UIMotionPlayground adapts src/examples/playground.tsx with the native spring sampler derived from src/lib/helpers.tsx. UIMonthYearPicker adapts src/lib/pickers.tsx; UIMagnet and UIMagnetSlider adapt src/lib/magnet.tsx and src/lib/inputs.tsx; UISignaturePad and UISignaturePNG adapt src/lib/editor.tsx, with normalized stroke resizing and native transparent PNG encoding.

- **OneShot UI 0.13.0**, commit [83a885a0c3893547752ca8f33aea8c3add2ede92](https://github.com/lantos1618/oneshot-ui/tree/83a885a0c3893547752ca8f33aea8c3add2ede92): `UIAgentTransitMap` adapts `src/lib/aiagent.tsx` and the train in `src/examples/transit-sim.tsx`; `UITransitSimulation` adapts the six authored workflows in `src/examples/workflows.tsx`; `UITraceWaterfall` adapts `src/lib/trace.tsx`; and `UISubscriptionDiagram` adapts the subscription fixture in `src/showcase/DiagramsSection.tsx` and `src/lib/statechart.tsx`.
- **OneShot UI 0.9.0**, commit [e264afeccfda37d0f828feabb68f981a0dc3839d](https://github.com/lantos1618/oneshot-ui/tree/e264afeccfda37d0f828feabb68f981a0dc3839d): chart implementations and data, statistical helpers, network/process canvases, and workflow behavior.
- **OneShot UI 0.8.0**, commit [3c43bd454aab83e316a532934dde9af033497ab8](https://github.com/lantos1618/oneshot-ui/tree/3c43bd454aab83e316a532934dde9af033497ab8): the statechart reference identified in `UIStateMachine.swift`.

Individual files contain more specific reference paths and implementation notes. The Swift package does not require the original React or TypeScript runtime.

No license text is included with this package. This notice records attribution and provenance; it does not assign a license or add a license grant.
