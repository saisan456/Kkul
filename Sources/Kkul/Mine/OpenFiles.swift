import AppKit
import KkulKit
import UniformTypeIdentifiers

/// Text from subtitle files (S-018) and pictures (S-022) into the Mine page's editor.
extension AppModel {
    static let subtitleTypes: [UTType] = ["srt", "vtt", "ass", "ssa"].compactMap { UTType(filenameExtension: $0) } + [.plainText]

    /// File > Open… (⌘O): a subtitle file or a picture.
    func chooseFile() {
        let panel = NSOpenPanel()
        panel.title = "Open Subtitles or Picture"
        panel.message = "Choose a subtitle file (.srt, .vtt, .ass), a text file, or a picture with Korean text."
        panel.allowedContentTypes = Self.subtitleTypes + [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    /// Opens a dropped or chosen file into the editor.
    func open(_ url: URL) {
        page = .mine
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
            guard let data = try? Data(contentsOf: url) else { return }
            readPicture(data)
        } else if let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .utf16)) {
            newText()
            draft = KoreanText.subtitleText(text, fileExtension: url.pathExtension)
        } else {
            findError = "Kkul can't read \(url.lastPathComponent) as text."
        }
    }

    /// The Paste button on the empty Mine page: a screenshot is read, text goes in the editor.
    func pasteFromClipboard() {
        if pastePicture() { return }
        if let text = NSPasteboard.general.string(forType: .string) { draft = text }
    }

    /// ⌘V with a picture on the clipboard (a screenshot). Returns false when there is none, so text pastes as usual.
    func pastePicture() -> Bool {
        let board = NSPasteboard.general
        guard board.string(forType: .string) == nil,
              let data = board.data(forType: .png) ?? board.data(forType: .tiff) else { return false }
        readPicture(data)
        return true
    }

    /// Reads the Korean in a picture into the editor, under any text already there.
    func readPicture(_ data: Data) {
        newText()
        sourcePicture = NSImage(data: data)
        isReadingPicture = true
        Task {
            defer { isReadingPicture = false }
            do {
                let lines = try await TextRecognizer.lines(inImageData: data)
                draft = lines.joined(separator: "\n")
            } catch {
                findError = error.localizedDescription
            }
        }
    }
}
