import SwiftUI
import CoreMotion

struct SoundView: View {
    @EnvironmentObject var player: Player
    @State private var presetName = ""
    @State private var naming = false
    @State private var editingName: String?
    var body: some View {
        Form {
            Section("Processing") {
                Toggle("Bypass effects", isOn: $player.sound.bypass)
                Menu("Load preset") {
                    ForEach(SoundSettings.presets.keys.sorted(), id: \.self) { name in
                        Button(name) { player.sound.gains = SoundSettings.presets[name] ?? player.sound.gains }
                    }
                    ForEach(player.sound.custom.keys.sorted(), id: \.self) { name in
                        Button(name) { player.sound.gains = player.sound.custom[name] ?? player.sound.gains }
                    }
                }
                Button("Save current EQ as preset") { presetName = ""; editingName = nil; naming = true }
                ForEach(player.sound.custom.keys.sorted(), id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("Rename") { presetName = name; editingName = name; naming = true }
                        Button(role: .destructive) { player.sound.custom.removeValue(forKey: name) } label: { Image(systemName: "trash") }
                    }.buttonStyle(.borderless)
                }
                Button("Reset sound settings") {
                    let presets = player.sound.custom
                    player.sound = SoundSettings()
                    player.sound.custom = presets
                }
            }
            Section("10-band equalizer") {
                ForEach(SoundSettings.frequencies.indices, id: \.self) { i in
                    if player.sound.gains.indices.contains(i) {
                        SoundSlider(title: "\(Int(SoundSettings.frequencies[i])) Hz", value: $player.sound.gains[i], range: -12...12, unit: "dB")
                    }
                }
                SoundSlider(title: "Preamp", value: $player.sound.preamp, range: -24...0, unit: "dB")
                Text("Headroom is reduced automatically when filters boost gain.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Precision EQ") {
                EQResponse(gains: player.sound.gains, filters: player.sound.precision)
                    .frame(height: 110).accessibilityLabel("Approximate equalizer response")
                ForEach($player.sound.precision) { $band in
                    SoundSlider(title: "Frequency", value: $band.frequency, range: 20...20000, unit: "Hz")
                    SoundSlider(title: "Gain", value: $band.gain, range: -12...12, unit: "dB")
                    SoundSlider(title: "Bandwidth", value: $band.bandwidth, range: 0.1...5, unit: "oct")
                }
                Button("Add filter") { player.sound.precision.append(PrecisionBand()) }
                    .disabled(player.sound.precision.count >= 4)
                if !player.sound.precision.isEmpty {
                    Button("Remove last filter", role: .destructive) { player.sound.precision.removeLast() }
                }
            }
            Section("Tone and playback") {
                SoundSlider(title: "Bass shelf", value: $player.sound.bass, range: -12...12, unit: "dB")
                SoundSlider(title: "Treble shelf", value: $player.sound.treble, range: -12...12, unit: "dB")
                SoundSlider(title: "Room reverb", value: $player.sound.reverb, range: 0...100, unit: "%")
                SoundSlider(title: "Speed", value: $player.sound.speed, range: 0.5...2, unit: "×")
                SoundSlider(title: "Pitch", value: $player.sound.pitch, range: -1200...1200, unit: "cents")
                HStack {
                    Text("Crossfade")
                    Slider(value: $player.sound.crossfade, in: 0...12, step: 0.5)
                    Text("\(player.sound.crossfade, specifier: "%.1f") s").monospacedDigit()
                }
                Text("Crossfade requires matching sample rates and channel counts. Other transitions use a fresh playback start.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Spatial position") {
                Toggle("Spatial rendering", isOn: $player.sound.spatial)
                if player.sound.spatial {
                    Text("Spatial rendering places the mix at a virtual point. Stereo separation may change.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Orbit", isOn: $player.sound.orbit)
                    Toggle("Lock position", isOn: $player.sound.positionLocked)
                    SoundSlider(title: "Left / right", value: $player.sound.x, range: -10...10, unit: "m")
                    SoundSlider(title: "Height", value: $player.sound.y, range: -10...10, unit: "m")
                    SoundSlider(title: "Depth", value: $player.sound.z, range: -10...10, unit: "m")
                    if #available(iOS 18.0, *), CMHeadphoneMotionManager().isDeviceMotionAvailable {
                        Toggle("Head tracking", isOn: $player.sound.headTracking)
                    } else {
                        Text("Head tracking requires compatible connected headphones.").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Reset position") {
                        player.sound.x = 0; player.sound.y = 0; player.sound.z = -2
                        player.sound.orbit = false; player.sound.positionLocked = false
                    }
                }
            }
        }
        .navigationTitle("Sound")
        .alert("EQ preset", isPresented: $naming) {
            TextField("Name", text: $presetName)
            Button("Save") {
                let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                let gains = editingName.flatMap { player.sound.custom.removeValue(forKey: $0) } ?? player.sound.gains
                player.sound.custom[name] = gains
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct EQResponse: View {
    let gains: [Float]
    let filters: [PrecisionBand]
    var body: some View {
        GeometryReader { geo in
            Path { path in
                for step in 0...120 {
                    let t = Double(step) / 120
                    let frequency = 20 * pow(1000, t)
                    var db = 0.0
                    for (i, gain) in gains.enumerated() where i < SoundSettings.frequencies.count {
                        let distance = log2(frequency / Double(SoundSettings.frequencies[i]))
                        db += Double(gain) * exp(-2 * distance * distance)
                    }
                    for filter in filters {
                        let distance = log2(frequency / Double(max(20, filter.frequency)))
                        db += Double(filter.gain) * exp(-2 * distance * distance / Double(max(0.1, filter.bandwidth)))
                    }
                    let point = CGPoint(x: geo.size.width * t, y: geo.size.height * (0.5 - max(-24, min(24, db)) / 48))
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }.stroke(Color.accentColor, lineWidth: 2)
        }
    }
}

struct SoundSlider: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let unit: String
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value, specifier: "%.1f") \(unit)").foregroundStyle(.secondary).monospacedDigit()
            }.font(.subheadline)
            Slider(value: $value, in: range).accessibilityLabel(title)
        }
    }
}
