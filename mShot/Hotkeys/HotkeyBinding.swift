struct HotkeyBinding: Equatable {
    let keyCode: UInt16
    let modifiers: UInt

    init(keyCode: UInt16, modifiers: UInt) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init?(serializedValue: String) {
        let components = serializedValue.split(separator: ":", omittingEmptySubsequences: false)
        guard components.count == 2,
              let keyCode = UInt16(components[0]),
              let modifiers = UInt(components[1])
        else {
            return nil
        }

        self.init(keyCode: keyCode, modifiers: modifiers)
    }

    var serializedValue: String {
        "\(keyCode):\(modifiers)"
    }
}
