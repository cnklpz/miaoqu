import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/updater.dart';

void main() {
  test('compareVersions', () {
    expect(compareVersions('1.0.1', '1.0.0'), greaterThan(0));
    expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
    expect(compareVersions('1.1', '1.0.9'), greaterThan(0));
    expect(compareVersions('1.0.0', '1.0.0+5'), 0);
    expect(compareVersions('0.9.9', '1.0.0'), lessThan(0));
    expect(compareVersions('2.0.0-beta', '1.9.9'), greaterThan(0));
  });
}
