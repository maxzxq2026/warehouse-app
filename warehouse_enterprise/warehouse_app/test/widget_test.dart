import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_app/app.dart';

void main() {
  testWidgets('App renders home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const WarehouseApp());
    expect(find.text('首页'), findsOneWidget);
  });
}
