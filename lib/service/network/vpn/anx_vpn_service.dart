import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/network/vpn/anx_vpn_native.dart';
import 'package:anx_reader/service/network/vpn/vpn_status.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/foundation.dart';

class AnxVpnService {
  AnxVpnService._internal();

  static final AnxVpnService instance = AnxVpnService._internal();

  late final AnxVpnBridge _bridge = AnxVpnBridge();
  final ValueNotifier<VpnStatus> statusNotifier =
      ValueNotifier<VpnStatus>(const VpnStatus.disconnected());

  Timer? _pollTimer;

  bool get isSupported => !kIsWeb && _bridge.isAvailable;

  VpnStatus get status => statusNotifier.value;

  bool get isActive => status.isActive;

  int get proxyPort => status.proxyPort;

  Future<String> _resolveStateDir() async {
    final base = await getAnxDocumentsPath();
    final dir = Directory('$base${Platform.pathSeparator}vpn_state');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }

  Future<void> autoConnectIfEnabled() async {
    if (!isSupported) return;
    if (Prefs().vpnStarting) {
      Prefs().vpnStarting = false;
      statusNotifier.value = const VpnStatus(
        state: VpnConnectionState.error,
        error: 'Previous VPN native start crashed; auto-connect paused',
      );
      AnxLog.severe(
        'AnxVpnService: detected crash during previous native VPN start, pausing this auto-connect',
      );
      return;
    }
    if (!Prefs().vpnEnabled || !Prefs().vpnAutoConnect) return;
    if (Prefs().vpnAuthKey.trim().isEmpty) return;
    await connect();
  }

  Future<bool> connect({
    String? authKey,
    String? hostname,
    String? controlUrl,
    String? provider,
  }) async {
    if (!isSupported) {
      statusNotifier.value = const VpnStatus.unsupported();
      return false;
    }

    final key = (authKey ?? Prefs().vpnAuthKey).trim();
    if (key.isEmpty) {
      statusNotifier.value = const VpnStatus(
        state: VpnConnectionState.error,
        error: 'Auth key is required',
      );
      return false;
    }

    final host = (hostname ?? Prefs().vpnHostname).trim();
    final ctrl = (controlUrl ?? Prefs().vpnControlUrl).trim();
    final prov = (provider ?? Prefs().vpnProvider).trim();

    String stateDir = '';
    try {
      stateDir = await _resolveStateDir();
    } catch (e) {
      AnxLog.warning('AnxVpnService: failed to resolve state dir: $e');
    }

    final config = jsonEncode({
      'provider': prov.isEmpty ? 'tailscale' : prov,
      'authKey': key,
      'hostname': host.isEmpty ? 'anx-remix' : host,
      'controlUrl': ctrl,
      'stateDir': stateDir,
    });

    AnxLog.info('AnxVpnService: starting embedded VPN ($prov, host=$host)');
    int port;
    Prefs().vpnStarting = true;
    try {
      port = _bridge.start(config);
    } finally {
      // Clear immediately once the native FFI call returns without crashing,
      // so closing the app while Tailscale is still negotiating never marks
      // the session as a crash or turns off vpnEnabled.
      Prefs().vpnStarting = false;
    }
    if (port <= 0) {
      statusNotifier.value = _bridge.getStatus();
      AnxLog.severe('AnxVpnService: start failed: ${statusNotifier.value.error}');
      return false;
    }

    refreshStatus();
    if (statusNotifier.value.state == VpnConnectionState.connecting) {
      _startPolling();
    }
    return true;
  }

  void disconnect() {
    _stopPolling();
    Prefs().vpnStarting = false;
    if (isSupported) {
      _bridge.stop();
    }
    statusNotifier.value = const VpnStatus.disconnected();
    AnxLog.info('AnxVpnService: disconnected');
  }

  void refreshStatus() {
    if (!isSupported) return;
    final next = _bridge.getStatus();
    statusNotifier.value = next;
    if (next.state == VpnConnectionState.connected) {
      Prefs().vpnStarting = false;
      AnxLog.info(
        'AnxVpnService: connected (${next.tailscaleIp}, proxy=127.0.0.1:${next.proxyPort})',
      );
      _stopPolling();
    } else if (next.state == VpnConnectionState.error ||
        next.state == VpnConnectionState.disconnected) {
      Prefs().vpnStarting = false;
      if (next.error.isNotEmpty) {
        AnxLog.severe('AnxVpnService: error: ${next.error}');
      }
      _stopPolling();
    }
  }

  void _startPolling() {
    _stopPolling();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      refreshStatus();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }
}
