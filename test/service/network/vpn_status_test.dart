import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/network/vpn/vpn_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('VpnStatus.fromJsonString parses connected status with IP and port', () {
    final status = VpnStatus.fromJsonString(
      '{"state":"connected","proxyPort":41234,"tailscaleIp":"100.64.1.2","hostname":"anx-remix","error":""}',
    );
    expect(status.state, VpnConnectionState.connected);
    expect(status.isConnected, isTrue);
    expect(status.isActive, isTrue);
    expect(status.proxyPort, 41234);
    expect(status.tailscaleIp, '100.64.1.2');
    expect(status.hostname, 'anx-remix');
  });

  test('VpnStatus.fromJsonString handles error and malformed JSON safely', () {
    final errStatus = VpnStatus.fromJsonString(
      '{"state":"error","error":"invalid auth key"}',
    );
    expect(errStatus.state, VpnConnectionState.error);
    expect(errStatus.isActive, isFalse);
    expect(errStatus.error, 'invalid auth key');

    final malformed = VpnStatus.fromJsonString('not-json');
    expect(malformed.state, VpnConnectionState.error);
    expect(malformed.isConnected, isFalse);
  });

  test('PrefsVpn persists authKey, hostname, controlUrl, and autoConnect', () async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();

    expect(Prefs().vpnEnabled, isFalse);
    expect(Prefs().vpnHostname, 'anx-remix');
    expect(Prefs().vpnAutoConnect, isTrue);

    Prefs().vpnEnabled = true;
    Prefs().vpnAuthKey = '  tskey-auth-test123  ';
    Prefs().vpnHostname = 'my-reader';
    Prefs().vpnControlUrl = 'https://headscale.example.com';
    Prefs().vpnAutoConnect = false;

    expect(Prefs().vpnEnabled, isTrue);
    expect(Prefs().vpnAuthKey, 'tskey-auth-test123');
    expect(Prefs().vpnHostname, 'my-reader');
    expect(Prefs().vpnControlUrl, 'https://headscale.example.com');
    expect(Prefs().vpnAutoConnect, isFalse);
  });
}
