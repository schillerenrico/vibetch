import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibetch/services/first_start.dart';

void main() {
  test('Einführung nur beim allerersten Start', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await isFirstStart(), isTrue);
    expect(await isFirstStart(), isFalse);
  });
}
