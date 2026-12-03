import Foundation

// MARK: - Context-adaptive "How to type this" hints inferred directly from AnswerKey & AnswerExpression

struct TypingHint: Equatable, Identifiable, Sendable {
    let id: String
    let label: String
    let example: String
    let note: String
}

enum AnswerTypingGuide {
    /// Returns up to 3 relevant typing hints for a specific question's `AnswerKey` / expected text,
    /// or `[]` when a plain integer or decimal needs no formatting help.
    static func hints(for answerKey: AnswerKey?, expectedText: String? = nil) -> [TypingHint] {
        var found: [String: TypingHint] = [:]
        var order: [String] = []

        func add(_ hint: TypingHint) {
            guard found[hint.id] == nil else { return }
            found[hint.id] = hint
            order.append(hint.id)
        }

        var isPlainNumericOnly = false

        if let key = answerKey {
            let allMatchers = key.parts.flatMap(\.anyOf)
            isPlainNumericOnly = !allMatchers.isEmpty && allMatchers.allSatisfy { matcher in
                if case .number = matcher { return true }
                return false
            }

            for part in key.parts {
                for matcher in part.anyOf {
                    inspect(matcher: matcher, add: add)
                }
            }
            if key.parts.count > 1 {
                add(TypingHint(
                    id: "multi",
                    label: "Separate parts",
                    example: "x = 2, y = 5",
                    note: "Put a comma or a new line between each part."
                ))
            }
        }

        if let expected = expectedText, !expected.isEmpty {
            if isPlainNumericOnly {
                // Plain numeric keys never need prose-scraped Powers/Fractions hints from units like "cm²"
                // or explanation strings like "360/24", except explicit scientific-notation notation.
                if containsStandardForm(expected) {
                    add(scientificHint)
                }
            } else {
                inspectText(expected, add: add)
            }
        }

        return Array(order.prefix(3).compactMap { found[$0] })
    }

    private static func inspect(matcher: AnswerMatcher, add: (TypingHint) -> Void) {
        switch matcher {
        case let .number(value, _, simplest):
            if value.denominator > 1 && (simplest || ![2, 4, 5, 8, 10, 20, 25, 50, 100].contains(value.denominator)) {
                add(fractionHint)
            }
        case let .sequence(values, _):
            if values.count >= 2 {
                add(TypingHint(
                    id: "sequence",
                    label: "A list of numbers",
                    example: "2, 5, 8",
                    note: "Separate numbers with commas or spaces in order."
                ))
            }
        case let .form(raw):
            inspectText(raw, add: add)
        case let .expression(value, _):
            if containsStandardForm(value) {
                add(scientificHint)
            }
            if let expr = AnswerExpression.parse(value) {
                inspectExpression(expr, add: add)
            } else {
                inspectText(value, add: add)
            }
        case let .all(children):
            for child in children {
                inspect(matcher: child, add: add)
            }
        case .words:
            break
        }
    }

    private static func inspectExpression(_ expr: AnswerExpression, add: (TypingHint) -> Void) {
        switch expr {
        case .number(let n):
            if n.denominator > 1 { add(fractionHint) }
        case .symbol(let c):
            if c == AnswerExpression.pi { add(piHint) }
        case .negate(let inner), .group(let inner):
            inspectExpression(inner, add: add)
        case .sum(let terms):
            terms.forEach { inspectExpression($0, add: add) }
        case .product(let lhs, let rhs):
            if isPowerOfTen(rhs) || isPowerOfTen(lhs) {
                add(scientificHint)
            }
            inspectExpression(lhs, add: add)
            inspectExpression(rhs, add: add)
        case .quotient(let lhs, let rhs):
            add(fractionHint)
            inspectExpression(lhs, add: add)
            inspectExpression(rhs, add: add)
        case .power(let base, let exp):
            add(powerHint)
            inspectExpression(base, add: add)
            inspectExpression(exp, add: add)
        case .root(let inner):
            add(rootHint)
            inspectExpression(inner, add: add)
        }
    }

    private static func isPowerOfTen(_ expr: AnswerExpression) -> Bool {
        if case let .power(base, _) = expr,
           case let .number(n) = base,
           n.denominator == 1 && n.numerator == 10 {
            return true
        }
        return false
    }

    private static func containsStandardForm(_ raw: String) -> Bool {
        raw.range(of: #"(?:×|\*|x)\s*10(?:\^|[⁰¹²³⁴⁵⁶⁷⁸⁹⁻-]+)"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func inspectText(_ raw: String, add: (TypingHint) -> Void) {
        let low = raw.lowercased()
        if containsStandardForm(raw) {
            add(scientificHint)
        }
        if low.contains("≤") || low.contains("≥") || low.contains("<=") || low.contains(">=") || low.contains("<") || low.contains(">") {
            add(TypingHint(
                id: "inequality",
                label: "Inequalities",
                example: "x <= 4  or  x >= -2",
                note: "Type <= for ≤ and >= for ≥."
            ))
        }
        if raw.contains("π") || raw.range(of: #"(?<![A-Za-z])pi\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            add(piHint)
        }
        if raw.contains("√") || raw.range(of: #"\bsqrt\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            add(rootHint)
        }
        // Ignore unit suffixes like cm², m², km², cm³ when checking for mathematical powers.
        let strippedUnits = raw.replacingOccurrences(of: #"\b(?:mm|cm|km|m|in|ft)[²³]"#, with: "", options: [.regularExpression, .caseInsensitive])
        if strippedUnits.contains("^") || strippedUnits.contains("²") || strippedUnits.contains("³") || strippedUnits.contains("⁴") || strippedUnits.contains("⁵") {
            add(powerHint)
        }
        if raw.contains("/") || raw.contains("½") || raw.contains("¼") || raw.contains("¾") || raw.contains("⅓") || raw.contains("⅔") {
            add(fractionHint)
        }
        if raw.range(of: #"\d+\s*:\s*\d+"#, options: .regularExpression) != nil {
            add(TypingHint(
                id: "ratio",
                label: "Ratios",
                example: "2:3",
                note: "Use a colon between the parts."
            ))
        }
        if raw.range(of: #"\(\s*-?\d+(?:\.\d+)?\s*,\s*-?\d+(?:\.\d+)?\s*\)"#, options: .regularExpression) != nil {
            add(TypingHint(
                id: "coord",
                label: "Coordinates",
                example: "(3, -2)",
                note: "Put brackets and a comma around x and y."
            ))
        }
        // Supplement from shared KymLearning ScienceAnswerTypingGuide(.maths) for any remaining notation
        for shared in ScienceAnswerTypingGuide.hints(for: .maths, expectedText: raw) {
            add(TypingHint(id: shared.id, label: shared.label, example: shared.example, note: shared.note))
        }
    }

    private static let scientificHint = TypingHint(
        id: "scientific",
        label: "Standard form",
        example: "3.2 * 10^4",
        note: "Use * for × and ^ for the power of 10."
    )

    private static let fractionHint = TypingHint(
        id: "fraction",
        label: "Fractions",
        example: "3/4  or  1 1/2",
        note: "Use a slash for fractions, and a space for mixed numbers."
    )

    private static let powerHint = TypingHint(
        id: "power",
        label: "Powers",
        example: "x^2  or  2^3",
        note: "Use ^ for powers (or type squared / cubed)."
    )

    private static let rootHint = TypingHint(
        id: "root",
        label: "Square roots",
        example: "sqrt(2)  or  root 2",
        note: "Type sqrt(...) or tap √ on the symbol bar."
    )

    private static let piHint = TypingHint(
        id: "pi",
        label: "In terms of π",
        example: "20pi  or  20π",
        note: "Type pi for π — no need to multiply out 3.14."
    )
}
