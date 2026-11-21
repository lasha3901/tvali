//
//  SyntaxHighlighter.swift
//  Tvali
//
//  A tiny built-in highlighter for Reader code blocks (brief §7.1: "tiny
//  built-in highlighter or skip; no heavy dependency"). One small lexer
//  configured per language family; it colors keywords, strings, numbers,
//  comments, types, calls, attributes, shell variables/prompts, JSON keys,
//  markup tags and diff lines. It never guesses a language: unknown or
//  missing languages stay plain.
//

import SwiftUI

nonisolated enum SyntaxKind: Sendable, Equatable {
    case plain, keyword, string, number, comment, type, function, attribute, variable, prompt, inserted, deleted
}

/// Colors and emphasis for each token kind; every style brings its own.
nonisolated struct SyntaxPalette: Equatable, Sendable {
    let keyword: Color
    let string: Color
    let number: Color
    let comment: Color
    let type: Color
    let function: Color
    let attribute: Color
    let variable: Color
    let inserted: Color
    let deleted: Color
    let keywordWeight: Font.Weight
    let italicComments: Bool

    func color(for kind: SyntaxKind) -> Color? {
        switch kind {
        case .plain: nil
        case .keyword: keyword
        case .string: string
        case .number: number
        case .comment, .prompt: comment
        case .type: type
        case .function: function
        case .attribute: attribute
        case .variable: variable
        case .inserted: inserted
        case .deleted: deleted
        }
    }
}

// MARK: - Language specs

nonisolated struct LanguageSpec: Sendable {
    var keywords: Set<String> = []
    var caseInsensitiveKeywords = false
    var lineComments: [String] = []
    var blockComment: (open: String, close: String)?
    var quotes: Set<Character> = ["\"", "'"]
    /// Quotes whose strings may span lines (JS template literals).
    var multilineQuotes: Set<Character> = []
    /// Triple-quoted strings (Python, Swift).
    var tripleQuotes: [String] = []
    /// Characters that start an attribute/annotation (@main, #[derive]).
    var attributePrefixes: Set<Character> = []
    /// `$NAME` / `${NAME}` variables (shell).
    var dollarVariables = false
    /// Capitalised identifiers are types.
    var capitalizedTypes = true
    /// Line prompts that are shown muted ("$ ", ">>> ").
    var prompts: [String] = []
    /// `key:` / `"key":` / `key =` before a value is an attribute (JSON, YAML, CSS, TOML).
    var keyBeforeColon = false
    var keyBeforeEquals = false
    /// HTML/XML: tag names and attributes inside <…>.
    var markup = false
    /// unified diff: whole +/- lines.
    var diff = false
    /// `name!(…)` is a macro call (Rust). Elsewhere `!` is unwrap/negation.
    var bangMacros = false
}

nonisolated enum SyntaxHighlighter {

    /// Code longer than this is shown plain (keeps huge blocks cheap).
    static let maxLength = 30_000

    static func spec(for language: String?) -> LanguageSpec? {
        guard let raw = language?.lowercased() else { return nil }
        switch raw {
        case "swift":
            return LanguageSpec(keywords: swiftKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                tripleQuotes: ["\"\"\""], attributePrefixes: ["@", "#"])
        case "js", "javascript", "jsx", "mjs", "cjs", "ts", "typescript", "tsx", "node":
            return LanguageSpec(keywords: jsKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                quotes: ["\"", "'", "`"], multilineQuotes: ["`"], attributePrefixes: ["@"])
        case "py", "python", "python3", "py3", "pycon", "ipython":
            return LanguageSpec(keywords: pythonKeywords, lineComments: ["#"], tripleQuotes: ["\"\"\"", "'''"],
                                attributePrefixes: ["@"], prompts: [">>> ", "... "])
        case "rs", "rust":
            return LanguageSpec(keywords: rustKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                quotes: ["\""], attributePrefixes: ["#"], bangMacros: true)
        case "go", "golang":
            return LanguageSpec(keywords: goKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                quotes: ["\"", "'", "`"], multilineQuotes: ["`"])
        case "c", "h", "cpp", "c++", "cc", "hpp", "cxx", "objc", "objective-c", "objectivec", "m", "mm",
             "cs", "csharp", "c#", "java":
            return LanguageSpec(keywords: cFamilyKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                attributePrefixes: ["@", "#"])
        case "kt", "kotlin", "kts":
            return LanguageSpec(keywords: kotlinKeywords, lineComments: ["//"], blockComment: ("/*", "*/"),
                                tripleQuotes: ["\"\"\""], attributePrefixes: ["@"])
        case "rb", "ruby":
            return LanguageSpec(keywords: rubyKeywords, lineComments: ["#"], attributePrefixes: [":"])
        case "sh", "bash", "shell", "zsh", "console", "shell-session", "shellsession", "terminal", "fish":
            return LanguageSpec(keywords: shellKeywords, lineComments: ["#"], dollarVariables: true,
                                capitalizedTypes: false, prompts: ["$ ", "% ", "❯ "])
        case "json", "jsonc", "json5":
            return LanguageSpec(keywords: ["true", "false", "null"], lineComments: ["//"], blockComment: ("/*", "*/"),
                                quotes: ["\""], capitalizedTypes: false, keyBeforeColon: true)
        case "yaml", "yml":
            return LanguageSpec(keywords: ["true", "false", "null", "yes", "no", "on", "off"], lineComments: ["#"],
                                capitalizedTypes: false, keyBeforeColon: true)
        case "toml", "ini", "cfg", "conf":
            return LanguageSpec(keywords: ["true", "false"], lineComments: ["#", ";"], capitalizedTypes: false,
                                keyBeforeEquals: true)
        case "css", "scss", "sass", "less":
            return LanguageSpec(keywords: ["important", "inherit", "initial", "unset", "none", "auto"],
                                lineComments: ["//"], blockComment: ("/*", "*/"), attributePrefixes: ["@"],
                                capitalizedTypes: false, keyBeforeColon: true)
        case "html", "htm", "xml", "xhtml", "svg", "vue", "plist", "xaml":
            return LanguageSpec(blockComment: ("<!--", "-->"), capitalizedTypes: false, markup: true)
        case "sql", "mysql", "postgres", "postgresql", "sqlite", "psql":
            return LanguageSpec(keywords: sqlKeywords, caseInsensitiveKeywords: true, lineComments: ["--"],
                                blockComment: ("/*", "*/"), capitalizedTypes: false)
        case "diff", "patch":
            return LanguageSpec(capitalizedTypes: false, diff: true)
        default:
            return nil
        }
    }

    // MARK: Rendering

    /// The whole code block as an AttributedString. Plain when the language
    /// is unknown or the block is very large.
    static func attributed(_ code: String, language: String?, palette: SyntaxPalette,
                           font: Font, boldFont: Font, plainColor: Color) -> AttributedString {
        guard code.count <= maxLength, let spec = spec(for: language) else {
            var plain = AttributedString(code)
            plain.font = font
            plain.foregroundColor = plainColor
            return plain
        }
        var result = AttributedString()
        for (text, kind) in tokens(code, spec: spec) {
            var piece = AttributedString(text)
            piece.foregroundColor = palette.color(for: kind) ?? plainColor
            if kind == .keyword && palette.keywordWeight != .regular {
                piece.font = boldFont
            } else if kind == .comment && palette.italicComments {
                piece.font = font.italic()
            } else {
                piece.font = font
            }
            result.append(piece)
        }
        return result
    }

    // MARK: Lexer

    /// Splits code into (text, kind) runs. Adjacent runs of the same kind are merged.
    static func tokens(_ code: String, spec: LanguageSpec) -> [(String, SyntaxKind)] {
        if spec.diff { return diffTokens(code) }

        let chars = Array(code)
        var out: [(String, SyntaxKind)] = []
        var i = 0
        var lineStart = true
        var inTag = false        // markup: inside <…>
        var expectTagName = false

        func emit(_ s: String, _ kind: SyntaxKind) {
            guard !s.isEmpty else { return }
            if let last = out.last, last.1 == kind {
                out[out.count - 1].0 += s
            } else {
                out.append((s, kind))
            }
        }
        func matches(_ token: String, at index: Int) -> Bool {
            let t = Array(token)
            guard index + t.count <= chars.count else { return false }
            for k in 0..<t.count where chars[index + k] != t[k] { return false }
            return true
        }
        func readUntil(_ end: String, from start: Int) -> Int {
            var j = start
            while j < chars.count {
                if matches(end, at: j) { return j + end.count }
                j += 1
            }
            return chars.count
        }
        func isIdentStart(_ c: Character) -> Bool { c == "_" || c.isLetter }
        func isIdent(_ c: Character) -> Bool { c == "_" || c.isLetter || c.isNumber }
        func nextNonSpace(from j: Int) -> Character? {
            var k = j
            while k < chars.count, chars[k] == " " || chars[k] == "\t" { k += 1 }
            return k < chars.count ? chars[k] : nil
        }

        while i < chars.count {
            let c = chars[i]

            if c == "\n" {
                emit("\n", .plain)
                i += 1
                lineStart = true
                continue
            }

            // Prompts at the start of a line ("$ ", ">>> ").
            if lineStart, let prompt = spec.prompts.first(where: { matches($0, at: i) }) {
                emit(prompt, .prompt)
                i += prompt.count
                lineStart = false
                continue
            }
            if c != " " && c != "\t" { lineStart = false }

            // Block comments.
            if let block = spec.blockComment, matches(block.open, at: i) {
                let end = readUntil(block.close, from: i + block.open.count)
                emit(String(chars[i..<end]), .comment)
                i = end
                continue
            }

            // Markup tags.
            if spec.markup {
                if c == "<" {
                    emit("<", .plain)
                    i += 1
                    if i < chars.count, chars[i] == "/" || chars[i] == "!" || chars[i] == "?" {
                        emit(String(chars[i]), .plain)
                        i += 1
                    }
                    inTag = true
                    expectTagName = true
                    continue
                }
                if c == ">" && inTag {
                    emit(">", .plain)
                    i += 1
                    inTag = false
                    continue
                }
                if !inTag {
                    // Text content: entities like &amp; as numbers, the rest plain.
                    if c == "&", let semi = chars[i...].prefix(10).firstIndex(of: ";") {
                        emit(String(chars[i...semi]), .number)
                        i = semi + 1
                    } else {
                        emit(String(c), .plain)
                        i += 1
                    }
                    continue
                }
            }

            // Line comments ("#" only for languages that use it).
            if let marker = spec.lineComments.first(where: { matches($0, at: i) }),
               !(marker == "#" && spec.dollarVariables && i > 0 && chars[i - 1] == "$") {
                var j = i
                while j < chars.count, chars[j] != "\n" { j += 1 }
                emit(String(chars[i..<j]), .comment)
                i = j
                continue
            }

            // Triple-quoted strings.
            if let triple = spec.tripleQuotes.first(where: { matches($0, at: i) }) {
                let end = readUntil(triple, from: i + triple.count)
                emit(String(chars[i..<end]), .string)
                i = end
                continue
            }

            // Strings. A lone apostrophe inside a word (Rust lifetimes, English) is not a string.
            if spec.quotes.contains(c), !(c == "'" && i > 0 && isIdent(chars[i - 1])) {
                var j = i + 1
                let multiline = spec.multilineQuotes.contains(c)
                while j < chars.count {
                    if chars[j] == "\\" { j += 2; continue }
                    if chars[j] == c { j += 1; break }
                    if chars[j] == "\n" && !multiline { break }
                    j += 1
                }
                j = min(j, chars.count)
                let text = String(chars[i..<j])
                let isKey = spec.keyBeforeColon && nextNonSpace(from: j) == ":"
                emit(text, isKey ? .attribute : .string)
                i = j
                continue
            }

            // Shell variables.
            if spec.dollarVariables, c == "$", i + 1 < chars.count {
                var j = i + 1
                if chars[j] == "{" {
                    while j < chars.count, chars[j] != "}", chars[j] != "\n" { j += 1 }
                    j = min(j + 1, chars.count)
                } else if isIdentStart(chars[j]) || chars[j].isNumber || "@#?*!$".contains(chars[j]) {
                    j += 1
                    while j < chars.count, isIdent(chars[j]) { j += 1 }
                }
                if j > i + 1 {
                    emit(String(chars[i..<j]), .variable)
                    i = j
                    continue
                }
            }

            // Numbers (not inside identifiers).
            if c.isNumber && c.isASCII, i == 0 || !isIdent(chars[i - 1]) {
                var j = i + 1
                while j < chars.count, chars[j].isHexDigit || "xXoObB_.".contains(chars[j]) {
                    // "1..<5": stop before a range operator.
                    if chars[j] == ".", j + 1 < chars.count, chars[j + 1] == "." { break }
                    j += 1
                }
                emit(String(chars[i..<j]), .number)
                i = j
                continue
            }

            // Attributes / annotations: @main, #available, #[derive(...)], :symbol.
            if spec.attributePrefixes.contains(c), i + 1 < chars.count,
               isIdentStart(chars[i + 1]) || chars[i + 1] == "[" || chars[i + 1] == "!",
               i == 0 || !isIdent(chars[i - 1]) {
                var j = i + 1
                if chars[j] == "[" || chars[j] == "!" {
                    while j < chars.count, chars[j] != "]", chars[j] != "\n" { j += 1 }
                    j = min(j + 1, chars.count)
                } else {
                    while j < chars.count, isIdent(chars[j]) || chars[j] == "-" { j += 1 }
                }
                emit(String(chars[i..<j]), .attribute)
                i = j
                continue
            }

            // Identifiers, keywords, types, calls.
            if isIdentStart(c) {
                var j = i + 1
                while j < chars.count, isIdent(chars[j]) || (spec.markup && inTag && (chars[j] == "-" || chars[j] == ":")) { j += 1 }
                let word = String(chars[i..<j])
                let kind: SyntaxKind
                if spec.markup && inTag {
                    kind = expectTagName ? .keyword : .attribute
                    expectTagName = false
                } else if spec.caseInsensitiveKeywords ? spec.keywords.contains(word.lowercased()) : spec.keywords.contains(word) {
                    kind = .keyword
                } else if spec.keyBeforeColon && nextNonSpace(from: j) == ":" && !(j + 1 < chars.count && chars[j] == ":" && chars[j + 1] == ":") {
                    kind = .attribute
                } else if spec.keyBeforeEquals && lineIsKeyStart(chars, wordStart: i) && nextNonSpace(from: j) == "=" {
                    kind = .attribute
                } else if j < chars.count,
                          chars[j] == "(" || (spec.bangMacros && chars[j] == "!" && j + 1 < chars.count && chars[j + 1] != "=") {
                    kind = .function
                } else if spec.capitalizedTypes, c.isUppercase {
                    kind = .type
                } else {
                    kind = .plain
                }
                emit(word, kind)
                i = j
                continue
            }

            emit(String(c), .plain)
            i += 1
        }
        return out
    }

    /// True if only whitespace precedes `wordStart` on its line.
    private static func lineIsKeyStart(_ chars: [Character], wordStart: Int) -> Bool {
        var k = wordStart - 1
        while k >= 0, chars[k] != "\n" {
            if chars[k] != " " && chars[k] != "\t" { return false }
            k -= 1
        }
        return true
    }

    private static func diffTokens(_ code: String) -> [(String, SyntaxKind)] {
        var out: [(String, SyntaxKind)] = []
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() {
            let kind: SyntaxKind
            if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("diff ") || line.hasPrefix("index ") {
                kind = .keyword
            } else if line.hasPrefix("@@") {
                kind = .attribute
            } else if line.hasPrefix("+") {
                kind = .inserted
            } else if line.hasPrefix("-") {
                kind = .deleted
            } else {
                kind = .plain
            }
            out.append((String(line) + (index < lines.count - 1 ? "\n" : ""), kind))
        }
        return out
    }

    // MARK: Keyword sets

    static let swiftKeywords: Set<String> = [
        "let", "var", "func", "if", "else", "guard", "return", "struct", "class", "enum", "protocol", "extension",
        "import", "for", "in", "while", "repeat", "switch", "case", "default", "break", "continue", "where",
        "throws", "throw", "rethrows", "try", "catch", "do", "async", "await", "actor", "some", "any", "self",
        "Self", "init", "deinit", "static", "private", "fileprivate", "internal", "public", "open", "final",
        "override", "mutating", "nonmutating", "nonisolated", "inout", "defer", "is", "as", "nil", "true", "false",
        "typealias", "associatedtype", "subscript", "get", "set", "willSet", "didSet", "lazy", "weak", "unowned",
        "convenience", "required", "operator", "indirect", "consuming", "borrowing", "sending", "package",
    ]
    static let jsKeywords: Set<String> = [
        "const", "let", "var", "function", "return", "if", "else", "for", "while", "do", "switch", "case",
        "default", "break", "continue", "new", "this", "class", "extends", "super", "import", "export", "from",
        "as", "async", "await", "yield", "try", "catch", "finally", "throw", "typeof", "instanceof", "in", "of",
        "void", "delete", "null", "undefined", "true", "false", "interface", "type", "enum", "implements",
        "public", "private", "protected", "readonly", "static", "declare", "namespace", "keyof", "satisfies",
    ]
    static let pythonKeywords: Set<String> = [
        "def", "class", "return", "if", "elif", "else", "for", "while", "in", "not", "and", "or", "is", "None",
        "True", "False", "import", "from", "as", "with", "try", "except", "finally", "raise", "pass", "break",
        "continue", "lambda", "yield", "global", "nonlocal", "async", "await", "assert", "del", "match", "case",
        "self", "cls",
    ]
    static let rustKeywords: Set<String> = [
        "fn", "let", "mut", "pub", "struct", "enum", "impl", "trait", "for", "in", "if", "else", "match", "loop",
        "while", "return", "use", "mod", "crate", "self", "Self", "super", "as", "where", "move", "ref", "const",
        "static", "unsafe", "extern", "dyn", "async", "await", "type", "true", "false", "break", "continue",
    ]
    static let goKeywords: Set<String> = [
        "func", "package", "import", "var", "const", "type", "struct", "interface", "map", "chan", "go", "defer",
        "return", "if", "else", "for", "range", "switch", "case", "default", "break", "continue", "select",
        "fallthrough", "nil", "true", "false",
    ]
    static let cFamilyKeywords: Set<String> = [
        "int", "char", "void", "double", "float", "long", "short", "unsigned", "signed", "struct", "union",
        "typedef", "enum", "static", "const", "return", "if", "else", "for", "while", "do", "switch", "case",
        "default", "break", "continue", "sizeof", "goto", "extern", "auto", "register", "volatile", "class",
        "public", "private", "protected", "new", "delete", "this", "virtual", "template", "typename",
        "namespace", "using", "nullptr", "true", "false", "bool", "final", "abstract", "interface", "extends",
        "implements", "import", "package", "throws", "throw", "try", "catch", "finally", "null", "var",
        "string", "self", "nil", "YES", "NO", "id",
    ]
    static let kotlinKeywords: Set<String> = [
        "fun", "val", "var", "class", "object", "interface", "when", "if", "else", "for", "while", "return",
        "import", "package", "is", "in", "null", "true", "false", "data", "sealed", "override", "private",
        "public", "internal", "open", "suspend", "companion", "this", "super", "try", "catch", "throw",
    ]
    static let rubyKeywords: Set<String> = [
        "def", "end", "class", "module", "if", "elsif", "else", "unless", "while", "until", "for", "in", "do",
        "return", "yield", "begin", "rescue", "ensure", "nil", "true", "false", "self", "require", "then",
    ]
    static let shellKeywords: Set<String> = [
        "if", "then", "else", "elif", "fi", "for", "while", "do", "done", "case", "esac", "in", "function",
        "return", "export", "local", "echo", "cd", "sudo", "source", "alias", "set", "unset",
    ]
    static let sqlKeywords: Set<String> = [
        "select", "from", "where", "insert", "into", "values", "update", "set", "delete", "create", "table",
        "alter", "drop", "join", "left", "right", "inner", "outer", "on", "group", "by", "order", "having",
        "limit", "as", "and", "or", "not", "null", "is", "in", "like", "distinct", "primary", "key", "foreign",
        "references", "index", "with", "union", "all", "case", "when", "then", "else", "end", "returning",
    ]
}
