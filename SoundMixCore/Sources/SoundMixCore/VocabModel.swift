import Foundation

/// 单词卡片模型
public struct VocabWord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let word: String
    public let phonetic: String
    public let meaning: String
    public let example: String

    public init(
        id: UUID = UUID(),
        word: String,
        phonetic: String = "",
        meaning: String,
        example: String = ""
    ) {
        self.id = id
        self.word = word
        self.phonetic = phonetic
        self.meaning = meaning
        self.example = example
    }

    public static let starterDeck: [VocabWord] = [
        VocabWord(
            word: "ubiquitous",
            phonetic: "/juːˈbɪk.wɪ.təs/",
            meaning: "adj. 无处不在的；十分普遍的",
            example: "Smartphones have become ubiquitous in daily life."
        ),
        VocabWord(
            word: "resilient",
            phonetic: "/rɪˈzɪl.jənt/",
            meaning: "adj. 有韧性的；能迅速恢复的",
            example: "She remained resilient despite repeated setbacks."
        ),
        VocabWord(
            word: "serendipity",
            phonetic: "/ˌser.ənˈdɪp.ə.ti/",
            meaning: "n. 意外发现珍奇事物的运气；机缘巧合",
            example: "Finding that quiet café was pure serendipity."
        ),
        VocabWord(
            word: "ephemeral",
            phonetic: "/ɪˈfem.ər.əl/",
            meaning: "adj. 短暂的；转瞬即逝的",
            example: "Fame in the digital era is often ephemeral."
        ),
        VocabWord(
            word: "pragmatic",
            phonetic: "/præɡˈmæt.ɪk/",
            meaning: "adj. 务实的；实用主义的",
            example: "We need a pragmatic approach to solve this problem."
        ),
        VocabWord(
            word: "eloquent",
            phonetic: "/ˈel.ə.kwənt/",
            meaning: "adj. 雄辩的；有说服力的",
            example: "He gave an eloquent speech about perseverance."
        )
    ]
}

/// 支持导入 CSV / TSV / 简单文本词表（格式：word,meaning[,phonetic[,example]]）
public enum VocabParser {
    public static func parse(_ rawText: String) -> [VocabWord] {
        let lines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var results: [VocabWord] = []
        for (index, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }

            let delimiter: Character = line.contains("\t") ? "\t" : ","
            let fields = splitLine(line, delimiter: delimiter)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

            guard fields.count >= 2 else { continue }
            let word = fields[0]
            let meaning = fields[1]
            guard !word.isEmpty, !meaning.isEmpty else { continue }

            // 跳过首行表头（如 word,meaning）
            if index == 0,
               word.lowercased() == "word" || word == "单词" {
                continue
            }

            let phonetic = fields.count >= 3 ? fields[2] : ""
            let example = fields.count >= 4 ? fields[3] : ""
            results.append(
                VocabWord(word: word, phonetic: phonetic, meaning: meaning, example: example)
            )
        }
        return results
    }

    private static func splitLine(_ line: String, delimiter: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false

        for ch in line {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == delimiter && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        fields.append(current)
        return fields
    }
}
