import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

import 'storage_adapter_contract.dart';

void main() {
  runStorageAdapterContractTests(
    name: 'InMemoryStorageAdapter',
    createAdapter: ({int maxEventsPerSlot = 500}) async =>
        InMemoryStorageAdapter(maxEventsPerSlot: maxEventsPerSlot),
  );

  group('InMemoryStorageAdapter lifecycle', () {
    test('throws StateError when accessed after close()', () async {
      final adapter = InMemoryStorageAdapter();
      await adapter.initialize();
      expect(adapter.isOpen, isTrue);

      await adapter.close();
      expect(adapter.isOpen, isFalse);

      await expectLater(adapter.getSessionCount('home'), throwsStateError);
    });
  });
}
