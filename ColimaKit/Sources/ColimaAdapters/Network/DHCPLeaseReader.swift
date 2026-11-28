import ColimaCore
import Foundation

/// Reads the leases macOS's `bootpd` hands to vzNAT guests. The file is world-readable, so no guest login is needed.
public struct DHCPLeaseReader: GuestAddressSource {
  private let path: String
  private let now: @Sendable () -> Date

  public init(
    path: String = "/var/db/dhcpd_leases", now: @escaping @Sendable () -> Date = Date.init
  ) {
    self.path = path
    self.now = now
  }

  @concurrent public func leasedIPv4ByMAC() async -> [String: String] {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [:] }
    return Self.parse(text, now: now())
  }

  /// `lease` is the expiry as hex Unix seconds; an expired entry may name an address now given to another guest.
  static func parse(_ text: String, now: Date) -> [String: String] {
    var best: [String: (address: String, expiry: Int)] = [:]
    for block in text.components(separatedBy: "}") {
      var fields: [String: String] = [:]
      for line in block.split(whereSeparator: \.isNewline) {
        let pair = line.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
        if pair.count == 2 { fields[String(pair[0])] = String(pair[1]) }
      }
      guard let address = fields["ip_address"], let hardware = fields["hw_address"],
        let mac = normalizedMAC(hardware), let expiry = fields["lease"].flatMap(hexSeconds),
        TimeInterval(expiry) > now.timeIntervalSince1970
      else { continue }
      if let current = best[mac], current.expiry >= expiry { continue }
      best[mac] = (address, expiry)
    }
    return best.mapValues(\.address)
  }

  /// `bootpd` writes `1,e:3f:…`: a hardware type, then octets without leading zeros.
  static func normalizedMAC(_ hardware: String) -> String? {
    let address = hardware.split(separator: ",", maxSplits: 1).last.map(String.init) ?? hardware
    let octets = address.split(separator: ":")
    guard octets.count == 6,
      octets.allSatisfy({ (1...2).contains($0.count) && UInt8($0, radix: 16) != nil })
    else { return nil }
    return octets.map { $0.count == 1 ? "0" + $0.lowercased() : $0.lowercased() }.joined(
      separator: ":")
  }

  private static func hexSeconds(_ text: String) -> Int? {
    Int(text.hasPrefix("0x") ? String(text.dropFirst(2)) : text, radix: 16)
  }
}
