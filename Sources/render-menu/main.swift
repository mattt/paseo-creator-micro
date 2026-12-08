// Renders the menu's sample states to PNG files, for development.
//
//     swift run render-menu <folder>
//
// It also renders the README's pictures of the keypad, as keypad-*.png.
// The samples use made-up data. The tool starts no session and touches no socket, port, or keypad.
import AppKit
import CreatorMicro
import PaseoMicroCore
import PaseoMicroMenu
import SwiftUI

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: render-menu <folder>\n".utf8))
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

/// The lights of a keypad with navigation on the top keys and a light on key 6 and the ring.
func lights(key6: LightColor, ring: LightColor?, effect: LightEffect = .solid) -> DesiredLights {
    var lights = DesiredLights()
    let white = LightColor(packed: 0xD8D8D8)
    lights.set((0 ..< 6).map { KeyLight(key: $0, color: white, brightness: 0.2) })
    lights.set([KeyLight(key: 6, color: key6, brightness: 1, effect: effect)])
    lights.zones = ZoneLights(
        keys: ZoneLight(color: white, brightness: 0.1),
        ambient: ring.map { ZoneLight(color: $0, effect: effect, speed: 0.5) }
    )
    return lights
}

let teal = LightColor(packed: 0x2DD4BF)
let green = LightColor(packed: 0x30D158)
let yellow = LightColor(packed: 0xFFC800)
let red = LightColor(packed: 0xFF2D2D)

func connected(layer: Int = 2, battery: Int = 64, charging: Bool = false) -> KeypadState {
    KeypadState(
        connected: true,
        transport: "USB",
        firmware: "0.6.3",
        layer: layer,
        battery: battery,
        charging: charging,
        inputLayers: [2, 4],
        lightableKeys: [2: Set(0 ... 6)]
    )
}

func base(_ keypad: KeypadState) -> MenuState {
    var state = MenuState(keypad: keypad, lights: lights(key6: green, ring: teal))
    state.launchAtLogin = true
    state.clients = ["node pid 4242"]
    state.mcpURL = URL(string: "http://127.0.0.1:7655/mcp")
    return state
}

struct Sample {
    var name: String
    var state: MenuState
    var showsDetails = false
    /// The moment to draw animated lights; with a period of 4 seconds, 2 is the brightest and 0 the dimmest.
    var time: TimeInterval = 2
}

let samples: [Sample] = {
    var charging = base(connected(battery: 15, charging: true))
    charging.lastInput = .key(KeyInput(key: 6, action: .press))

    // The app keeps its lights while the keypad is away, so the sample keeps them to show that they go dark.
    let disconnected = base(.disconnected)

    var breathing = base(connected())
    breathing.lights = lights(key6: yellow, ring: yellow, effect: .breathing)

    var alarm = base(connected())
    alarm.lights = lights(key6: red, ring: red)

    var off = base(connected())
    off.lights = DesiredLights()

    var warning = base(connected(layer: 1, battery: 12))
    warning.accessibilityTrusted = false
    warning.launchAtLogin = false

    var details = charging
    details.keypad = connected()

    return [
        Sample(name: "connected", state: base(connected())),
        Sample(name: "breathing-bright", state: breathing),
        Sample(name: "breathing-dim", state: breathing, time: 0),
        Sample(name: "red", state: alarm),
        Sample(name: "off", state: off),
        Sample(name: "charging", state: charging),
        Sample(name: "not-connected", state: disconnected),
        Sample(name: "warning", state: warning),
        Sample(name: "details", state: details, showsDetails: true),
    ]
}()

/// Writes a view to a PNG file in the folder, at two pixels per point.
@MainActor
func render(_ view: some View, to name: String) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: folder.appendingPathComponent("\(name).png"))
}

for sample in samples {
    for (scheme, contrast, suffix) in [
        (ColorScheme.light, ColorSchemeContrast.standard, "light"),
        (.dark, .standard, "dark"),
        (.light, .increased, "light-contrast"),
        (.dark, .increased, "dark-contrast"),
    ] {
        try MainActor.assumeIsolated {
            let view = MenuContent(state: sample.state, showsDetails: sample.showsDetails) { _ in }
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.keypadLightTime, sample.time)
                .environment(\.colorScheme, scheme)
                .environment(\._colorSchemeContrast, contrast)
            try render(view, to: "\(sample.name)-\(suffix)")
        }
    }
}

/// The plugin's default lights, from `Plugin/shared/settings.ts`.
enum PluginLight {
    static let failed = ZoneLight(color: LightColor(packed: 0xFF2D2D), brightness: 0.5)
    static let needsInput = ZoneLight(
        color: LightColor(packed: 0xFFD000),
        effect: .breathing,
        brightness: 0.6,
        speed: 0.6
    )
    static let done = ZoneLight(color: LightColor(packed: 0x2DFF6A), brightness: 0.3)
    static let off = ZoneLight(color: .black, effect: .off, brightness: 0)
    static let navigation = ZoneLight(color: .white, brightness: 0.15)
    static let keysZone = ZoneLight(color: .white, brightness: 0.1)
}

/// A picture of the keypad for the README, on the stock layer, where keys 0–5 show their own lights.
struct KeypadPicture {
    var name: String
    var ring = PluginLight.off

    var lights: DesiredLights {
        var lights = DesiredLights()
        lights.set(
            (0 ..< 6).map {
                KeyLight(key: $0, color: PluginLight.navigation.color, brightness: PluginLight.navigation.brightness)
            }
        )
        lights.zones = ZoneLights(keys: PluginLight.keysZone, ambient: ring)
        return lights
    }
}

let pictures = [
    KeypadPicture(name: "unread", ring: PluginLight.done),
    KeypadPicture(name: "needs-input", ring: PluginLight.needsInput),
    KeypadPicture(name: "failed", ring: PluginLight.failed),
    KeypadPicture(name: "idle"),
]

for picture in pictures {
    try MainActor.assumeIsolated {
        // The background is clear, and the light scheme's glow also shows on GitHub's dark theme.
        // Breathing lights are at their brightest halfway through their period.
        let period = KeypadLightState(lights: picture.lights, lightableKeys: nil, connected: true).ring?.period
        let view = KeypadView(
            lights: picture.lights,
            lightableKeys: InputLayers.stockLightableKeys,
            connected: true
        )
        .fixedSize()
        .environment(\.keypadLightTime, (period ?? 0) / 2)
        .environment(\.colorScheme, .light)
        try render(view, to: "keypad-\(picture.name)")
    }
}
print("Rendered \(samples.count * 4 + pictures.count) images to \(folder.path)")
