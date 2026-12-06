import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:anx_reader/service/network/vpn/vpn_status.dart';
import 'package:anx_reader/utils/log/common.dart';

typedef _VpnStartNative = ffi.Int32 Function(ffi.Pointer<ffi.Uint8> configJson);
typedef _VpnStartDart = int Function(ffi.Pointer<ffi.Uint8> configJson);

typedef _VpnStopNative = ffi.Void Function();
typedef _VpnStopDart = void Function();

typedef _VpnStatusNative = ffi.Pointer<ffi.Uint8> Function();
typedef _VpnStatusDart = ffi.Pointer<ffi.Uint8> Function();

typedef _VpnFreeNative = ffi.Void Function(ffi.Pointer<ffi.Uint8> ptr);
typedef _VpnFreeDart = void Function(ffi.Pointer<ffi.Uint8> ptr);

typedef _MallocNative = ffi.Pointer<ffi.Uint8> Function(ffi.IntPtr size);
typedef _MallocDart = ffi.Pointer<ffi.Uint8> Function(int size);

typedef _FreeNative = ffi.Void Function(ffi.Pointer<ffi.Uint8> ptr);
typedef _FreeDart = void Function(ffi.Pointer<ffi.Uint8> ptr);

class AnxVpnBridge {
  AnxVpnBridge() {
    _loadLibrary();
  }

  ffi.DynamicLibrary? _lib;
  _VpnStartDart? _start;
  _VpnStopDart? _stop;
  _VpnStatusDart? _status;
  _VpnFreeDart? _vpnFree;
  _MallocDart? _malloc;
  _FreeDart? _free;

  bool get isAvailable =>
      _lib != null &&
      _start != null &&
      _stop != null &&
      _status != null &&
      _vpnFree != null &&
      _malloc != null &&
      _free != null;

  void _loadLibrary() {
    if (!Platform.isLinux && !Platform.isAndroid) {
      return;
    }

    final candidates = <String>[
      'libanx_vpn.so',
      if (Platform.isLinux) ...[
        '${File(Platform.resolvedExecutable).parent.path}/lib/libanx_vpn.so',
        '/app/anx_remix/lib/libanx_vpn.so',
      ],
    ];

    for (final path in candidates) {
      try {
        _lib = ffi.DynamicLibrary.open(path);
        break;
      } catch (_) {}
    }

    if (_lib == null) {
      AnxLog.warning('AnxVpnBridge: libanx_vpn.so not found');
      return;
    }

    try {
      final process = ffi.DynamicLibrary.process();
      _malloc = process.lookupFunction<_MallocNative, _MallocDart>('malloc');
      _free = process.lookupFunction<_FreeNative, _FreeDart>('free');
      _start = _lib!.lookupFunction<_VpnStartNative, _VpnStartDart>(
        'anx_vpn_start',
      );
      _stop = _lib!.lookupFunction<_VpnStopNative, _VpnStopDart>(
        'anx_vpn_stop',
      );
      _status = _lib!.lookupFunction<_VpnStatusNative, _VpnStatusDart>(
        'anx_vpn_status_json',
      );
      _vpnFree = _lib!.lookupFunction<_VpnFreeNative, _VpnFreeDart>(
        'anx_vpn_free',
      );
    } catch (e) {
      AnxLog.severe('AnxVpnBridge: failed to resolve symbols: $e');
      _lib = null;
    }
  }

  ffi.Pointer<ffi.Uint8> _toCString(String str) {
    final bytes = utf8.encode(str);
    final ptr = _malloc!(bytes.length + 1);
    final view = ptr.asTypedList(bytes.length + 1);
    view.setAll(0, bytes);
    view[bytes.length] = 0;
    return ptr;
  }

  String _fromCString(ffi.Pointer<ffi.Uint8> ptr) {
    if (ptr == ffi.nullptr) return '';
    var len = 0;
    while (ptr[len] != 0) {
      len++;
    }
    return utf8.decode(ptr.asTypedList(len), allowMalformed: true);
  }

  int start(String configJson) {
    if (!isAvailable) return -1;
    final ptr = _toCString(configJson);
    try {
      return _start!(ptr);
    } finally {
      _free!(ptr);
    }
  }

  void stop() {
    if (!isAvailable) return;
    _stop!();
  }

  VpnStatus getStatus() {
    if (!isAvailable) return const VpnStatus.unsupported();
    final ptr = _status!();
    if (ptr == ffi.nullptr) {
      return const VpnStatus.disconnected();
    }
    try {
      final raw = _fromCString(ptr);
      return VpnStatus.fromJsonString(raw);
    } finally {
      _vpnFree!(ptr);
    }
  }
}
