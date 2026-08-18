import 'package:bili_lite/src/settings.dart';
import 'package:bili_lite/src/sponsor_block.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('older settings retain defaults for newly added sponsor categories', () {
    final settings = AppSettings.fromJson({
      'categoryBehaviors': {'sponsor': 'mute'},
    });

    expect(settings.categoryBehaviors['sponsor'], CategoryBehavior.mute);
    expect(settings.categoryBehaviors['intro'], CategoryBehavior.manualSkip);
    expect(
      settings.categoryBehaviors.length,
      SponsorBlockService.allCategories.length,
    );
  });
}
