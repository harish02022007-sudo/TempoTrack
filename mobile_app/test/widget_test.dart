import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tempotrack_mobile/main.dart';

void main() {
  testWidgets('Welcome screen renders TempoTrack branding', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const TempoTrackApp());
    // Wait for the 2.2s animated splash screen + transition to complete.
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('TempoTrack'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });
}
