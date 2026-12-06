import 'package:anx_reader/providers/tb_groups.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late ProviderContainer container;

  setUp(() async {
    await openTestDatabase();
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await closeTestDatabase();
  });

  test('groupDaoProvider loads seeded Root group and inserts child groups',
      () async {
    final initial = await container.read(groupDaoProvider.future);
    expect(initial.map((g) => g.id), contains(0));

    final notifier = container.read(groupDaoProvider.notifier);
    expect(await notifier.insertGroup(0), 0); // Root already exists

    final newId = await notifier.insertGroup(7);
    expect(newId, 7);

    final fetched = await notifier.getGroup(7);
    expect(fetched, isNotNull);
    expect(fetched!.parentId, 0);

    final children = await notifier.getChildGroups(0);
    expect(children.map((g) => g.id), contains(7));
  });
}
