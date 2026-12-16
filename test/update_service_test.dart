import 'package:flutter_test/flutter_test.dart';
import 'package:notflix_drive/services/update_service.dart';

void main() {
  test('compares dotted versions numerically', () {
    expect(UpdateService.compareVersions('3.3', '3.3.0'), 0);
    expect(UpdateService.compareVersions('3.3.1', '3.3.0'), greaterThan(0));
    expect(UpdateService.compareVersions('3.2.9', '3.3'), lessThan(0));
    expect(UpdateService.compareVersions('4.0', '3.9.9'), greaterThan(0));
    expect(UpdateService.compareVersions('10.0', '9.9'), greaterThan(0));
  });
}
