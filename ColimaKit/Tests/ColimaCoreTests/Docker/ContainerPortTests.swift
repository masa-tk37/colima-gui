import Testing

@testable import ColimaCore

private func port(_ ip: String?, _ inner: Int, _ outer: Int?, _ name: String = "tcp")
  -> ContainerPort
{
  ContainerPort(ip: ip, privatePort: inner, publicPort: outer, protocolName: name)
}

@Test func aPublishedTCPPortOpensOnLocalhost() {
  for address in [nil, "", "0.0.0.0", "::", "127.0.0.1", "::1"] {
    #expect(port(address, 80, 8080).browserURL?.absoluteString == "http://localhost:8080")
  }
}

@Test func aPortBoundToOneAddressOpensThere() {
  #expect(
    port("192.168.64.2", 80, 8080).browserURL?.absoluteString == "http://192.168.64.2:8080")
  #expect(port("fd00::2", 80, 8080).browserURL?.absoluteString == "http://[fd00::2]:8080")
}

@Test func theHTTPSPortOpensOverHTTPS() {
  #expect(port("0.0.0.0", 443, 8443).browserURL?.absoluteString == "https://localhost:8443")
}

@Test func unpublishedAndNonTCPPortsHaveNoURL() {
  #expect(port(nil, 80, nil).browserURL == nil)
  #expect(port("0.0.0.0", 53, 5353, "udp").browserURL == nil)
}
