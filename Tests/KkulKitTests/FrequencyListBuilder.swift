import Foundation
import Testing
@testable import KkulKit

/// Not a test: the step of tools/build-dictionaries.py that turns a list of word forms with counts
/// ("했어 1234", from FrequencyWords) into dictionary forms with counts ("하다 98765"), read the way
/// Kkul reads text (Kiwi, then the rules), against the English KRDICT only. Forms seen fewer than
/// 3 times are left out (typos and names, mostly). Runs only
/// when asked, on every core, printing its progress:
///
///     KKUL_FREQUENCY_BUILD="forms.txt|KRDICT-English.zip|lemmas.tsv" swift test --filter FrequencyListBuilder
@Suite struct FrequencyListBuilder {
    static let paths = ProcessInfo.processInfo.environment["KKUL_FREQUENCY_BUILD"]?.split(separator: "|").map(String.init)
    static let minimumCount = 3

    /// Counts gathered by the workers.
    final class Tally: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var counts: [String: Int] = [:]
        private(set) var done = 0
        private(set) var unknown = 0

        func add(_ lemmas: [String: Int], unknown: Int, forms: Int) -> Int {
            lock.lock()
            defer { lock.unlock() }
            for (lemma, count) in lemmas { counts[lemma, default: 0] += count }
            self.unknown += unknown
            done += forms
            return done
        }
    }

    @Test(.enabled(if: paths?.count == 3 && KiwiTests.available)) func build() throws {
        let paths = try #require(Self.paths)
        let storeURL = FileManager.default.temporaryDirectory.appending(path: "kkul-freq-\(UUID().uuidString).sqlite")
        _ = try YomichanImporter(store: try DictionaryStore(url: storeURL)).importZip(at: URL(fileURLWithPath: paths[1]))

        let text = try String(contentsOf: URL(fileURLWithPath: paths[0]), encoding: .utf8)
        let forms: [(String, Int)] = text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ")
            guard parts.count == 2, let count = Int(parts[1]), count >= Self.minimumCount,
                  parts[0].unicodeScalars.allSatisfy(Hangul.isSyllable) else { return nil }
            return (String(parts[0]), count)
        }
        let workers = max(1, ProcessInfo.processInfo.activeProcessorCount - 2)
        let tally = Tally()
        let start = Date()
        DispatchQueue.concurrentPerform(iterations: workers) { worker in
            guard let store = try? DictionaryStore(url: storeURL),
                  let kiwi = try? KiwiAnalyzer(modelFolder: KiwiTests.model) else { return }
            let finder = WordFinder(store: store, kiwi: kiwi)
            var lemmas: [String: Int] = [:]
            var unknown = 0, batch = 0
            for index in stride(from: worker, to: forms.count, by: workers) {
                let (form, count) = forms[index]
                var parses = (try? finder.analyze(form, kiwi: kiwi.analyze(form))) ?? []
                if parses.isEmpty { parses = (try? finder.analyze(form)) ?? [] }
                if parses.isEmpty { unknown += count }
                for lemma in Set(parses.map(\.lemma)) { lemmas[lemma, default: 0] += count }
                batch += 1
                if batch == 1_000 {
                    let done = tally.add(lemmas, unknown: unknown, forms: batch)
                    lemmas = [:]; unknown = 0; batch = 0
                    let seconds = Date().timeIntervalSince(start)
                    print("FREQUENCY \(done)/\(forms.count) forms, about \(Int(seconds / Double(done) * Double(forms.count - done)) / 60) min left")
                }
            }
            _ = tally.add(lemmas, unknown: unknown, forms: batch)
        }
        let ranked = tally.counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        try ranked.map { "\($0.key)\t\($0.value)" }.joined(separator: "\n")
            .write(to: URL(fileURLWithPath: paths[2]), atomically: true, encoding: .utf8)
        print("FREQUENCY done: \(tally.done) forms read with \(workers) workers, \(ranked.count) dictionary forms, \(tally.unknown) uses not in the dictionary")
    }
}
