import Foundation

/// The dictionaries Kkul offers to download (Settings › Dictionaries › Download…, the tour).
/// Kkul ships none: these are built from open data by tools/build-dictionaries.py and published,
/// with their checksums, as a release of the public repository. A download that doesn't match
/// its checksum is thrown away.
public enum DictionaryCatalog {
    public struct Item: Identifiable, Hashable, Sendable {
        public var id: String { file }
        /// The title in its index.json, which Kkul shows once it's added.
        public let title: String
        public let file: String
        public let kind: DictionaryInfo.Kind
        public let japanese: Bool
        /// What it adds to Kkul, in a few words.
        public let purpose: String
        public let source: String
        public let license: String
        public let bytes: Int
        public let sha256: String
        /// Ticked when the sheet opens.
        public let isRecommended: Bool

        public init(title: String, file: String, kind: DictionaryInfo.Kind, japanese: Bool, purpose: String, source: String,
                    license: String, bytes: Int, sha256: String, isRecommended: Bool) {
            self.title = title
            self.file = file
            self.kind = kind
            self.japanese = japanese
            self.purpose = purpose
            self.source = source
            self.license = license
            self.bytes = bytes
            self.sha256 = sha256
            self.isRecommended = isRecommended
        }
    }

    /// The release that holds the files.
    public static let release = "dictionaries-2026-12"
    public static let releaseURL = URL(string: "https://github.com/saisan456/Kkul/releases/tag/\(release)")!

    static let nikl = "NIKL 한국어기초사전"
    static let niklLicense = "CC BY-SA 2.0 KR"

    public static let items: [Item] = [
        Item(title: "KRDICT", file: "KRDICT-English.zip", kind: .translations, japanese: false,
             purpose: "English meanings, with each word's level", source: nikl, license: niklLicense,
             bytes: 1_208_529, sha256: "07bc219cc080fe37791de0e220c32f6540bb58ce35f17ecee9778ce2e73dbd6d", isRecommended: true),
        Item(title: "Frequency (subtitles)", file: "Frequency-Subtitles.zip", kind: .frequency, japanese: false,
             purpose: "How common each word is in everyday speech", source: "FrequencyWords", license: "CC BY-SA 4.0",
             bytes: 205_873, sha256: "ceabe80a73efc18ad6c9230905f3c170e0a0c77982f09bd898922718e33ee75c", isRecommended: true),
        Item(title: "발음", file: "KRDICT-Pronunciation.zip", kind: .pronunciation, japanese: false,
             purpose: "How each word is said, in Hangul", source: nikl, license: niklLicense,
             bytes: 454_901, sha256: "e4584694e7be9672a9a738294eb82f4db0fc496e27127216ae7296806e65206b", isRecommended: true),
        Item(title: "KRDICT JP", file: "KRDICT-Japanese.zip", kind: .translations, japanese: true,
             purpose: "Japanese equivalents, next to the English", source: nikl, license: niklLicense,
             bytes: 4_405_742, sha256: "3f2b50b1ae6d2593a3a93d4d6f3f194ae2f7312d0de52ee1c1055739733b3a56", isRecommended: false),
    ]

    /// Where a file comes from: the release, or a folder (the self-test's, which never touches the network).
    public static func url(of item: Item, folder: URL? = nil) -> URL {
        if let folder { return folder.appending(path: item.file) }
        return URL(string: "https://github.com/saisan456/Kkul/releases/download/\(release)/\(item.file)")!
    }

    /// True when a dictionary with the item's title is in Kkul, from this selection or imported.
    public static func isAdded(_ item: Item, in dictionaries: [DictionaryInfo]) -> Bool {
        dictionaries.contains { $0.title == item.title }
    }
}
