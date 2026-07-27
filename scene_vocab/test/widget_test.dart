import 'package:flutter_test/flutter_test.dart';
import 'package:scene_vocab/main.dart';

void main() {
  testWidgets('App launches', (WidgetTester tester) async {
    await tester.pumpWidget(const SceneVocabApp());
    expect(find.text('场景记词'), findsOneWidget);
  });
}
