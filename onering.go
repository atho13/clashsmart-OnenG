package outbound

import tlsC "github.com/metacubex/mihomo/component/tls"

// ParseOneRing parses OneRing format: onering:real:bug[:mode].
// Returns (real, bug) or ("", "") if not OneRing format.
// Developer: JhopanStore (https://github.com/jhopan/clash-onering)
func ParseOneRing(serverName string) (real, bug string) {
	return tlsC.ParseOneRing(serverName)
}
