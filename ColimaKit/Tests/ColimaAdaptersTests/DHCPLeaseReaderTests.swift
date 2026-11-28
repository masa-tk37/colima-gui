import Foundation
import Testing

@testable import ColimaAdapters

@Suite struct DHCPLeaseReaderTests {
  private let now = Date(timeIntervalSince1970: 0x6900_0000)

  private func lease(_ address: String, _ hardware: String, expiry: Int) -> String {
    """
    {
    \tname=lima-cg-dev
    \tip_address=\(address)
    \thw_address=\(hardware)
    \tidentifier=\(hardware)
    \tlease=0x\(String(expiry, radix: 16))
    }

    """
  }

  @Test func octetsAreZeroPaddedAndLowercased() {
    #expect(DHCPLeaseReader.normalizedMAC("1,e:3f:BC:d2:5:f3") == "0e:3f:bc:d2:05:f3")
    #expect(DHCPLeaseReader.normalizedMAC("1,e:3f:bc") == nil)
    #expect(DHCPLeaseReader.normalizedMAC("1,zz:3f:bc:d2:35:f3") == nil)
  }

  @Test func expiredLeasesAreSkippedAndTheLatestExpiryWins() {
    let text =
      lease("192.168.64.9", "1,52:55:55:a:b:c", expiry: 0x6900_0100)
      + lease("192.168.64.3", "1,52:55:55:a:b:c", expiry: 0x6900_0200)
      + lease("192.168.64.4", "1,52:55:55:a:b:d", expiry: 0x68FF_FFFF)

    #expect(DHCPLeaseReader.parse(text, now: now) == ["52:55:55:0a:0b:0c": "192.168.64.3"])
  }

  @Test func aMissingFileYieldsNoAddresses() async {
    #expect(await DHCPLeaseReader(path: "/nonexistent/dhcpd_leases").leasedIPv4ByMAC().isEmpty)
  }
}
