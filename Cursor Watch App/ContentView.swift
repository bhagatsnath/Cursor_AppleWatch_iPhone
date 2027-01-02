import SwiftUI

struct ContentView: View {
    @StateObject private var link = MouseLink()
    @Environment(\.scenePhase) private var scenePhase

    @State private var last = CGSize.zero
    @State private var lastMoveTime: CFTimeInterval = 0
    @State private var smoothedSpeed = 0.0
    @State private var travelled = 0.0
    @State private var touchStart: Date?
    @State private var crown = 0.0
    @State private var showActions = false

    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 18)
                .fill(link.connected ? Color.blue.opacity(0.3) : Color.gray.opacity(0.2))
                .overlay(Text(link.status).font(.footnote).foregroundStyle(.secondary))
                .contentShape(Rectangle())
                .gesture(trackpad)

            VStack(spacing: 4) {
                Button(link.dragging ? "Release" : "Drag") {
                    link.setDrag(!link.dragging)
                }
                .disabled(!link.connected)

                Capsule()
                    .fill(Color.secondary.opacity(0.5))
                    .frame(width: 28, height: 4)
                    .padding(.vertical, 2)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(openActionsSwipe)
        }
        .focusable()
        .digitalCrownRotation($crown)
        .onChange(of: crown) { old, new in
            link.scroll(-(new - old) * 3) // natural scrolling: content follows crown direction
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                link.reconnectIfNeeded()
            } else {
                link.setDrag(false)
            }
        }
        .sheet(isPresented: $showActions) {
            ActionsView(link: link)
        }
    }

    private var openActionsSwipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onEnded { value in
                let dy = value.translation.height
                let dx = value.translation.width
                if dy < -20 && abs(dy) > abs(dx) {
                    showActions = true
                }
            }
    }

    private var trackpad: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let now = CFAbsoluteTimeGetCurrent()
                if touchStart == nil {
                    touchStart = Date()
                    last = .zero
                    lastMoveTime = now
                    smoothedSpeed = 0
                    travelled = 0
                }
                let dt = min(max(now - lastMoveTime, 0.004), 0.1)
                lastMoveTime = now
                let dx = value.translation.width - last.width
                let dy = value.translation.height - last.height
                last = value.translation
                let distance = hypot(dx, dy)
                travelled += distance

                // Time-normalized, smoothed acceleration so uneven touch intervals don't jitter
                let instantSpeed = distance / dt
                smoothedSpeed = smoothedSpeed * 0.65 + instantSpeed * 0.35
                let gain = 1.5 + min(smoothedSpeed / 300, 2.5)
                if travelled > 4 { link.move(dx: dx * gain, dy: dy * gain) }
            }
            .onEnded { _ in
                if let start = touchStart, travelled <= 4 {
                    let held = Date().timeIntervalSince(start)
                    link.click(held < 0.4 ? .leftClick : .rightClick)
                }
                touchStart = nil
                smoothedSpeed = 0
            }
    }
}

struct ActionsView: View {
    @ObservedObject var link: MouseLink
    @State private var keyboardText = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if !link.connected {
                    Text(link.status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Button {
                    link.click(.spotlight)
                } label: {
                    Label("Spotlight", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.missionControl)
                } label: {
                    Label("Mission Control", systemImage: "rectangle.3.group")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.playPause)
                } label: {
                    Label("Play/Pause", systemImage: "playpause.fill")
                        .frame(maxWidth: .infinity)
                }

                keyboardButton

                Button {
                    link.click(.returnKey)
                } label: {
                    Label("Return", systemImage: "return")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.deleteKey)
                } label: {
                    Label("Delete", systemImage: "delete.left")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.escapeKey)
                } label: {
                    Label("Escape", systemImage: "escape")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.copy)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    link.click(.paste)
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }

                HStack {
                    Button {
                        link.click(.leftArrow)
                    } label: {
                        Label("Left", systemImage: "arrow.left")
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        link.click(.rightArrow)
                    } label: {
                        Label("Right", systemImage: "arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .disabled(!link.connected)
            .padding(.horizontal, 4)
        }
    }

    private var keyboardButton: some View {
        TextField("Keyboard", text: $keyboardText)
            .submitLabel(.done)
            .onSubmit {
                let text = keyboardText
                DispatchQueue.main.async {
                    keyboardText = ""
                }
                guard !text.isEmpty else { return }
                link.sendText(text)
            }
    }
}
