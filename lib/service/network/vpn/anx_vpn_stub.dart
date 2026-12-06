import 'package:anx_reader/service/network/vpn/vpn_status.dart';

class AnxVpnBridge {
  bool get isAvailable => false;

  int start(String configJson) => -1;

  void stop() {}

  VpnStatus getStatus() => const VpnStatus.unsupported();
}
