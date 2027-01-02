import SwiftUI
import UIKit

struct TrackpadView: UIViewRepresentable {
    var onMove: (Double, Double) -> Void
    var onScroll: (Double) -> Void
    var onClick: (Command) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true

        let oneFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleMove(_:)))
        oneFingerPan.minimumNumberOfTouches = 1
        oneFingerPan.maximumNumberOfTouches = 1
        oneFingerPan.delegate = context.coordinator

        let twoFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleScroll(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.delegate = context.coordinator

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.numberOfTouchesRequired = 1
        tap.delegate = context.coordinator

        let twoFingerTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightClick(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        twoFingerTap.delegate = context.coordinator

        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        longPress.allowableMovement = 6
        longPress.delegate = context.coordinator

        view.addGestureRecognizer(oneFingerPan)
        view.addGestureRecognizer(twoFingerPan)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(twoFingerTap)
        view.addGestureRecognizer(longPress)

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TrackpadView
        private var lastMove = CGPoint.zero
        private var lastMoveTime: CFTimeInterval = 0
        private var smoothedSpeed: CGFloat = 0
        private var lastScrollY: CGFloat = 0

        init(parent: TrackpadView) {
            self.parent = parent
        }

        @objc func handleMove(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                lastMove = .zero
                lastMoveTime = CACurrentMediaTime()
                smoothedSpeed = 0
            case .changed:
                let now = CACurrentMediaTime()
                let dt = min(max(CGFloat(now - lastMoveTime), 0.004), 0.1)
                lastMoveTime = now
                let current = gesture.translation(in: gesture.view)
                let dx = current.x - lastMove.x
                let dy = current.y - lastMove.y
                lastMove = current
                let instantSpeed = hypot(dx, dy) / dt
                smoothedSpeed = smoothedSpeed * 0.65 + instantSpeed * 0.35
                let gain = 1.5 + min(smoothedSpeed / 300, 2.5)
                parent.onMove(dx * gain, dy * gain)
            case .ended, .cancelled, .failed:
                lastMove = .zero
                smoothedSpeed = 0
            default:
                break
            }
        }

        @objc func handleScroll(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                lastScrollY = 0
            case .changed:
                let current = gesture.translation(in: gesture.view).y
                let dy = current - lastScrollY
                lastScrollY = current
                parent.onScroll(Double(dy * 0.4))
            case .ended, .cancelled, .failed:
                lastScrollY = 0
            default:
                break
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            if gesture.state == .ended {
                parent.onClick(.leftClick)
            }
        }

        @objc func handleRightClick(_ gesture: UITapGestureRecognizer) {
            if gesture.state == .ended {
                parent.onClick(.rightClick)
            }
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began {
                parent.onClick(.rightClick)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
    }
}
