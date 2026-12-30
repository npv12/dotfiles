// PAC file for isolated opencode-browser sidecar.
// Direct ONLY for localhost, bare internal container names, and internal Docker
// subnets — NEVER the credential broker on 172.30.242.2:8080. Everything else goes through Squid.
function FindProxyForURL(url, host) {
  if (host === "172.30.242.2" || host === "opencode-egress-proxy") {
    return "PROXY 172.30.242.2:3128";
  }
  if (
    isPlainHostName(host) ||
    host === "localhost" ||
    host === "::1" ||
    shExpMatch(host, "127.*") ||
    shExpMatch(host, "172.30.242.*") ||
    shExpMatch(host, "172.30.243.*")
  ) {
    return "DIRECT";
  }
  return "PROXY 172.30.242.2:3128";
}
