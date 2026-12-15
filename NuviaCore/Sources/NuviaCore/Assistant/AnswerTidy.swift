import Foundation

/// Takes out of a written answer what small models add on their own: cheering, statements about
/// what they are, and sentences said twice. The instructions ask for none of it; this only catches
/// what still comes through. Nothing is reworded, and an answer is never emptied.
public enum AnswerTidy {
    public static func tidy(_ answer: String, kind: QuestionKind) -> String {
        var seen = Set<String>()
        let lines = answer.components(separatedBy: "\n").map { line -> String in
            let kept = sentences(in: line).filter { sentence in
                let plain = " " + SearchText.tokens(sentence).map(\.plain).joined(separator: " ") + " "
                guard plain.trimmingCharacters(in: .whitespaces).count > 0 else { return true }
                // An offer such as "Would you like a dinner idea?" stays.
                if !sentence.hasSuffix("?"), cheering.contains(where: { plain.contains(" \($0) ") }) { return false }
                if kind != .app, identity.contains(where: { plain.contains(" \($0) ") }) { return false }
                return seen.insert(plain).inserted
            }
            return kept.joined(separator: " ")
        }
        // Lines left empty by the cleanup do not add blank space.
        var result: [String] = []
        for (line, original) in zip(lines, answer.components(separatedBy: "\n")) {
            if line.isEmpty, !original.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line.isEmpty, result.last?.isEmpty ?? true { continue }
            result.append(line)
        }
        let text = result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? answer : text
    }

    /// Sentences with their end marks; a list mark stays with its line.
    static func sentences(in line: String) -> [String] {
        var result: [String] = [], current = ""
        let characters = Array(line)
        for (index, character) in characters.enumerated() {
            current.append(character)
            let next = index + 1 < characters.count ? characters[index + 1] : " "
            if ".!?…".contains(character), next == " " {
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    private static let cheering = [
        "youre doing great", "you are doing great", "youre doing well", "you are doing well", "doing a great job", "doing a good job",
        "keep up the good work", "keep up the great work", "keep it up", "every small step", "every step counts", "every bite",
        "youve got this", "you got this", "great job", "well done", "youre on the right track", "you are on the right track",
        "on track to reach your goal", "stay on track", "consistency is key", "im here to help", "i am here to help", "happy to help",
        "i hope this helps", "hope this helps", "you can do it", "proud of you",
        "vous faites du bon travail", "vous vous en sortez bien", "continuez comme ca", "continuez ainsi", "chaque petit pas",
        "chaque bouchee", "vous etes sur la bonne voie", "bravo", "felicitations", "la regularite est la cle", "je suis la pour vous aider",
        "j espere que cela vous aide", "vous pouvez le faire", "vous y arriverez",
    ]

    private static let identity = [
        "foundation model", "language model", "developed by apple", "made by apple", "created by apple", "as an ai", "i am an ai",
        "im an ai", "ai assistant developed", "nuvia is a model", "nuvia is an ai",
        "modele de fondation", "modele de langage", "developpe par apple", "cree par apple", "concu par apple", "en tant qu ia",
        "je suis une ia", "je suis un modele", "nuvia est un modele",
    ]
}
