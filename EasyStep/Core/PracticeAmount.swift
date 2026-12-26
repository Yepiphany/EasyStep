import Foundation

/// Exact decimal input shared by the two practice keypads.
struct PracticeAmount {
  private(set) var amount = ""

  var isPositive: Bool { amount.contains { "123456789".contains($0) } }
  var formatted: String {
    let parts = amount.components(separatedBy: ".")
    let fraction = parts.count > 1 ? parts[1] : ""
    return (parts[0].isEmpty ? "0" : parts[0]) + "." + (fraction + "00").prefix(2)
  }

  mutating func enter(_ key: String) {
    if key == "delete" {
      if !amount.isEmpty { amount.removeLast() }
    } else if key == "." {
      if !amount.contains(".") { amount = amount.isEmpty ? "0." : amount + "." }
    } else if key.count == 1 && "0123456789".contains(key) {
      if let dot = amount.firstIndex(of: ".") {
        guard amount[dot...].count < 3 else { return }
      } else {
        guard amount.count < 5 else { return }
        if amount == "0" { amount = "" }
      }
      amount += key
    }
  }
}
