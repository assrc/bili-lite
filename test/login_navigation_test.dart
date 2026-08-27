import 'package:bili_lite/src/login_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps official Android app redirects inside Bili Lite', () {
    expect(
      decideLoginNavigation(
        'intent://login#Intent;scheme=bilibili;package=tv.danmaku.bili;end',
      ),
      LoginNavigationAction.completeLogin,
    );
    expect(
      decideLoginNavigation('biliblue://login/success'),
      LoginNavigationAction.completeLogin,
    );
  });

  test('allows web login resources and blocks unrelated schemes', () {
    expect(
      decideLoginNavigation('https://passport.bilibili.com/login'),
      LoginNavigationAction.navigate,
    );
    expect(
      decideLoginNavigation('javascript:void(0)'),
      LoginNavigationAction.block,
    );
  });
}
