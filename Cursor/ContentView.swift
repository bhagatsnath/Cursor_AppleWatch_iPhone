import SwiftUI

struct ContentView: View {
    @StateObject private var link = MouseLink()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showActions = false

    private let squircle = RoundedRectangle(cornerRadius: 36, style: .continuous)

    var body: some View {
        VStack(spacing: 16) {
            header
                .padding(.top, 8)

            // Dedicated squircle trackpad area
            squircle
                .fill(trackpadFill)
                .overlay(
                    squircle
                        .strokeBorder(trackpadBorder, lineWidth: link.dragging ? 2 : 1)
                )
                .overlay(
                    TrackpadView(
                        onMove: { dx, dy in link.move(dx: dx, dy: dy) },
                        onScroll: { amount in link.scroll(amount) },
                        onClick: { command in link.click(command) }
                    )
                    .clipShape(squircle)
                )
                .overlay(alignment: .bottom) {
                    Text(trackpadHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 18)
                        .allowsHitTesting(false)
                }
                .animation(.easeInOut(duration: 0.2), value: link.connected)
                .animation(.easeInOut(duration: 0.2), value: link.dragging)

            // Minimal bottom controls + swipe-up handle for Actions sheet
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        link.setDrag(!link.dragging)
                    } label: {
                        Label(link.dragging ? "Release" : "Drag",
                              systemImage: link.dragging ? "hand.raised.fill" : "hand.point.up.left")
                            .font(.body.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.bordered)
                    .tint(link.dragging ? .orange : .primary)
                    .disabled(!link.connected)

                    Button {
                        showActions = true
                    } label: {
                        Label("Actions", systemImage: "square.grid.2x2")
                            .font(.body.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.bordered)
                }

                Capsule()
                    .fill(Color.secondary.opacity(0.35))
                    .frame(width: 40, height: 5)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        showActions = true
                    }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(openActionsSwipe)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .background(Color(.systemBackground).ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                link.reconnectIfNeeded()
            } else {
                link.setDrag(false)
            }
        }
        .sheet(isPresented: $showActions) {
            ActionsView(link: link)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack {
            Text("Cursor")
                .font(.headline)

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(link.connected ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 8, height: 8)
                Text(link.status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }

    private var trackpadFill: Color {
        if link.dragging {
            return Color.orange.opacity(0.14)
        }
        return link.connected ? Color.blue.opacity(0.12) : Color(.secondarySystemBackground)
    }

    private var trackpadBorder: Color {
        if link.dragging {
            return Color.orange.opacity(0.5)
        }
        return link.connected ? Color.blue.opacity(0.25) : Color.primary.opacity(0.08)
    }

    private var trackpadHint: String {
        if !link.connected {
            return link.status
        }
        return link.dragging ? "Dragging — tap Release to drop" : "Tap click · Hold right-click · Two fingers scroll"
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
}

struct ActionsView: View {
    @ObservedObject var link: MouseLink
    @State private var keyboardText = ""
    @FocusState private var keyboardFocused: Bool

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !link.connected {
                        Text(link.status)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    keyboardField

                    LazyVGrid(columns: columns, spacing: 12) {
                        actionButton("Spotlight", systemImage: "magnifyingglass", command: .spotlight)
                        actionButton("Mission Control", systemImage: "rectangle.3.group", command: .missionControl)
                        actionButton("Play/Pause", systemImage: "playpause.fill", command: .playPause)
                        actionButton("Return", systemImage: "return", command: .returnKey)
                        actionButton("Delete", systemImage: "delete.left", command: .deleteKey)
                        actionButton("Escape", systemImage: "escape", command: .escapeKey)
                        actionButton("Copy", systemImage: "doc.on.doc", command: .copy)
                        actionButton("Paste", systemImage: "doc.on.clipboard", command: .paste)
                        actionButton("Left Arrow", systemImage: "arrow.left", command: .leftArrow)
                        actionButton("Right Arrow", systemImage: "arrow.right", command: .rightArrow)
                    }
                    .disabled(!link.connected)
                }
                .padding(20)
            }
            .navigationTitle("Actions")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var keyboardField: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard")
                .foregroundStyle(.secondary)
            TextField("Keyboard", text: $keyboardText)
                .submitLabel(.done)
                .focused($keyboardFocused)
                .onSubmit {
                    sendKeyboardText()
                }
            if !keyboardText.isEmpty {
                Button {
                    sendKeyboardText()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .disabled(!link.connected)
    }

    private func sendKeyboardText() {
        let text = keyboardText
        DispatchQueue.main.async {
            keyboardText = ""
        }
        guard !text.isEmpty else { return }
        link.sendText(text)
    }

    private func actionButton(_ title: String, systemImage: String, command: Command) -> some View {
        Button {
            link.click(command)
        } label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .padding(.horizontal, 8)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
}
