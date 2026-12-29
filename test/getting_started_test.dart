import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:osc_magician/app_state.dart';
import 'package:osc_magician/main.dart';
import 'package:osc_magician/models.dart';
import 'package:osc_magician/osc_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('tutorial guides real actions and can be reopened', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..showWelcomeTutorial = true;
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('Getting started (1/4)'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(find.text('Server IP address'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Getting started (2/4)'), findsOneWidget);
    expect(find.text('Exit OSC Magician?'), findsNothing);

    await tester.tap(find.text('Enter edit mode'));
    await tester.pumpAndSettle();
    expect(state.editMode, isTrue);
    await tester.tap(find.text('Add control'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horizontal slider'));
    await tester.pumpAndSettle();
    expect(state.currentPage.controls.single.type, ControlType.hSlider);
    expect(find.text('Getting started (4/4)'), findsOneWidget);
    await tester.tap(find.text('Edit control'));
    await tester.pumpAndSettle();
    expect(find.text('OSC address'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play surface'));
    await tester.pumpAndSettle();
    expect(state.editMode, isFalse);
    expect(find.text('Getting started (4/4)'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('welcomeTutorialDismissed'), isTrue);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help & tutorial'));
    await tester.pumpAndSettle();
    expect(find.text('Getting started (1/4)'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
  });

  testWidgets('root back asks before exit; nested back does not', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
    final state = AppState(OscService());
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Do you want to exit the app?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call.method == 'SystemNavigator.pop'),
      isEmpty,
    );
    expect(find.text('Page 1'), findsWidgets);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call.method == 'SystemNavigator.pop'),
      hasLength(1),
    );
  });

  testWidgets('tutorial fits a landscape device', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(OscService())..showWelcomeTutorial = true;
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enter edit mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add control'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horizontal slider'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Getting started (4/4)'), findsOneWidget);
  });

  test(
    'welcome is only offered to new installations and dismissal persists',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final first = AppState(OscService());
      await first.init();
      expect(first.showWelcomeTutorial, isTrue);
      await first.dismissWelcomeTutorial();
      first.dispose();

      final returning = AppState(OscService());
      await returning.init();
      expect(returning.showWelcomeTutorial, isFalse);
      returning.dispose();

      SharedPreferences.setMockInitialValues({
        'project': '{"settings":{},"pages":[]}',
      });
      final existing = AppState(OscService());
      await existing.init();
      expect(existing.showWelcomeTutorial, isFalse);
      existing.dispose();
    },
  );
}
