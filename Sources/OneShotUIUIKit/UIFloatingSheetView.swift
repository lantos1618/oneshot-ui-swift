#if canImport(UIKit)
    import UIKit
    import OneShotUI

    /// A cached native surface: only transforms, clipping bounds and the grabber move
    /// on display ticks. Populate contentView once; defer expensive work while moving.
    @MainActor
    public final class UIFloatingSheetView: UIView, UIGestureRecognizerDelegate {
        public let contentView = UIView()
        public let surfaceView = UIView()
        public let accessoryView = UIView()
        private let grabber = UIView()
        private var link: CADisplayLink?
        private var geometry: UIFloatingSheetLayout?
        private var motion: UIFloatingSheetMotion?
        public var onSettled: ((UIFloatingSheetDetent) -> Void)?
        public var onSample: ((_ time: Double, _ position: Double, _ dragging: Bool) -> Void)?
        public var isInteracting: Bool { motion?.isDragging == true || motion?.isAnimating == true }
        public var presentedTop: Double { motion?.position ?? Double(frame.minY) }
        public var grabberColor: UIColor = .secondaryLabel {
            didSet { grabber.backgroundColor = grabberColor }
        }
        private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        public override init(frame: CGRect) {
            super.init(frame: frame)
            addSubview(surfaceView)
            surfaceView.addSubview(contentView)
            surfaceView.addSubview(grabber)
            addSubview(accessoryView)
            surfaceView.clipsToBounds = true
            surfaceView.layer.cornerRadius = 34
            surfaceView.layer.borderWidth = 1
            grabber.backgroundColor = grabberColor
            grabber.layer.cornerRadius = 2.5
            pan.delegate = self
            addGestureRecognizer(pan)
            let tap = UITapGestureRecognizer(target: self, action: #selector(toggle))
            grabber.isUserInteractionEnabled = false
            // The broad 44-point header is accessible without covering the text editor.
            let handle = UIControl()
            handle.accessibilityLabel = "Expand or collapse tray"
            handle.accessibilityTraits = .button
            handle.addGestureRecognizer(tap)
            handle.addTarget(self, action: #selector(toggle), for: .primaryActionTriggered)
            surfaceView.addSubview(handle)
            handle.tag = 7101
        }
        public required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        public func configure(
            layout: UIFloatingSheetLayout, width: Double, detent: UIFloatingSheetDetent
        ) {
            guard !isInteracting else { return }
            if geometry == layout, bounds.width == width, motion?.detent == detent { return }
            stop()
            geometry = layout
            motion = UIFloatingSheetMotion(layout: layout, detent: detent)
            transform = .identity
            frame = CGRect(
                x: layout.safe.x + (layout.safe.width - width) / 2, y: layout.top(for: .expanded),
                width: width, height: layout.expandedHeight)
            contentView.transform = .identity
            contentView.frame = CGRect(x: 0, y: 0, width: width, height: layout.expandedHeight)
            apply()
        }
        public func setDetent(_ detent: UIFloatingSheetDetent, animated: Bool = true) {
            guard let geometry, var motion else { return }
            motion.settle(
                to: detent, at: CACurrentMediaTime(), layout: geometry,
                reducedMotion: !animated || UIAccessibility.isReduceMotionEnabled)
            self.motion = motion
            apply()
            schedule()
        }
        public func stop() {
            link?.invalidate()
            link = nil
            if let geometry, var motion {
                motion.settle(
                    to: motion.detent, at: CACurrentMediaTime(), layout: geometry,
                    reducedMotion: true)
                self.motion = motion
            }
        }
        public override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { stop() }
        }
        public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            surfaceView.frame.contains(point)
                || (accessoryView.alpha > 0.05 && accessoryView.frame.contains(point))
        }
        public override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool
        {
            let point = recognizer.location(in: surfaceView), velocity = pan.velocity(in: self)
            return point.y >= 0 && point.y <= 43 && abs(velocity.y) > abs(velocity.x)
        }
        @objc private func toggle() {
            guard let motion else { return }
            setDetent(motion.detent == .expanded ? .minimized : .expanded)
        }
        @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
            guard let geometry, var motion else { return }
            let now = CACurrentMediaTime()
            switch recognizer.state {
            case .began:
                stop()
                motion.begin(at: now)
            case .changed:
                motion.drag(
                    translation: Double(recognizer.translation(in: superview).y), layout: geometry)
            case .ended, .cancelled:
                motion.end(
                    velocity: recognizer.state == .ended
                        ? Double(recognizer.velocity(in: superview).y) : 0,
                    at: now, layout: geometry, reducedMotion: UIAccessibility.isReduceMotionEnabled)
            default: break
            }
            self.motion = motion
            apply()
            onSample?(now, motion.position, motion.isDragging)
            if !motion.isDragging { schedule() }
        }
        private func apply() {
            guard let geometry, let motion else { return }
            let top = geometry.constrainedTop(motion.position)
            transform = CGAffineTransform(translationX: 0, y: top - geometry.top(for: .expanded))
            let height = geometry.bottomEdge - top
            surfaceView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
            accessoryView.frame = CGRect(x: bounds.width - 48, y: -60, width: 44, height: 44)
            accessoryView.alpha = geometry.accessoryOpacity(at: top)
            accessoryView.isUserInteractionEnabled = accessoryView.alpha > 0.05
            accessoryView.accessibilityElementsHidden = accessoryView.alpha <= 0.05
            contentView.transform = CGAffineTransform(
                translationX: 0, y: geometry.contentOffset(at: top))
            grabber.frame = CGRect(x: (bounds.width - 38) / 2, y: 9, width: 38, height: 5)
            surfaceView.viewWithTag(7101)?.frame = CGRect(
                x: (bounds.width - 80) / 2, y: 0, width: 80,
                height: 43 + geometry.contentOffset(at: top))
        }
        private func schedule() {
            guard motion?.isAnimating == true else {
                stop()
                if let motion { onSettled?(motion.detent) }
                return
            }
            guard link == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            let maximum = Float(window?.screen.maximumFramesPerSecond ?? 60)
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: 60, maximum: maximum, preferred: maximum)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        @objc private func tick(_ link: CADisplayLink) {
            guard var motion else {
                stop()
                return
            }
            motion.advance(to: link.targetTimestamp)
            self.motion = motion
            apply()
            onSample?(link.targetTimestamp, motion.position, false)
            if !motion.isAnimating {
                link.invalidate()
                self.link = nil
                onSettled?(motion.detent)
            }
        }
    }
#endif
