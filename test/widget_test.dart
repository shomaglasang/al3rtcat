import 'package:flutter_test/flutter_test.dart';
import 'package:alertcat/main.dart';

void main() {
  testWidgets('AlertCat home screen renders', (tester) async {
    await tester.pumpWidget(const AlertCatApp());
    expect(find.text('Al3rtCat'), findsOneWidget);
    expect(find.text('- overlaynetworks -'), findsOneWidget);
    expect(find.text('IoT Telemetry & Device Management Platform'), findsOneWidget);
  });
}
