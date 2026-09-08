import 'package:bili_lite/src/settings.dart';
import 'package:bili_lite/src/sponsor_block.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persisted settings hydrate the already-painted app in one update', () {
    final live = AppSettings();
    final persisted = AppSettings.fromJson({
      'themeMode': 'light',
      'hideAds': false,
      'minCommentLevel': 3,
      'maxVideoAgeDays': 14,
    });
    var updates = 0;
    live.addListener(() => updates++);

    live.replaceWith(persisted);

    expect(live.themeMode.name, 'light');
    expect(live.hideAds, isFalse);
    expect(live.minCommentLevel, 3);
    expect(live.maxVideoAgeDays, 14);
    expect(updates, 1);
  });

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
