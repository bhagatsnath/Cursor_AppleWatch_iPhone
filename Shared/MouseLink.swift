import Combine
import CoreBluetooth
#if os(watchOS)
import WatchKit
#elseif canImport(UIKit)
import UIKit
#endif

enum Command: UInt8 {
    case move, leftClick, rightClick, scroll, dragStart, dragEnd, ping
    case spotlight, missionControl, playPause, pasteText
    case returnKey, deleteKey, escapeKey
    case copy, paste, leftArrow, rightArrow
}

final class MouseLink: NSObject, ObservableObject {
    @Published var status = "Starting…"
    @Published var connected = false
    @Published var dragging = false

    private var central: CBCentralManager!
    private var mac: CBPeripheral?
    private var pipe: CBCharacteristic?
    private var hello: CBCharacteristic?
    private var myNonce = Data()
    private var sessionNonce = Data()
    private var counter: UInt32 = 0
    private var rejected = Set<UUID>() // Macs that failed the key check
    private var pendingX = 0.0, pendingY = 0.0, pendingScroll = 0.0
    private var timer: Timer?
    private var connectTimeout: Timer?
    private var lastPing = Date.distantPast

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        // Bundle movement into one packet every ~16 ms (60 Hz)
        timer = Timer.scheduledTimer(withTimeInterval: 0.016, repeats: true) { [weak self] _ in
            self?.flush()
        }
    }

    func move(dx: Double, dy: Double) {
        guard connected else { return }
        pendingX += dx
        pendingY += dy
    }

    func scroll(_ amount: Double) {
        guard connected else { return }
        pendingScroll += amount
    }

    private func hapticClick() {
        #if os(watchOS)
        WKInterfaceDevice.current().play(.click)
        #elseif canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    func click(_ command: Command) {
        flush()
        send(command, reliable: true)
        hapticClick()
    }

    func setDrag(_ on: Bool) {
        guard connected, on != dragging else { return }
        dragging = on
        click(on ? .dragStart : .dragEnd)
    }

    func sendText(_ text: String) {
        guard let mac, pipe != nil, connected, !text.isEmpty else { return }
        flush()
        let utf8 = Data(text.utf8)
        // ChaChaPoly overhead (28 bytes) + counter (4) + command (1) + flags (1) = 34 bytes
        let maxChunk = max(16, min(120, mac.maximumWriteValueLength(for: .withResponse) - 34))
        var offset = 0
        while offset < utf8.count {
            let end = min(offset + maxChunk, utf8.count)
            var flags: UInt8 = 0
            if offset == 0 { flags |= 0x01 }
            if end == utf8.count { flags |= 0x02 }

            var payload = Data([Command.pasteText.rawValue, flags])
            payload.append(utf8[offset..<end])
            sendRaw(payload, reliable: true)
            offset = end
        }
        hapticClick()
    }

    private func flush() {
        if connected, Date().timeIntervalSince(lastPing) >= 5 {
            send(.ping, reliable: true)
            lastPing = Date()
        }
        let x = Int(pendingX), y = Int(pendingY), s = Int(pendingScroll)
        if x != 0 || y != 0 {
            send(.move, x: x, y: y)
            pendingX -= Double(x)
            pendingY -= Double(y)
        }
        if s != 0 {
            send(.scroll, y: s)
            pendingScroll -= Double(s)
        }
    }

    private func send(_ command: Command, x: Int = 0, y: Int = 0, reliable: Bool = false) {
        var data = Data([command.rawValue])
        for value in [x, y] {
            var v = Int16(clamping: value).littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        sendRaw(data, reliable: reliable)
    }

    private func sendRaw(_ data: Data, reliable: Bool) {
        guard let mac, let pipe, connected else { return }
        counter += 1
        var number = counter.littleEndian
        var packet = Data()
        withUnsafeBytes(of: &number) { packet.append(contentsOf: $0) }
        packet.append(data)
        guard let sealed = Secure.seal(packet, context: sessionNonce) else { return }
        mac.writeValue(sealed, for: pipe, type: reliable ? .withResponse : .withoutResponse)
    }

    func reconnectIfNeeded() {
        guard central.state == .poweredOn else { return }
        if connected, mac?.state == .connected { return }
        if let mac, mac.state == .connecting || mac.state == .connected {
            central.cancelPeripheralConnection(mac)
        }
        reset()
    }

    private func scan() {
        guard central.state == .poweredOn else { return }
        central.stopScan()

        // Reconnect immediately if the OS already holds a connection to the Mac
        let existing = central.retrieveConnectedPeripherals(withServices: [mouseServiceID])
        if let peripheral = existing.first(where: { !rejected.contains($0.identifier) }) {
            connect(to: peripheral)
            return
        }

        status = "Looking for Mac…"
        central.scanForPeripherals(withServices: [mouseServiceID])
    }

    private func connect(to peripheral: CBPeripheral) {
        central.stopScan()
        connectTimeout?.invalidate()
        mac = peripheral
        status = "Connecting…"
        central.connect(peripheral)
        connectTimeout = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in
            guard let self, !self.connected, let target = self.mac else { return }
            self.central.cancelPeripheralConnection(target)
            self.reset()
        }
    }

    private func reset() {
        connectTimeout?.invalidate()
        connectTimeout = nil
        connected = false
        dragging = false
        mac = nil
        pipe = nil
        hello = nil
        counter = 0
        pendingX = 0; pendingY = 0; pendingScroll = 0
        scan()
    }
}

extension MouseLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            reset()
        } else {
            connected = false
            status = "Bluetooth unavailable"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard !rejected.contains(peripheral.identifier) else { return }
        connect(to: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices([mouseServiceID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        reset()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        reset()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics([mouseCharacteristicID, helloCharacteristicID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        pipe = service.characteristics?.first { $0.uuid == mouseCharacteristicID }
        hello = service.characteristics?.first { $0.uuid == helloCharacteristicID }
        guard pipe != nil, let hello else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        myNonce = Secure.randomNonce()
        peripheral.writeValue(myNonce, for: hello, type: .withResponse)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if error != nil {
            central.cancelPeripheralConnection(peripheral) // reconnect from scratch
        } else if characteristic.uuid == helloCharacteristicID {
            peripheral.readValue(for: characteristic)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == helloCharacteristicID else { return }
        guard let value = characteristic.value,
              let plain = Secure.open(value, context: Data("mac".utf8)),
              plain.count == 32, plain.prefix(16) == myNonce else {
            rejected.insert(peripheral.identifier)
            central.cancelPeripheralConnection(peripheral)
            return
        }
        connectTimeout?.invalidate()
        connectTimeout = nil
        sessionNonce = Data(plain.suffix(16))
        connected = true
        status = "Connected"
        send(.ping, reliable: true)
        lastPing = Date()
    }

    // If the Mac app quits, its service disappears
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        central.cancelPeripheralConnection(peripheral)
    }
}
