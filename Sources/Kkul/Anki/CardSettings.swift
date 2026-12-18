import AppKit
import KkulKit
import SwiftUI

/// Speaks Korean with the chosen voice, through `say`, so it sounds exactly like the cards.
@MainActor
enum Speaker {
    private static var current: Process?

    static func speak(_ text: String, voice: String) {
        current?.terminate()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "--", text]
        try? process.run()
        current = process
    }
}

/// Settings > Cards: what goes on each card.
struct CardSettings: View {
    @Environment(AppModel.self) private var model
    @State private var voices: [String] = []

    var body: some View {
        @Bindable var model = model
        Section("Audio") {
            Toggle("Add Korean audio to each card", isOn: $model.addsAudio)
            Picker("Voice", selection: $model.voice) {
                ForEach(voices.isEmpty ? [model.voice] : voices, id: \.self) { Text($0).tag($0) }
            }
            .disabled(!model.addsAudio)
            HStack {
                Button("Play Sample") { Speaker.speak("안녕하세요. 한국어를 공부해요.", voice: model.voice) }
                    .disabled(!model.addsAudio)
                Spacer()
                Button("Get More Voices…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")!)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accentText)
                .help("Download better Korean voices (Premium, Enhanced) in System Settings > Accessibility > Spoken Content")
            }
        }
        .task { voices = await Task.detached { SpeechAudio.koreanVoices() }.value }
        Section {
            Toggle("Add the Japanese meaning", isOn: $model.addsJapanese)
        } footer: {
            Text("Shown under the English meaning when a Japanese dictionary, like KRDICT JP, has the word.")
        }
        Section("Pictures") {
            Toggle("Add a picture to each card", isOn: $model.addsPictures)
            SecureField("Pixabay API key", text: $model.pixabayKey)
                .disabled(!model.addsPictures)
            HStack {
                Text("Kkul searches Pixabay for each word's short translation and uses the first photo.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                Spacer()
                Link("Get a Free Key", destination: PictureFinder.signUpURL)
            }
        }
    }
}
