import Testing
@testable import OneShotUI

struct AttachmentChipTests {
    private func file(_ id: String = "a", name: String = "photo.png", size: Int? = 2400)
        -> UIAIFilePart
    { .init(id: id, name: name, mediaType: "image/png", size: size) }

    @Test func finiteEntranceDoesNotReplayForUnchangedLogicalFiles() {
        var motion = UIAttachmentPresence()
        let image = file()
        motion.synchronize(files: [image], at: 1)
        #expect(motion.pose(id: image.id) == .init(opacity: 0, scale: 0.85))
        #expect(motion.nextDeadline != nil)
        motion.synchronize(files: [image], at: 1.1)
        let pose = motion.pose(id: image.id)
        #expect(pose.opacity > 0 && pose.scale > 0.85)
        motion.synchronize(files: [image], at: 1.15)
        #expect(abs(motion.pose(id: image.id).scale - 1.003) < 0.0001)  // pinned sample16 = 1.020
        motion.synchronize(files: [image], at: 1.31)
        #expect(motion.pose(id: image.id) == .init())
        #expect(motion.nextDeadline == nil)
        motion.synchronize(files: [image], at: 50)
        #expect(motion.pose(id: image.id) == .init())
        #expect(motion.nextDeadline == nil)
    }

    @Test func removalsRetainTheirSlotThenReleaseWithoutAHistoryCache() {
        let a = file(), b = file("b")
        var motion = UIAttachmentPresence(files: [a, b])
        motion.synchronize(files: [b], at: 1)
        #expect(motion.files.map { item -> String in item.id } == ["a", "b"])
        #expect(!motion.pose(id: "a").interactive)
        motion.advance(at: 1.075)
        #expect(abs(motion.pose(id: "a").opacity - 0.5) < 0.001)
        #expect(abs(motion.pose(id: "a").scale - 0.925) < 0.001)
        motion.advance(at: 1.151)
        #expect(motion.files == [b] && motion.nextDeadline == nil)
        motion.synchronize(files: [a, b], at: 2)
        #expect(motion.pose(id: "a").opacity == 0)
        #expect(motion.pose(id: "b") == .init())
    }

    @Test func hiddenReducedAndInvalidClockSamplesSettleWithoutReplay() {
        let a = file()
        var motion = UIAttachmentPresence()
        motion.synchronize(files: [a], at: 1)
        motion.advance(at: 1.05, visible: false)
        #expect(motion.pose(id: "a") == .init() && motion.nextDeadline == nil)
        motion.synchronize(files: [a], at: 2, visible: true)
        #expect(motion.pose(id: "a") == .init())
        motion.synchronize(files: [], at: 3, reducedMotion: true)
        #expect(motion.files.isEmpty && motion.nextDeadline == nil)
        motion.synchronize(files: [a], at: .nan)
        motion.synchronize(files: [a], at: 2)
        #expect(motion.files.isEmpty)
        motion.synchronize(files: [a], at: 4, reducedMotion: true)
        #expect(motion.pose(id: "a") == .init() && motion.nextDeadline == nil)
    }

    @Test func progressIsClampedRetargetableAndHasAFiniteDeadline() throws {
        let a = file()
        var motion = UIAttachmentPresence(files: [a])
        motion.synchronize(files: [a], uploadProgress: ["a": 0.2], at: 1)
        motion.synchronize(files: [a], uploadProgress: ["a": 1.5], at: 2)
        motion.advance(at: 2.1)
        let intermediate = try #require(motion.chip(id: "a"))
        #expect(try #require(intermediate.uploading) > 0.2)
        #expect(try #require(intermediate.uploading) < 1)
        #expect(try #require(intermediate.uploadOpacity) < 1)
        #expect(motion.nextDeadline != nil)
        motion.advance(at: 2.251)
        let finished = try #require(motion.chip(id: "a"))
        #expect(
            finished.uploading == 1 && finished.uploadOpacity == 0 && motion.nextDeadline == nil)
        motion.synchronize(files: [a], uploadProgress: ["a": .nan], at: 3, reducedMotion: true)
        #expect(motion.chip(id: "a")?.uploading == 0)
    }

    @Test func uploadTweenUsesMotionEaseOutRatherThanTheThemeCurve() throws {
        let a = file()
        var motion = UIAttachmentPresence(files: [a])
        motion.synchronize(files: [a], uploadProgress: ["a": 0], at: 1)
        motion.synchronize(files: [a], uploadProgress: ["a": 1], at: 2)
        motion.advance(at: 2.125)
        let chip = try #require(motion.chip(id: "a")), progress = try #require(chip.uploading),
            alpha = try #require(chip.uploadOpacity)
        #expect(abs(progress - 0.6846431875) < 0.000001)
        #expect(abs(alpha - 0.3153568125) < 0.000001)
    }

    @Test func composerUses48PointTilesAndRetainsPreviewOnlyThroughExit() throws {
        let a = file()
        var prompt = UIPromptInput(files: [a])
        prompt.setAttachmentPreview(id: a.id, key: "prepared.preview")
        let bounds = Rect(20, 30, 260, 400), before = prompt.layout(in: bounds)
        #expect(
            before.files.count == 1 && before.files[0].height == 48 && before.files[0].width <= 220)
        prompt.advance(at: 1)
        prompt.removeFile(a.id)
        #expect(prompt.files.isEmpty && prompt.presentationFiles == [a])
        #expect(prompt.previewKeys[a.id] == "prepared.preview")
        #expect(prompt.layout(in: bounds).bounds.height == before.bounds.height)
        #expect(!prompt.attachmentPose(id: a.id).interactive)
        prompt.update(" hello ")
        let submitted = prompt.takeDraft(busy: false)
        let draft = try #require(submitted)
        #expect(draft.text == "hello" && draft.files.isEmpty)
        prompt.advance(at: 1.151)
        #expect(prompt.presentationFiles.isEmpty && prompt.previewKeys.isEmpty)
        #expect(prompt.layout(in: bounds).bounds.height < before.bounds.height)
    }

    @Test func composerWrapsWidthsAndSettlesDirectFileMutation() {
        let files = [
            file("a", name: String(repeating: "wide", count: 30)), file("b", name: "b.pdf"),
        ]
        var prompt = UIPromptInput()
        prompt.advance(at: 10, visible: false, reducedMotion: false)
        prompt.files = files
        let layout = prompt.layout(in: Rect(0, 0, 240, 500))
        #expect(layout.files.count == 2)
        #expect(layout.files[0].width <= 216 && layout.files[1].y > layout.files[0].y)
        #expect(prompt.attachmentDeadline == nil)
        prompt.advance(at: 11, visible: true, reducedMotion: false)
        #expect(prompt.attachmentPose(id: "a") == .init())
    }

    @Test func transformedGeometryAndPreparedPreviewShareOnePose() throws {
        let rect = Rect(100, 50, 200, 48), pose = UIAttachmentChip.Pose(opacity: 0.5, scale: 0.85)
        var list = DrawingList<ControlAction>(width: 400, height: 200)
        UIAttachmentChipDrawing.draw(
            .init(file(), previewKey: "prepared.image", uploading: 1.7), in: rect, id: "chip",
            pose: pose, removeValue: "remove", removeVisible: false, into: &list)
        let layer = try #require(
            list.commands.compactMap { command -> UIDrawingLayer? in
                if case .layer(let value) = command { return value }
                return nil
            }.first)
        #expect(layer.destination == UIAttachmentChipDrawing.transformed(rect, pose: pose))
        #expect(layer.opacity == 0.5)
        #expect(
            layer.commands.contains { command -> Bool in
                if case .preparedImage(_, let key, let alpha) = command {
                    return key == "prepared.image" && alpha == 1
                }
                return false
            })
        let remove = try #require(list.hits.first { hit -> Bool in hit.value == "remove" })
        #expect(layer.destination.contains(remove.rect))
        #expect(abs(remove.rect.width - 18 * 0.85) < 0.0001)
        let progress = try #require(
            list.hits.first { hit -> Bool in hit.accessibilityRole == .progressbar })
        #expect(progress.accessibilityValue == 100 && !progress.acceptsInput)
        list.commands = []
        list.hits = []
        UIAttachmentChipDrawing.draw(
            .init(file()), in: rect, id: "chip",
            pose: .init(opacity: 0.7, scale: 0.9, interactive: false), removeValue: "remove",
            into: &list)
        #expect(list.hits.isEmpty && !list.commands.isEmpty)
    }

    @Test func identityDrawsDirectlyAndDecimalSizesMatchPinnedFormatter() {
        #expect(UIAttachmentChipDrawing.fileSize(999) == "999 B")
        #expect(UIAttachmentChipDrawing.fileSize(2400) == "2 KB")
        #expect(UIAttachmentChipDrawing.fileSize(2_400_000) == "2.4 MB")
        #expect(UIAttachmentChipDrawing.fileSize(2_400_000_000) == "2.4 GB")
        var list = DrawingList<ControlAction>(width: 300, height: 100)
        UIAttachmentChipDrawing.draw(
            .init(file(), previewKey: "injected"), in: Rect(10, 20, 200, 48), id: "chip",
            into: &list)
        #expect(
            !list.commands.contains { command -> Bool in
                if case .layer = command { return true }
                return false
            })
        #expect(
            list.commands.contains { command -> Bool in
                if case .preparedImage(let rect, let key, _) = command {
                    return rect == Rect(14, 24, 40, 40) && key == "injected"
                }
                return false
            })
        #expect(
            UIAttachmentChipDrawing.width(
                file(name: String(repeating: "a", count: 100)), availableWidth: 100) == 100)
    }
}
