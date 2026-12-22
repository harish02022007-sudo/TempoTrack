import 'package:flutter_test/flutter_test.dart';
import 'package:tempotrack_mobile/main.dart';

void main() {
  testWidgets('Welcome screen renders TempoTrack branding', (tester) async {
    await tester.pumpWidget(const TempoTrackApp());
    expect(find.text('TempoTrack'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });
}
