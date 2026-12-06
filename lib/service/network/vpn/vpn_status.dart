import 'dart:convert';

enum VpnConnectionState {
  disconnected,
  connecting,
  connected,
  error,
  unsupported,
}

class VpnStatus {
  const VpnStatus({
    required this.state,
    this.proxyPort = 0,
    this.tailscaleIp = '',
    this.hostname = '',
    this.error = '',
  });

  const VpnStatus.disconnected()
      : state = VpnConnectionState.disconnected,
        proxyPort = 0,
        tailscaleIp = '',
        hostname = '',
        error = '';

  const VpnStatus.unsupported()
      : state = VpnConnectionState.unsupported,
        proxyPort = 0,
        tailscaleIp = '',
        hostname = '',
        error = '';

  final VpnConnectionState state;
  final int proxyPort;
  final String tailscaleIp;
  final String hostname;
  final String error;

  bool get isConnected => state == VpnConnectionState.connected && proxyPort > 0;
  bool get isConnecting => state == VpnConnectionState.connecting;
  bool get isActive =>
      (state == VpnConnectionState.connected ||
          state == VpnConnectionState.connecting) &&
      proxyPort > 0;

  factory VpnStatus.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const VpnStatus(
          state: VpnConnectionState.error,
          error: 'Invalid VPN status payload',
        );
      }
      final stateStr = (decoded['state'] as String? ?? '').toLowerCase();
      final state = switch (stateStr) {
        'connected' => VpnConnectionState.connected,
        'connecting' => VpnConnectionState.connecting,
        'error' => VpnConnectionState.error,
        'unsupported' => VpnConnectionState.unsupported,
        _ => VpnConnectionState.disconnected,
      };
      return VpnStatus(
        state: state,
        proxyPort: (decoded['proxyPort'] as num?)?.toInt() ?? 0,
        tailscaleIp: decoded['tailscaleIp'] as String? ?? '',
        hostname: decoded['hostname'] as String? ?? '',
        error: decoded['error'] as String? ?? '',
      );
    } catch (e) {
      return VpnStatus(
        state: VpnConnectionState.error,
        error: 'Failed to parse VPN status: $e',
      );
    }
  }
}
