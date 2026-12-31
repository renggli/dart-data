import 'package:checks/checks.dart';
import 'package:data/src/shared/types.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('typeOf and isGeneralType', () {
    test('captures nullable and non-nullable Type literals', () {
      check(typeOf<int>()).equals(int);
      check(typeOf<Object?>()).not(.it()..equals(Object));
    });

    test('distinguishes general top types from concrete types', () {
      check(isGeneralType<Object>()).isTrue;
      check(isGeneralType<Object?>()).isTrue;
      check(isGeneralType<dynamic>()).isTrue;
      check(isGeneralType<int>()).isFalse;
      check(isGeneralType<int?>()).isFalse;
      check(isGeneralType<String>()).isFalse;
    });
  });
}
