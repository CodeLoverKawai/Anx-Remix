//go:build android

package main

import (
	"net"
	"os"

	"tailscale.com/net/netmon"
)

// On Android 11+ (API 30+), SELinux blocks AF_NETLINK RTM_GETLINK (netlinkrib),
// causing Go's net.Interfaces() to fail with "permission denied".
// Also disable portmapper / UPnP so tailscale never forks /system/bin/ip inside
// the multithreaded Android ART + Flutter process.
func init() {
	_ = os.Setenv("TS_DISABLE_UPNP", "true")
	_ = os.Setenv("TS_DEBUG_DISABLE_PORTMAPPER", "true")
	netmon.RegisterInterfaceGetter(androidGetInterfaces)
	netmon.UpdateLastKnownDefaultRouteInterface("wlan0")
}

func androidGetInterfaces() (ifaces []netmon.Interface, err error) {
	defer func() {
		if r := recover(); r != nil {
			ifaces = []netmon.Interface{
				{
					Interface: &net.Interface{
						Index: 1,
						MTU:   1500,
						Name:  "wlan0",
						Flags: net.FlagUp | net.FlagBroadcast | net.FlagRunning | net.FlagMulticast,
					},
					AltAddrs: []net.Addr{
						&net.IPNet{IP: net.IPv4(192, 0, 2, 1), Mask: net.CIDRMask(24, 32)},
					},
				},
			}
			err = nil
		}
	}()

	var addrs []net.Addr

	if conn, dialErr := net.Dial("udp4", "1.1.1.1:80"); dialErr == nil {
		if udpAddr, ok := conn.LocalAddr().(*net.UDPAddr); ok && udpAddr.IP != nil {
			addrs = append(addrs, &net.IPNet{
				IP:   udpAddr.IP,
				Mask: net.CIDRMask(24, 32),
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
