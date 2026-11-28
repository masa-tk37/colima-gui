import Foundation

public protocol GuestAddressSource: Sendable {
  /// IPv4 addresses the Mac currently leases to guests, keyed by lowercase, colon-separated two-digit MAC address.
  func leasedIPv4ByMAC() async -> [String: String]
}
