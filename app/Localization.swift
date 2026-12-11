import Foundation

enum L10n {
    /// Devuelve la traducción de `key` en el idioma actual. Las claves son
    /// las cadenas en español; si falta la traducción, se usa el español.
    static func t(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, comment: "")
        guard !args.isEmpty else { return format }
        return String(format: format, locale: Locale.current, arguments: args)
    }
}
