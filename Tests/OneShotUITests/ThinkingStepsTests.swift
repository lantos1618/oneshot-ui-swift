import Testing
import OneShotUI

struct ThinkingStepsTests {
    private var fixture:[UIThinkingStep] {
        [
            .init("Read",detail:"Read the request",duration:1),
            .init("Search",detail:"Find supporting evidence",sources:["Docs","Release notes"],duration:2)
        ]
    }

    @Test func hostVisibilityPausesTheClockAndReplayClearsCompletion() {
        var model=UIThinkingSteps(steps:fixture,autoPlay:true)
        model.advance(at:100,visible:false)
        #expect(!model.hasStarted && model.current == -1)
        model.advance(at:101)
        model.advance(at:101.5)
        #expect(model.elapsed==0.5 && model.current==0 && model.isRunning)
        model.advance(at:102,visible:false)
        model.advance(at:900,visible:false)
        model.advance(at:901,visible:true)
        #expect(model.elapsed==0.5 && model.current==0)
        model.advance(at:902)
        #expect(model.elapsed==1.5 && model.current==1 && model.times==[1])
        model.advance(at:903.5)
        #expect(model.completed && !model.isAnimating && model.times==[1,2])
        let inspected=model.selectCompleted(0)
        #expect(inspected && model.selectedIndex==0)
        model.replay(at:910)
        #expect(model.current==0 && model.elapsed==0 && model.times.isEmpty && model.selectedIndex==nil && model.isRunning)
        model.advance(at:909)
        model.advance(at:.nan)
        #expect(model.elapsed==0)
    }

    @Test func detailWordsPrecedeSourceChipsAndCompletedWorkCanBeInspectedDuringPlayback() {
        let steps=[
            UIThinkingStep("First",detail:"Read these words",sources:["Docs","Notes"],duration:1),
            UIThinkingStep("Second",detail:"Still running",duration:2)
        ]
        var model=UIThinkingSteps(steps:steps,autoPlay:true)
        model.replay(at:0)
        model.advance(at:0.06)
        #expect(model.visibleWordCount==1 && model.visibleSourceCount==0)
        model.advance(at:0.12)
        #expect(model.visibleWordCount==3 && model.visibleSourceCount==0)
        model.advance(at:0.4)
        #expect(model.visibleSourceCount==1)
        model.advance(at:1.01)
        #expect(model.current==1 && model.status(at:0) == .done)
        let selected=model.selectCompleted(0)
        #expect(selected && model.isRunning && model.selectedIndex==0)
        #expect(model.visibleWordCount==3 && model.visibleSourceCount==2)
        let invalid=model.selectCompleted(1)
        #expect(!invalid && model.selectedIndex==0)
        let deselected=model.selectCompleted(0)
        #expect(deselected && model.selectedIndex==nil)
    }

    @Test func reducedMotionCompletesWithoutTimersAndAutoCollapseUsesVisibleTime() {
        var reduced=UIThinkingSteps(steps:fixture,autoPlay:true,autoCollapse:true)
        reduced.advance(at:0,reducedMotion:true)
        #expect(reduced.completed && !reduced.isRunning && !reduced.isOpen && !reduced.isAnimating)
        #expect(reduced.elapsed==0 && reduced.times==[0,0])

        var model=UIThinkingSteps(steps:fixture,autoPlay:true,autoCollapse:true)
        model.advance(at:0)
        model.advance(at:3)
        #expect(model.completed && model.isOpen && model.isAnimating)
        model.advance(at:3.5)
        model.advance(at:4,visible:false)
        model.advance(at:100,visible:true)
        #expect(model.isOpen)
        model.advance(at:101)
        #expect(!model.isOpen && !model.isAnimating)
    }

    @Test func expandedHeightStaysStableAcrossTypingInspectionAndReplay() {
        let steps=[
            UIThinkingStep("Short",detail:"Brief detail.",duration:1),
            UIThinkingStep("Long",detail:String(repeating:"All the evidence stays readable. ",count:10)+"endmarker",
                           sources:["A very long source label that needs wrapping","Second source"],duration:2)
        ]
        var model=UIThinkingSteps(steps:steps,autoPlay:true)
        for width in [180.0,294,700] {
            model.prepare(width:width)
            let initial=model.expandedHeight(width:width)
            model.replay(at:0)
            model.advance(at:0.4)
            #expect(model.expandedHeight(width:width)==initial)
            model.advance(at:100)
            let selected=model.selectCompleted(1)
            #expect(selected && model.expandedHeight(width:width)==initial)
            let bounds=Rect(0,0,width,initial)
            let geometry=model.layout(in:bounds)
            #expect(geometry.detail.map { bounds.contains($0) } == true)
            var list=DrawingList<ControlAction>(width:width,height:initial)
            model.draw(id:"thought",in:bounds,into:&list)
            let text=list.commands.compactMap { command -> String? in
                if case .text(_,let value,_,_,_)=command { return value }
                return nil
            }.joined()
            #expect(text.contains("endmarker"))
            #expect(list.hits.contains { $0.accessibilityLabel=="Source, A very long source label that needs wrapping" })
            #expect(list.hits.contains { $0.value=="thought.detail" && $0.accessibilityLabel?.contains("endmarker")==true })
            model.toggleOpen()
            #expect(model.height(width:width)==40)
            var closed=DrawingList<ControlAction>(width:width,height:initial)
            model.draw(id:"thought",in:bounds,into:&closed)
            #expect(closed.hits.map(\.value)==["thought.header"])
            #expect(closed.commands.count<15)
            model.replay(at:101)
            #expect(model.isOpen && model.expandedHeight(width:width)==initial)
        }
    }

    @Test func staticStatusesAndUnicodeTypingExposeNativeSemantics() {
        var model=UIThinkingSteps(
            steps:[.init("Waiting",detail:"Full static detail",status:.pending),
                   .init("Failure",detail:"Why it failed",status:.failed)],
            summary:"Request progress"
        )
        model.setStatus(.active,at:0)
        #expect(model.headerTitle=="Request progress" && model.status(at:0) == .active && model.status(at:1) == .failed)
        var list=DrawingList<ControlAction>(width:300,height:300)
        model.draw(id:"static",in:Rect(0,0,300,300),reducedMotion:true,into:&list)
        #expect(list.hits.first?.value=="static.header" && list.hits.first?.accessibilityExpanded==true)
        #expect(list.hits.contains { $0.accessibilityLabel=="Waiting" && $0.value=="In progress" })
        #expect(list.hits.contains { $0.accessibilityLabel=="Failure" && $0.value=="Failed" })

        var typed=UIThinkingSteps(steps:[.init("Unicode",detail:"👩🏽‍💻 café fin",duration:2)],autoPlay:true)
        typed.replay(at:0)
        typed.advance(at:0.075)
        var unicode=DrawingList<ControlAction>(width:220,height:300)
        typed.draw(id:"unicode",in:Rect(0,0,220,300),into:&unicode)
        let details=unicode.commands.compactMap { command -> String? in
            if case .text(_,let text,_,_,_)=command { return text }
            return nil
        }.joined()
        #expect(details.contains("👩🏽‍💻 café") && !details.contains("fin"))
    }
}
