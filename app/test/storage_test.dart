import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/store/storage.dart';

/// The IndexedDB plumbing itself only runs in a browser, but the decision it
/// hangs on — what to return and whether to migrate the old localStorage doc —
/// is pure, so it's tested here on the VM.
void main() {
  group('resolveWebDoc (localStorage -> IndexedDB migration)', () {
    test('prefers the new store when it already has a doc', () {
      final r = resolveWebDoc('{"books":[1]}', '{"books":[2]}');
      expect(r.doc, '{"books":[1]}');
      expect(r.migrateLegacy, isFalse,
          reason: 'never clobber the new store with the legacy copy');
    });

    test('carries the legacy doc forward when the new store is empty', () {
      final r = resolveWebDoc(null, '{"books":[2]}');
      expect(r.doc, '{"books":[2]}');
      expect(r.migrateLegacy, isTrue);
    });

    test('returns null and migrates nothing on a fresh install', () {
      final r = resolveWebDoc(null, null);
      expect(r.doc, isNull);
      expect(r.migrateLegacy, isFalse);
    });

    test('the new store wins even with no legacy doc present', () {
      final r = resolveWebDoc('{"books":[]}', null);
      expect(r.doc, '{"books":[]}');
      expect(r.migrateLegacy, isFalse);
    });

    test('does not re-migrate once the doc lives in the new store', () {
      // Second load: IndexedDB now holds the doc, localStorage still has its
      // backup copy. We must read the new store and leave the backup untouched.
      final r = resolveWebDoc('{"migrated":true}', '{"migrated":true}');
      expect(r.doc, '{"migrated":true}');
      expect(r.migrateLegacy, isFalse);
    });
  });
}
