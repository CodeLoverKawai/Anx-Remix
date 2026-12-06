//go:build android

package main

import (
	"net"

	"tailscale.com/net/netmon"
)

// On Android 11+ (API 30+), SELinux blocks AF_NETLINK RTM_GETLINK (netlinkrib),
// causing Go's net.Interfaces() to fail with "permission denied".
// Registering a custom interface getter with Tailscale's netmon avoids netlink
// completely while discovering the device's real local IP via UDP route lookup.
func init() {
	netmon.RegisterInterfaceGetter(androidGetInterfaces)
	netmon.UpdateLastKnownDefaultRouteInterface("wlan0")
}

func androidGetInterfaces() ([]netmon.Interface, error) {
	var addrs []net.Addr

	if conn, err := net.Dial("udp4", "1.1.1.1:80"); err == nil {
		if udpAddr, ok := conn.LocalAddr().(*net.UDPAddr); ok && udpAddr.IP != nil {
			addrs = append(addrs, &net.IPNet{
				IP:   udpAddr.IP,
				Mask: net.CIDRMask(24, 32),
			})
		}
		_ = conn.Close()
	}

	if conn, err := net.Dial("udp6", "[2606:4700:4700::1111]:80"); err == nil {
		if udpAddr, ok := conn.LocalAddr().(*net.UDPAddr); ok && udpAddr.IP != nil {
			addrs = append(addrs, &net.IPNet{
				IP:   udpAddr.IP,
				Mask: net.CIDRMask(64, 128),
			})
		}
		_ = conn.Close()
	}

	if len(addrs) == 0 {
		addrs = append(addrs, &net.IPNet{
			IP:   net.IPv4(192, 0, 2, 1),
			Mask: net.CIDRMask(24, 32),
		})
	}

	return []netmon.Interface{
		{
			Interface: &net.Interface{
				Index: 1,
				MTU:   1500,
				Name:  "wlan0",
				Flags: net.FlagUp | net.FlagBroadcast | net.FlagRunning | net.FlagMulticast,
			},
			AltAddrs: addrs,
		},
	}, nil
}
