import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:osc_magician/app_state.dart';
import 'package:osc_magician/main.dart';
import 'package:osc_magician/models.dart';
import 'package:osc_magician/osc_service.dart';
import 'package:osc_magician/widgets/control_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final orientation in PageOrientation.values) {
    testWidgets('resize handle snaps and clamps in $orientation', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = orientation == PageOrientation.portrait
          ? const Size(400, 800)
          : const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = AppState(OscService())..editMode = true;
      final page = state.currentPage..orientation = orientation;
      final control = OscControl(
        id: 'resize',
        type: ControlType.hSlider,
        gridX: 1,
        gridY: 1,
        gridW: 3,
        gridH: 2,
      );
      page.controls.add(control);
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      await tester.pumpAndSettle();

      final original = tester.getSize(find.byType(ControlWidget));
      final cellW = original.width / control.gridW;
      final cellH = original.height / control.gridH;
      final handle = find.byTooltip('Resize control');
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(Offset(cellW * 1.1, cellH * 1.1));
      await tester.pump();
      expect((control.gridW, control.gridH), (4, 3));
      await gesture.moveBy(Offset(cellW * 20, cellH * 20));
      await tester.pump();
      expect(
        (control.gridW, control.gridH),
        (page.gridCols - control.gridX, page.gridRows - control.gridY),
      );
      expect((control.gridX, control.gridY), (1, 1));
      await gesture.up();
      await tester.pumpAndSettle();

      await tester.drag(handle, Offset(-cellW * 30, -cellH * 30));
      await tester.pumpAndSettle();
      expect((control.gridW, control.gridH), (1, 1));
      expect((control.gridX, control.gridY), (1, 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString('project')!) as Map;
      final savedControl =
          ((saved['pages'] as List).first as Map)['controls'] as List;
      expect((savedControl.first as Map)['gridW'], 1);
      expect((savedControl.first as Map)['gridH'], 1);

      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(find.text('OSC address'), findsNothing);
      await tester.drag(handle, Offset(cellW * 2, cellH * 2));
      await tester.pumpAndSettle();
      expect((control.gridW, control.gridH), (3, 3));

      final rect = tester.getRect(find.byType(ControlWidget));
      final move = await tester.startGesture(
        Offset(rect.left + 5, rect.center.dy),
      );
      await move.moveBy(Offset(cellW, 0));
      await move.moveBy(Offset(cellW, 0));
      await move.up();
      await tester.pumpAndSettle();
      expect(control.gridX, greaterThan(1));

      await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
      await tester.pumpAndSettle();
      expect(find.text('OSC address'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      state.toggleEditMode();
      await tester.pumpAndSettle();
      expect(handle, findsNothing);
    });
  }

  for (final keyboardHeight in [190.0, 300.0]) {
    testWidgets(
      'edits a control with a $keyboardHeight px landscape keyboard',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(800, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);

        final control = OscControl(
          id: 'test',
          type: ControlType.hSlider,
          name: 'Fader',
        );
        final state = AppState(OscService())..editMode = true;
        state.currentPage.orientation = PageOrientation.landscape;
        state.currentPage.controls.add(control);
        addTearDown(state.dispose);

        await tester.pumpWidget(OscMagicianApp(state: state));
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
        await tester.pumpAndSettle();

        final name = find.widgetWithText(TextField, 'Name (shown on screen)');
        await tester.tap(name);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(name).bottom,
          lessThanOrEqualTo(400 - keyboardHeight),
        );
        await tester.enterText(name, 'Updated fader');
        await tester.pumpAndSettle();

        final address = find.widgetWithText(TextField, 'OSC address');
        await tester.ensureVisible(address);
        await tester.pumpAndSettle();
        await tester.tap(address);
        await tester.enterText(address, '/updated');
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Save'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(control.name, 'Updated fader');
        expect(control.address, '/updated');
      },
    );
  }

  testWidgets('add control sheet scrolls in landscape', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = AppState(OscService())..editMode = true;
    state.currentPage.orientation = PageOrientation.landscape;
    addTearDown(state.dispose);

    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add control'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final last = find.text(ControlType.values.last.label);
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(state.currentPage.controls.single.type, ControlType.values.last);
  });

  for (final (left, right) in [(0.0, 80.0), (80.0, 0.0)]) {
    testWidgets('delete control avoids landscape system insets $left/$right', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: 32, left: left, right: right);
      tester.view.viewPadding = FakeViewPadding(
        top: 32,
        left: left,
        right: right,
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      final state = AppState(OscService())..editMode = true;
      state.currentPage.orientation = PageOrientation.landscape;
      state.currentPage.controls.add(
        OscControl(id: 'test', type: ControlType.hSlider, name: 'Fader'),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
      await tester.pumpAndSettle();

      final delete = find.byTooltip('Delete control');
      final rect = tester.getRect(delete);
      expect(rect.top, greaterThanOrEqualTo(32));
      expect(rect.left, greaterThanOrEqualTo(left));
      expect(rect.right, lessThanOrEqualTo(800 - right));
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(state.currentPage.controls, isEmpty);
      expect(delete, findsNothing);
    });
  }

  testWidgets(
    'page orientation button beside add control switches current page',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(OscService())..editMode = true;
      state.pages.add(OscPage(name: 'Page 2'));
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      await tester.pumpAndSettle();

      final add = find.byTooltip('Add control');
      final rotate = find.byTooltip('Switch page to landscape');
      expect(
        tester.getTopLeft(rotate).dx,
        greaterThan(tester.getTopLeft(add).dx),
      );
      await tester.tap(rotate);
      await tester.pumpAndSettle();
      expect(state.pages.first.orientation, PageOrientation.landscape);
      expect(state.pages.last.orientation, PageOrientation.portrait);

      await tester.tap(find.byTooltip('Switch page to portrait'));
      await tester.pumpAndSettle();
      expect(state.pages.first.orientation, PageOrientation.portrait);

      await tester.tap(find.byTooltip('Page options'));
      await tester.pumpAndSettle();
      expect(find.text('Switch to landscape'), findsNothing);
      expect(find.text('Rename page'), findsOneWidget);
    },
  );

  testWidgets(
    'landscape editing starts in landscape and can be previewed upright',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final requested = <List<dynamic>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            requested.add(call.arguments as List<dynamic>);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final state = AppState(OscService());
      state.currentPage.orientation = PageOrientation.landscape;
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      state.toggleEditMode();
      await tester.pumpAndSettle();
      expect(requested.last, [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(state.settings.editInPortrait, isFalse);

      await tester.tap(find.byTooltip('Edit in portrait'));
      await tester.pumpAndSettle();
      expect(requested.last.first, 'DeviceOrientation.portraitUp');
      expect(state.settings.editInPortrait, isTrue);
      expect(find.byTooltip('Edit in landscape'), findsOneWidget);
    },
  );

  for (final (pageOrientation, portraitPreview, closeAction) in [
    (PageOrientation.landscape, false, 'Save'),
    (PageOrientation.landscape, true, 'back'),
    (PageOrientation.portrait, false, 'Delete control'),
  ]) {
    testWidgets('control settings follow rotation and restore $pageOrientation '
        'preview=$portraitPreview after $closeAction', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final requested = <List<dynamic>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            requested.add(call.arguments as List<dynamic>);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final state = AppState(OscService());
      state.currentPage.orientation = pageOrientation;
      state.currentPage.controls.add(
        OscControl(id: 'test', type: ControlType.hSlider, name: 'Fader'),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      state.toggleEditMode();
      if (portraitPreview) state.toggleEditInPortrait();
      await tester.pumpAndSettle();

      await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
      await tester.pumpAndSettle();
      expect(requested.last, isEmpty);

      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      expect(find.text('OSC address'), findsOneWidget);
      expect(tester.takeException(), isNull);

      if (closeAction == 'back') {
        await tester.binding.handlePopRoute();
      } else {
        final close = closeAction == 'Save'
            ? find.text('Save')
            : find.byTooltip(closeAction);
        await tester.ensureVisible(close);
        await tester.tap(close);
      }
      await tester.pumpAndSettle();
      expect(
        requested.last,
        pageOrientation == PageOrientation.landscape && !portraitPreview
            ? [
                'DeviceOrientation.landscapeLeft',
                'DeviceOrientation.landscapeRight',
              ]
            : [
                'DeviceOrientation.portraitUp',
                'DeviceOrientation.portraitDown',
              ],
      );
    });
  }

  testWidgets('settings open from the overflow menu', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService());
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
  });

  for (final screenSize in [const Size(400, 800), const Size(800, 400)]) {
    testWidgets('web editor dialog blocks device editing on $screenSize', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState(OscService());
      addTearDown(state.dispose);
      await tester.pumpWidget(OscMagicianApp(state: state));
      final editButton = tester.getCenter(find.byTooltip('Edit'));
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Web editor'));
        await tester.pump();
        for (var i = 0; i < 100 && state.webEditor == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(
        state.webEditor,
        isNotNull,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      expect(find.textContaining('Access code:'), findsOneWidget);
      expect(
        tester.getCenter(find.byType(AlertDialog)).dx,
        screenSize.width / 2,
      );
      expect(
        tester.getCenter(find.byType(AlertDialog)).dy,
        screenSize.height / 2,
      );
      await tester.tapAt(editButton);
      await tester.pumpAndSettle();
      expect(state.editMode, isFalse);
      expect(find.textContaining('Access code:'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.textContaining('Access code:'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Stop web editor?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.webEditor, isNotNull);
      await tester.tap(find.byTooltip('Close web editor'));
      await tester.pumpAndSettle();
      expect(find.text('Stop web editor?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.webEditor, isNotNull);
      await tester.tap(find.byTooltip('Close web editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(state.webEditor, isNull);
      expect(find.byTooltip('Close web editor'), findsNothing);
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(state.editMode, isTrue);
    });
  }

  testWidgets('portrait edit preview matches landscape play with bars', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = AppState(OscService());
    state.currentPage.orientation = PageOrientation.landscape;
    state.currentPage.controls.add(
      OscControl(
        id: 'full',
        type: ControlType.shape,
        gridW: state.currentPage.gridCols,
        gridH: state.currentPage.gridRows,
      ),
    );
    addTearDown(state.dispose);

    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    final play = tester.getSize(find.byType(ControlWidget));
    expect(
      state.webEditorLandscapeAspectRatio,
      closeTo(play.width / play.height, 0.01),
    );

    state.toggleEditMode();
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    final edit = tester.getSize(find.byType(ControlWidget));

    expect(edit.width, 400);
    expect(edit.width / edit.height, closeTo(play.width / play.height, 0.01));
    expect(
      state.webEditorLandscapeAspectRatio,
      closeTo(edit.width / edit.height, 0.01),
    );
  });

  testWidgets('a shape stays behind the controls it groups', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..editMode = true;
    addTearDown(state.dispose);
    state.addControl(ControlType.hSlider);
    state.addControl(ControlType.shape);
    final shape = state.currentPage.controls.last;
    // Shapes may overlap other controls instead of being pushed aside.
    expect((shape.gridX, shape.gridY), (0, 0));

    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byType(ControlWidget).last) + const Offset(0, 8),
    );
    await tester.pumpAndSettle();
    expect(find.text(ControlType.hSlider.label), findsWidgets);
    expect(find.text('OSC address'), findsOneWidget);
  });

  testWidgets('shape editor saves separate border, fill and opacity', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..editMode = true;
    final shape = OscControl(id: 'shape', type: ControlType.shape);
    state.currentPage.controls.add(shape);
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();

    final border = find.byTooltip('Border color: Red');
    await tester.ensureVisible(border);
    await tester.tap(border);
    final fill = find.byTooltip('Fill color: Blue');
    await tester.ensureVisible(fill);
    await tester.tap(fill);
    final opacity = find.byType(Slider);
    await tester.ensureVisible(opacity);
    await tester.tapAt(tester.getCenter(opacity));
    await tester.pumpAndSettle();
    expect(find.text('Fill opacity: 50%'), findsOneWidget);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(shape.color, Colors.red);
    expect(shape.fillColor, Colors.blue);
    expect(shape.fillOpacity, 0.5);
    final restored = OscControl.fromJson(shape.toJson());
    expect(restored.color.toARGB32(), Colors.red.toARGB32());
    expect(restored.fillColor!.toARGB32(), Colors.blue.toARGB32());
    expect(restored.fillOpacity, 0.5);
    final stored = jsonDecode(
      (await SharedPreferences.getInstance()).getString('project')!,
    ) as Map<String, dynamic>;
    final savedShape =
        ((stored['pages'] as List).first as Map)['controls'] as List;
    final persisted = OscControl.fromJson(
      Map<String, dynamic>.from(savedShape.first as Map),
    );
    expect(persisted.fillColor!.toARGB32(), Colors.blue.toARGB32());
    expect(persisted.fillOpacity, 0.5);

    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();
    final cancelFill = find.byTooltip('Fill color: Green');
    await tester.ensureVisible(cancelFill);
    await tester.tap(cancelFill);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shape.fillColor, Colors.blue);

    state.currentPage.controls[0] = restored;
    state.updateControl(restored);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();
    final selectedFill = find.byTooltip('Fill color: Blue');
    await tester.ensureVisible(selectedFill);
    final swatch = tester.widget<Container>(
      find.descendant(of: selectedFill, matching: find.byType(Container)),
    );
    expect(
      ((swatch.decoration! as BoxDecoration).border! as Border).top.color,
      Colors.white,
    );
    final slider = find.byType(Slider);
    await tester.ensureVisible(slider);
    await tester.tapAt(tester.getTopLeft(slider) + const Offset(24, 24));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(restored.fillOpacity, 0);
  });

  testWidgets('filled shapes remain behind interactive controls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService());
    final button = OscControl(id: 'button', type: ControlType.toggleButton);
    final shape = OscControl(
      id: 'shape',
      type: ControlType.shape,
      color: Colors.red,
      fillColor: Colors.blue,
      fillOpacity: 1,
      gridW: 2,
      gridH: 2,
    );
    state.currentPage.controls.addAll([button, shape]);
    addTearDown(state.dispose);
    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();

    final widgets = tester.widgetList<ControlWidget>(
      find.byType(ControlWidget),
    );
    expect(widgets.map((widget) => widget.control.id), ['shape', 'button']);
    final shapeWidget = find.byWidgetPredicate(
      (widget) => widget is ControlWidget && widget.control.id == 'shape',
    );
    final container = tester.widget<Container>(
      find.descendant(of: shapeWidget, matching: find.byType(Container)).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color!.toARGB32(), Colors.blue.toARGB32());
    expect((decoration.border! as Border).top.color, Colors.red);

    final buttonWidget = find.byWidgetPredicate(
      (widget) => widget is ControlWidget && widget.control.id == 'button',
    );
    await tester.tapAt(tester.getCenter(buttonWidget));
    await tester.pumpAndSettle();
    expect(button.isOn, isTrue);
  });

  test(
    'legacy shape fill follows its border and invalid opacity is rejected',
    () {
      final old = OscControl.fromJson({
        'id': 'shape',
        'type': 'shape',
        'color': Colors.red.toARGB32(),
      });
      expect(old.fillColor, isNull);
      expect(old.fillOpacity, 0.06);
      expect(
        () => OscControl.fromJson({
          'id': 'shape',
          'type': 'shape',
          'fillOpacity': 1.1,
        }),
        throwsFormatException,
      );
    },
  );

  testWidgets('long press selects a fully covered shape for editing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..editMode = true;
    addTearDown(state.dispose);
    final shape = OscControl(
      id: 'shape',
      type: ControlType.shape,
      name: 'Group',
      gridW: 4,
      gridH: 2,
    );
    state.currentPage.controls.addAll([
      shape,
      OscControl(
        id: 'shape2',
        type: ControlType.shape,
        name: 'Other group',
        gridW: 4,
        gridH: 2,
      ),
      OscControl(
        id: 'slider',
        type: ControlType.hSlider,
        name: 'Fader',
        gridW: 4,
        gridH: 2,
      ),
    ]);

    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    final slider = find.byWidgetPredicate(
      (widget) => widget is ControlWidget && widget.control.id == 'slider',
    );
    await tester.longPressAt(tester.getCenter(slider));
    await tester.pumpAndSettle();
    expect(find.text('Select control to edit'), findsOneWidget);
    expect(find.text('Other group'), findsWidgets);
    await tester.tap(find.widgetWithText(ListTile, 'Group'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Name (shown on screen)'),
      'Updated group',
    );
    final col = find.ancestor(of: find.text('Col'), matching: find.byType(Row));
    final add = find.descendant(
      of: col.first,
      matching: find.byIcon(Icons.add_circle_outline),
    );
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(shape.name, 'Updated group');
    expect(shape.gridX, 1);

    await tester.tapAt(tester.getCenter(slider) + const Offset(0, 8));
    await tester.pumpAndSettle();
    expect(find.text('OSC address'), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Name (shown on screen)'),
      findsOneWidget,
    );
  });

  testWidgets('label editor hides OSC fields', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..editMode = true;
    addTearDown(state.dispose);
    state.addControl(ControlType.text);

    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Text'), findsOneWidget);
    expect(find.text('OSC address'), findsNothing);
    expect(find.text('Min value'), findsNothing);
  });

  testWidgets('label editor enables OSC and saves multiline text', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService())..editMode = true;
    addTearDown(state.dispose);
    state.addControl(ControlType.text);
    final control = state.currentPage.controls.single;

    await tester.pumpWidget(OscMagicianApp(state: state));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Text'),
      'First line\nSecond line',
    );
    await tester.tap(find.text('Update text from OSC'));
    await tester.pumpAndSettle();
    final address = find.widgetWithText(TextField, 'OSC address (received)');
    await tester.ensureVisible(address);
    await tester.enterText(address, 'status');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(control.name, 'First line\nSecond line');
    expect(control.address, '/status');
    expect(control.receiveOscText, isTrue);
    expect(find.text('First line\nSecond line'), findsOneWidget);
    final restored = OscControl.fromJson(control.toJson());
    expect(restored.receiveOscText, isTrue);
    expect(restored.address, '/status');
    expect(restored.name, 'First line\nSecond line');
    final oldJson = control.toJson()..remove('receiveOscText');
    expect(OscControl.fromJson(oldJson).receiveOscText, isFalse);

    await tester.tapAt(tester.getCenter(find.byType(ControlWidget)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update text from OSC'));
    await tester.pumpAndSettle();
    expect(find.text('OSC address (received)'), findsNothing);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(control.receiveOscText, isFalse);
    expect(control.address, '/status');
  });

  testWidgets('label wraps within its grid width', (tester) async {
    final control = OscControl(
      id: 'label',
      type: ControlType.text,
      name: 'one two three four five six',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: ControlWidget(
              control: control,
              enabled: true,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text(control.name),
    );
    expect(
      paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: control.name.length),
          )
          .length,
      greaterThan(1),
    );
    expect(tester.takeException(), isNull);
  });

  for (final type in ControlType.values) {
    testWidgets('${type.label} renders at small and large sizes', (
      tester,
    ) async {
      final control = OscControl(
        id: 'test',
        type: type,
        name: 'Name',
        value: 0.7,
      );
      for (final size in [const Size(40, 20), const Size(200, 300)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox.fromSize(
                size: size,
                child: ControlWidget(
                  control: control,
                  enabled: true,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('a named control fits in a short grid cell', (tester) async {
    final control = OscControl(
      id: 'test',
      type: ControlType.hSlider,
      name: 'Fader',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 100,
            height: 20,
            child: ControlWidget(
              control: control,
              enabled: false,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a named slider fills the cell height as it grows', (
    tester,
  ) async {
    final control = OscControl(
      id: 'test',
      type: ControlType.vSlider,
      name: 'Fader',
    );
    for (final height in [100.0, 300.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 100,
              height: height,
              child: ControlWidget(
                control: control,
                enabled: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      final slider = find.descendant(
        of: find.byType(ControlWidget),
        matching: find.byType(CustomPaint),
      );
      // Only the border, padding and label should take space from the slider.
      expect(tester.getSize(slider.last).height, greaterThan(height - 30));
    }
  });
}
