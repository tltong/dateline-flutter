import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/backend_check.dart';
import 'package:sevenfortwo/main.dart';

class FakeCheck implements BackendCheck {
  FakeCheck({this.fail = false});
  final bool fail;
  int calls = 0;

  @override
  Future<BackendResult> run(String email, String password) async {
    calls++;
    if (fail) throw StateError('simulated failure');
    return const BackendResult(registered: true, complete: true, displayName: 'Test profile', balance: 7);
  }
}

void main() {
  test('parse actual profile and wallet response shapes', () {
    final result = BackendResult.fromResponses(
      {'registered': true, 'complete': true, 'draft': {'displayName': 'Test'}},
      {'balance': 7},
    );
    expect(result.balance, 7);
    expect(result.displayName, 'Test');
    expect(result.complete, true);
    expect(() => BackendResult.fromResponses({}, {'balance': 7}), throwsFormatException);
    expect(() => BackendResult.fromResponses(
      {'registered': true, 'complete': true}, {'balance': -1}), throwsFormatException);
  });

  testWidgets('requires credentials and displays read-only results', (tester) async {
    final check = FakeCheck();
    await tester.pumpWidget(MyApp(check: check));
    await tester.tap(find.text('Check backend'));
    await tester.pumpAndSettle();
    expect(check.calls, 0);
    await tester.enterText(find.byType(TextFormField).at(0), 'test@example.invalid');
    await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
    await tester.tap(find.text('Check backend'));
    await tester.pumpAndSettle();
    expect(check.calls, 1);
    expect(find.text('Backend connection successful'), findsOneWidget);
    expect(find.text('Token balance: 7'), findsOneWidget);
    expect(find.text('test-password'), findsNothing);
    await tester.tap(find.text('Clear results'));
    await tester.pumpAndSettle();
    expect(find.text('Token balance: 7'), findsNothing);
  });

  testWidgets('failed checks show an error, not a success result', (tester) async {
    await tester.pumpWidget(MyApp(check: FakeCheck(fail: true)));
    await tester.enterText(find.byType(TextFormField).at(0), 'test@example.invalid');
    await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
    await tester.tap(find.text('Check backend'));
    await tester.pumpAndSettle();
    expect(find.text('Could not complete the check. Try again.'), findsOneWidget);
    expect(find.text('Backend connection successful'), findsNothing);
  });
}
