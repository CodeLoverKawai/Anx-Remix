import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/service/sync/sync_client_factory.dart';
import 'package:anx_reader/service/sync/webdav_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SyncClientFactory', () {
    tearDown(() {
      SyncClientFactory.resetCurrentClient();
    });

    test('creates WebdavClient for SyncProtocol.webdav', () {
      final client = SyncClientFactory.createClient(
        SyncProtocol.webdav,
        {
          'url': 'https://dav.example.com',
          'username': 'alice',
          'password': 'secret',
        },
      );

      expect(client, isA<WebdavClient>());
      expect(client.protocolName, 'WebDAV');
    });

    test('throws UnimplementedError for unimplemented protocols', () {
      for (final protocol in [
        SyncProtocol.ftp,
        SyncProtocol.s3,
        SyncProtocol.googleDrive,
        SyncProtocol.oneDrive,
        SyncProtocol.dropbox,
      ]) {
        expect(
          () => SyncClientFactory.createClient(protocol, const {}),
          throwsA(isA<UnimplementedError>()),
          reason: '$protocol should throw UnimplementedError',
        );
      }
    });

    test('availableProtocols exposes only implemented protocols', () {
      expect(SyncClientFactory.availableProtocols, [SyncProtocol.webdav]);
    });

    test('resetCurrentClient clears active client and readiness', () {
      SyncClientFactory.resetCurrentClient();
      expect(SyncClientFactory.currentClient, isNull);
      expect(SyncClientFactory.isCurrentClientReady, isFalse);
    });
  });
}
