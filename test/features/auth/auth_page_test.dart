import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/auth/auth_module.dart';
import 'package:sevenfortwo/features/auth/presentation/sign_in_intro.dart';

class _FakeAuth implements AuthService {
  String? operation;
  String? email;
  String? password;
  Object? error;
  Completer<void>? pending;
  int calls = 0;

  @override
  AuthSession? get currentSession => null;
  @override
  Stream<AuthSession?> get sessionChanges => const Stream.empty();

  Future<void> _call(String name, [String? email, String? password]) async {
    operation = name;
    this.email = email;
    this.password = password;
    calls++;
    if (pending != null) await pending!.future;
    if (error != null) throw error!;
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _call('signIn', email, password);
  @override
  Future<void> registerWithEmail(String email, String password) =>
      _call('register', email, password);
  @override
  Future<void> resetPassword(String email) => _call('reset', email);
  @override
  Future<void> signInWithGoogle() => _call('google');
  @override
  Future<void> signOut() => _call('signOut');
}

const emailKey = Key('auth-email');
const passwordKey = Key('auth-password');
const submitKey = Key('auth-submit');
const registerModeKey = Key('auth-mode-register');
const resetKey = Key('auth-forgot-password');
const backKey = Key('auth-back-to-sign-in');
const googleKey = Key('auth-google');

Future<void> tapVisible(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> showPage(WidgetTester tester, AuthService auth, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: AuthPage(auth: auth)));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(1024, 768),
  ]) {
    testWidgets('web-aligned public introduction on $size', (tester) async {
      final auth = _FakeAuth();
      await showPage(tester, auth, size);
      final photo = tester.widget<Image>(
        find.byKey(const Key('auth-hero-photo')),
      );
      expect((photo.image as AssetImage).assetName, SignInIntro.heroAsset);
      final banner = tester.widget<Image>(
        find.byKey(const Key('auth-signup-promotion')),
      );
      expect(
        (banner.image as AssetImage).assetName,
        size.width >= 760 ? SignInIntro.wideBanner : SignInIntro.mobileBanner,
      );
      expect(banner.semanticLabel, SignInIntro.bannerDescription);
      expect(find.byKey(const Key('auth-intro-video')), findsOneWidget);
      expect(find.text('See how Dateline works'), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      await tester.ensureVisible(find.byKey(emailKey));
      expect(tester.takeException(), isNull);
      expect(auth.calls, 0);
    });
  }
  test('intro media uses the exact hosted orientation-specific public assets', () {
    expect(
      SignInIntro.videoSource(const Size(390, 844)).toString(),
      'https://dateline-bb0ff.web.app/assets/videos/dateline-intro-portrait.mp4',
    );
    expect(
      SignInIntro.videoSource(const Size(1024, 768)).toString(),
      'https://dateline-bb0ff.web.app/assets/videos/dateline-intro-landscape.mp4',
    );
  });

  testWidgets('email validation, password visibility and sign-in', (
    tester,
  ) async {
    final auth = _FakeAuth();
    await showPage(tester, auth, const Size(390, 844));
    await tapVisible(tester, submitKey);
    expect(auth.calls, 0);
    expect(find.text('Enter your email address.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(emailKey));
    await tester.enterText(find.byKey(emailKey), '  test@example.invalid ');
    await tester.ensureVisible(find.byKey(passwordKey));
    await tester.enterText(find.byKey(passwordKey), ' abc123 ');
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(passwordKey),
              matching: find.byType(EditableText),
            ),
          )
          .obscureText,
      isTrue,
    );
    await tester.ensureVisible(find.byTooltip('Show password'));
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(passwordKey),
              matching: find.byType(EditableText),
            ),
          )
          .obscureText,
      isFalse,
    );
    await tapVisible(tester, submitKey);
    expect(auth.operation, 'signIn');
    expect(auth.email, 'test@example.invalid');
    expect(auth.password, ' abc123 ');
  });

  testWidgets('registration rejects weak input, submits valid credentials', (
    tester,
  ) async {
    final auth = _FakeAuth();
    await showPage(tester, auth, const Size(1024, 768));
    await tester.ensureVisible(find.byKey(emailKey));
    await tester.enterText(find.byKey(emailKey), 'test@example.invalid');
    await tapVisible(tester, registerModeKey);
    expect(find.text('Create your account'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(emailKey)).controller?.text,
      'test@example.invalid',
    );
    await tester.ensureVisible(find.byKey(passwordKey));
    await tester.enterText(find.byKey(passwordKey), 'abc');
    await tapVisible(tester, submitKey);
    expect(auth.calls, 0);
    expect(find.text('Use at least 6 characters.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(passwordKey));
    await tester.enterText(find.byKey(passwordKey), 'abc123');
    await tapVisible(tester, submitKey);
    expect(auth.operation, 'register');
  });

  testWidgets('reset is generic and returns to sign-in', (tester) async {
    final auth = _FakeAuth();
    await showPage(tester, auth, const Size(390, 844));
    await tester.ensureVisible(find.byKey(emailKey));
    await tester.enterText(find.byKey(emailKey), 'test@example.invalid');
    await tapVisible(tester, resetKey);
    expect(find.byKey(passwordKey), findsNothing);
    await tapVisible(tester, submitKey);
    expect(auth.operation, 'reset');
    expect(find.textContaining('If an account exists'), findsOneWidget);
    await tapVisible(tester, backKey);
    expect(find.byKey(passwordKey), findsOneWidget);
  });

  testWidgets(
    'Google sign-in uses native service; provider error is friendly',
    (tester) async {
      final auth = _FakeAuth()
        ..error = const AuthFailure(AuthFailureKind.googleNotCompleted);
      await showPage(tester, auth, const Size(320, 640));
      await tapVisible(tester, googleKey);
      expect(auth.operation, 'google');
      expect(
        find.text(
          const AuthFailure(AuthFailureKind.googleNotCompleted).message,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'disables repeated submits in-flight and sanitizes unexpected errors',
    (tester) async {
      final auth = _FakeAuth()
        ..pending = Completer<void>()
        ..error = StateError('provider details');
      await showPage(tester, auth, const Size(390, 844));
      await tester.ensureVisible(find.byKey(emailKey));
      await tester.enterText(find.byKey(emailKey), 'test@example.invalid');
      await tester.ensureVisible(find.byKey(passwordKey));
      await tester.enterText(find.byKey(passwordKey), 'abc123');
      await tester.ensureVisible(find.byKey(submitKey));
      await tester.tap(find.byKey(submitKey));
      await tester.pump();
      expect(auth.calls, 1);
      expect(
        tester.widget<FilledButton>(find.byKey(submitKey)).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byKey(googleKey)).onPressed,
        isNull,
      );
      auth.pending!.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('provider details'), findsNothing);
      expect(
        tester.widget<TextFormField>(find.byKey(passwordKey)).controller?.text,
        isEmpty,
      );
    },
  );

  testWidgets('disposal during a delayed auth result is safe', (tester) async {
    final auth = _FakeAuth()..pending = Completer<void>();
    await showPage(tester, auth, const Size(390, 844));
    await tester.ensureVisible(find.byKey(googleKey));
    await tester.tap(find.byKey(googleKey));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    auth.pending!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
