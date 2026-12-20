import Foundation

func L(_ key: String, _ arguments: CVarArg...) -> String {
  let format = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
  return arguments.isEmpty
    ? format : String(format: format, locale: Locale.current, arguments: arguments)
}
