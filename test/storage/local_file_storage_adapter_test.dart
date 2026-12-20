import 'dart:convert';
import 'dart:io';

import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

import 'storage_adapter_contract.dart';

void main() {
  late Directory tempDir;
  var fileCounter = 0;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('edgix_test_');
  });

  tearDownAll(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  File nextFile() {
    fileCounter += 1;
    return File('${tempDir.path}/store_$fileCounter.json');
  }

  runStorageAdapterContractTests(
    name: 'LocalFileStorageAdapter',
    createAdapter: ({int maxEventsPerSlot = 500}) async =>
        LocalFileStorageAdapter(
          file: nextFile(),
          maxEventsPerSlot: maxEventsPerSlot,
        ),
  );

  group('LocalFileStorageAdapter lifecycle', () {
    test('throws StateError before initialize() and after close()', () async {
      final adapter = LocalFileStorageAdapter(file: nextFile());

      await expectLater(adapter.getSessionCount('home'), throwsStateError);

      await adapter.initialize();
      expect(adapter.isOpen, isTrue);

      await adapter.close();
      expect(adapter.isOpen, isFalse);

      await expectLater(adapter.getSessionCount('home'), throwsStateError);
    });
  });

  group('LocalFileStorageAdapter durability & KPIs', () {
    test(
      'persists events, 14-dim arm matrices, and sessions across restart',
      () async {
        final file = nextFile();
        final now = DateTime(2026, 12, 15, 13, 15);
        final event = InteractionEvent(
          slotId: 'home_quick_actions',
          itemId: 'order_coffee',
          type: InteractionType.tap,
          timestamp: now,
          timeToTapMs: 310,
          reward: 0.95,
          contextVector: List<double>.filled(14, 0.25),
        );
        final arm =
            ArmModelState.initial(
              slotId: 'home_quick_actions',
              itemId: 'order_coffee',
              dimension: 14,
              updatedAt: now,
            ).copyWith(
              bVector: List<double>.generate(14, (i) => i * 0.1),
              pullCount: 5,
            );

        // Session 1: write and close
        final writer = LocalFileStorageAdapter(file: file);
        await writer.initialize();
        await writer.saveEvent(event);
        await writer.saveArmState(arm);
        await writer.incrementSessionCount('home_quick_actions');
        await writer.incrementSessionCount('home_quick_actions');
        await writer.close();

        // Session 2 (simulated cold app restart): reopen from same file
        final reader = LocalFileStorageAdapter(file: file);
        await reader.initialize();

        expect(await reader.getEvents('home_quick_actions'), equals([event]));
        expect(
          await reader.getArmState('home_quick_actions', 'order_coffee'),
          equals(arm),
        );
        expect(await reader.getSessionCount('home_quick_actions'), 2);
        expect(await reader.fileSizeBytes(), greaterThan(0));

        await reader.close();
      },
    );

    test(
      'serializes concurrent writes safely without leaving temp files',
      () async {
        final file = nextFile();
        final adapter = LocalFileStorageAdapter(
          file: file,
          maxEventsPerSlot: 50,
        );
        await adapter.initialize();

        final futures = <Future<Object?>>[];
        for (var i = 0; i < 20; i++) {
          futures.add(
            adapter.saveEvent(
              InteractionEvent(
                slotId: 'concurrent_slot',
                itemId: 'item_$i',
                type: InteractionType.tap,
                timestamp: DateTime(2026, 12, 15, 14, i),
              ),
            ),
          );
          futures.add(adapter.incrementSessionCount('concurrent_slot'));
        }

        await Future.wait(futures);
        await adapter.close();

        // Atomic rename should leave no stray .tmp file behind
        expect(await File('${file.path}.tmp').exists(), isFalse);

        // Reopen and verify full integrity
        final reopened = LocalFileStorageAdapter(
          file: file,
          maxEventsPerSlot: 50,
        );
        await reopened.initialize();
        expect((await reopened.getEvents('concurrent_slot')).length, 20);
        expect(await reopened.getSessionCount('concurrent_slot'), 20);
        await reopened.close();
      },
    );

    test(
      'recovers cleanly from corrupted JSON when resetOnCorruption is true',
      () async {
        final file = nextFile();
        await file.writeAsString('{corrupted_json_truncated', flush: true);

        final adapter = LocalFileStorageAdapter(file: file);
        await adapter.initialize();

        expect(await adapter.getSessionCount('home'), 0);
        expect(await adapter.getEvents('home'), isEmpty);

        // Subsequent writes overwrite the corrupted file cleanly
        await adapter.incrementSessionCount('home');
        await adapter.close();

        final reopened = LocalFileStorageAdapter(file: file);
        await reopened.initialize();
        expect(await reopened.getSessionCount('home'), 1);
        await reopened.close();
      },
    );

    test('throws FormatException on corrupted JSON when resetOnCorruption is false', () async {
      final file = nextFile();
      await file.writeAsString('{corrupted_json_truncated', flush: true);

      final strictAdapter = LocalFileStorageAdapter(
        file: file,
        resetOnCorruption: false,
      );

      await expectLater(strictAdapter.initialize(), throwsFormatException);
    });

    test(
      'keeps disk footprint tiny and cached reads sub-millisecond',
      () async {
        final file = nextFile();
        final adapter = LocalFileStorageAdapter(file: file);
        await adapter.initialize();

        final now = DateTime(2026, 12, 15, 15);
        // 10 arms (14-dim each) + 50 events
        for (var i = 0; i < 10; i++) {
          await adapter.saveArmState(
            ArmModelState.initial(
              slotId: 'home_quick_actions',
              itemId: 'card_$i',
              dimension: 14,
              updatedAt: now,
            ),
          );
        }
        for (var i = 0; i < 50; i++) {
          await adapter.saveEvent(
            InteractionEvent(
              slotId: 'home_quick_actions',
              itemId: 'card_${i % 10}',
              type: InteractionType.tap,
              timestamp: now.add(Duration(seconds: i)),
              timeToTapMs: 350,
              reward: 0.85,
              contextVector: List<double>.filled(14, 0.5),
            ),
          );
        }

        // Footprint check: should be well under 100 KB
        final bytes = await adapter.fileSizeBytes();
        expect(bytes, greaterThan(0));
        expect(bytes, lessThan(100 * 1024));

        // Read latency check: 1,000 batch slot loads well under 100ms (< 0.1ms each)
        final stopwatch = Stopwatch()..start();
        for (var i = 0; i < 1000; i++) {
          final arms = await adapter.getSlotArmStates('home_quick_actions');
          expect(arms.length, 10);
        }
        stopwatch.stop();
        expect(stopwatch.elapsedMilliseconds, lessThan(100));

        await adapter.close();
      },
    );

    test('enforces maxFileSizeBytes OOM guard on initialize', () async {
      final file = nextFile();
      // Write 2 KB payload with a 1 KB cap
      await file.writeAsString('x' * 2048, flush: true);

      final safeAdapter = LocalFileStorageAdapter(
        file: file,
        maxFileSizeBytes: 1024,
        resetOnCorruption: true,
      );
      await safeAdapter.initialize();
      expect(await safeAdapter.getSessionCount('home'), 0);
      await safeAdapter.close();

      final strictAdapter = LocalFileStorageAdapter(
        file: file,
        maxFileSizeBytes: 1024,
        resetOnCorruption: false,
      );
      await expectLater(strictAdapter.initialize(), throwsFormatException);
    });

    test(
      'supports optional encrypt/decrypt hooks for Encryption-at-Rest',
      () async {
        final file = nextFile();
        String fakeEncrypt(String plain) => base64Encode(utf8.encode(plain));
        String fakeDecrypt(String cipher) => utf8.decode(base64Decode(cipher));

        expect(
          () => LocalFileStorageAdapter(file: file, encrypt: fakeEncrypt),
          throwsArgumentError,
        );

        final writer = LocalFileStorageAdapter(
          file: file,
          encrypt: fakeEncrypt,
          decrypt: fakeDecrypt,
        );
        await writer.initialize();
        await writer.incrementSessionCount('wallet_slot');
        await writer.close();

        // Raw file on disk must not contain plaintext JSON keys
        final rawDisk = await file.readAsString();
        expect(rawDisk.contains('wallet_slot'), isFalse);

        final reader = LocalFileStorageAdapter(
          file: file,
          encrypt: fakeEncrypt,
          decrypt: fakeDecrypt,
        );
        await reader.initialize();
        expect(await reader.getSessionCount('wallet_slot'), 1);
        await reader.close();
      },
    );
  });
}
