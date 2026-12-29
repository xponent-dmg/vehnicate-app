import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/Widgets/car_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every avatar has its own id and a picture in the app', () async {
    expect({for (final o in carAvatarOptions) o.id}, hasLength(13));
    for (final o in carAvatarOptions) {
      final picture = await rootBundle.load(o.asset);
      expect(picture.lengthInBytes, greaterThan(1000), reason: o.label);
    }
  });
}
