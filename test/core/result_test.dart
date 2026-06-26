import 'package:disponere/core/result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Result', () {
    test('Ok trägt den Wert und meldet isOk', () {
      const Result<int> r = Ok(42);
      expect(r.isOk, isTrue);
      expect(r.isErr, isFalse);
      expect(r.value, 42);
    });

    test('Err trägt den Fehler und meldet isErr', () {
      final err = StateError('boom');
      final Result<int> r = Err(err);
      expect(r.isErr, isTrue);
      expect(r.isOk, isFalse);
      expect(r.error, same(err));
    });

    test('fold ruft den passenden Zweig', () {
      const Result<int> ok = Ok(7);
      final Result<int> err = Err(Exception('x'));
      expect(ok.fold((v) => 'ok:$v', (e) => 'err'), 'ok:7');
      expect(err.fold((v) => 'ok', (e) => 'err'), 'err');
    });
  });
}
