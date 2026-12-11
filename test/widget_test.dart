
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_track/main.dart';

void main() {
  testWidgets('PocketTrack app loads', (WidgetTester tester) async {
    await tester.pumpWidget(const PocketTrack());
    await tester.pumpAndSettle();

    expect(find.text('PocketTrack 💰'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
