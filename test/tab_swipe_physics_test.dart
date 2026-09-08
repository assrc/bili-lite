import 'package:bili_lite/src/tab_swipe_physics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a short deliberate swipe switches detail tabs', (tester) async {
    final controller = PageController();
    var currentPage = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 800,
          height: 600,
          child: PageView(
            controller: controller,
            pageSnapping: false,
            physics: ComfortableTabPagePhysics(currentPage: () => currentPage),
            onPageChanged: (page) => currentPage = page,
            children: const [Text('详情内容'), Text('评论内容')],
          ),
        ),
      ),
    );

    await tester.drag(find.byType(PageView), const Offset(-170, 0));
    await tester.pumpAndSettle();

    expect(controller.page, 1);
    expect(find.text('评论内容'), findsOneWidget);
  });
}
