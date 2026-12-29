import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'osc.dart';
import 'osc_service.dart';
import 'web_editor_server.dart';

class AppState extends ChangeNotifier {
  AppState(this._osc);

  final OscService _osc;
  StreamSubscription<OscMessage>? _oscSub;
  WebEditorServer? _webEditor;
  WebEditorServer? get webEditor => _webEditor;

  AppSettings settings = AppSettings();
  final List<OscPage> pages = [OscPage(name: 'Page 1')];
  int currentPageIndex = 0;
  bool editMode = false;
  bool _controlEditorOpen = false;
  bool get controlEditorOpen => _controlEditorOpen;
  bool hideBars = false;
  double? webEditorLandscapeAspectRatio;
  List<String> localIps = [];
  bool showWelcomeTutorial = false;

  OscPage get currentPage => pages[currentPageIndex];
  String? get oscError => _osc.lastError ?? _osc.sendError;

  Future<void> reconnectOsc() async {
    await _osc.reconnect();
    notifyListeners();
  }

  Future<void> init() async {
    await _load();
    _osc.onErrorChanged = notifyListeners;
    await _osc.bind(settings.listenPort);
    localIps = await OscService.localIpAddresses();
    _oscSub = _osc.incoming.listen(_onIncoming);
    _applyOrientation();
    notifyListeners();
  }

  Future<void> refreshLocalIps() async {
    localIps = await OscService.localIpAddresses();
    notifyListeners();
  }

  Future<void> startWebEditor() async {
    if (_webEditor != null) return;
    final server = WebEditorServer(this);
    await server.start();
    _webEditor = server;
    try {
      await refreshLocalIps();
    } catch (_) {
      _webEditor = null;
      await server.close();
      rethrow;
    }
  }

  Future<void> stopWebEditor() async {
    final server = _webEditor;
    if (server == null) return;
    await server.close();
    if (identical(_webEditor, server)) _webEditor = null;
    notifyListeners();
  }

  /// Applies a validated web-editor project and persists it.
  Future<void> applyWebProject(
    AppSettings newSettings,
    List<OscPage> newPages,
  ) async {
    final oldListenPort = settings.listenPort;
    settings = newSettings;
    pages
      ..clear()
      ..addAll(newPages);
    currentPageIndex = currentPageIndex.clamp(0, pages.length - 1);
    _applyOrientation();
    notifyListeners();
    if (oldListenPort != settings.listenPort) {
      await _osc.bind(settings.listenPort);
    }
    try {
      await _save(requireSuccess: true);
    } catch (error) {
      throw StateError(
        'Project changed on the device but could not be saved: $error',
      );
    }
    if (oldListenPort != settings.listenPort && _osc.lastError != null) {
      throw StateError('Project saved, but ${_osc.lastError!}');
    }
  }

  void _onIncoming(OscMessage msg) {
    final v = msg.firstNumeric;
    final text = msg.arguments.whereType<String>().firstOrNull;
    var changed = false;
    for (final page in pages) {
      for (final control in page.controls) {
        if (control.address != msg.address) continue;
        if (control.type == ControlType.text) {
          if (control.receiveOscText && text != null && control.name != text) {
            control.name = text;
            changed = true;
          }
        } else if (!control.type.isDecoration && v != null) {
          control.value = v.clamp(control.min, control.max);
          changed = true;
        }
      }
    }
    if (changed) {
      notifyListeners();
      _save();
    }
  }

  /// Called by control widgets when the user changes a value in play mode.
  void controlChanged(OscControl control, double newValue, {bool send = true}) {
    control.value = newValue.clamp(control.min, control.max);
    if (send) {
      _osc.send(
        OscMessage(control.address, [control.value]),
        settings.targetIp,
        settings.targetPort,
      );
    }
    notifyListeners();
    _saveDebounced();
  }

  // ---- edit operations ----

  void toggleEditMode() {
    editMode = !editMode;
    if (editMode) {
      hideBars = false;
      settings.editInPortrait = false;
    }
    _applyOrientation();
    notifyListeners();
    _save();
  }

  void toggleEditInPortrait() {
    settings.editInPortrait = !settings.editInPortrait;
    _applyOrientation();
    notifyListeners();
    _save();
  }

  void setControlEditorOpen(bool open) {
    _controlEditorOpen = open;
    _applyOrientation();
  }

  void toggleHideBars() {
    hideBars = !hideBars;
    notifyListeners();
  }

  void addControl(ControlType type) {
    final page = currentPage;
    final control = OscControl(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      name: type.label,
      address:
          '/page${currentPageIndex + 1}/control${page.controls.length + 1}',
    );
    _placeInFreeSpot(control, page);
    page.controls.add(control);
    notifyListeners();
    _save();
  }

  void _placeInFreeSpot(OscControl control, OscPage page) {
    for (var y = 0; y <= page.gridRows - control.gridH; y++) {
      for (var x = 0; x <= page.gridCols - control.gridW; x++) {
        control.gridX = x;
        control.gridY = y;
        if (!_overlapsAny(control, page)) return;
      }
    }
    control.gridX = 0;
    control.gridY = 0;
  }

  bool _overlapsAny(OscControl control, OscPage page) {
    for (final other in page.controls) {
      if (other.id == control.id) continue;
      // Shapes group other controls, so only shapes block other shapes.
      if ((other.type == ControlType.shape) !=
          (control.type == ControlType.shape)) {
        continue;
      }
      final overlapX =
          control.gridX < other.gridX + other.gridW &&
          other.gridX < control.gridX + control.gridW;
      final overlapY =
          control.gridY < other.gridY + other.gridH &&
          other.gridY < control.gridY + control.gridH;
      if (overlapX && overlapY) return true;
    }
    return false;
  }

  void moveControl(OscControl control, int gridX, int gridY) {
    final page = currentPage;
    control.gridX = gridX.clamp(0, page.gridCols - control.gridW);
    control.gridY = gridY.clamp(0, page.gridRows - control.gridH);
    notifyListeners();
    _saveDebounced();
  }

  void resizeControl(OscControl control, int gridW, int gridH) {
    final page = currentPage;
    final width = gridW.clamp(1, page.gridCols - control.gridX);
    final height = gridH.clamp(1, page.gridRows - control.gridY);
    if (width == control.gridW && height == control.gridH) return;
    control.gridW = width;
    control.gridH = height;
    notifyListeners();
    _saveDebounced();
  }

  void updateControl(OscControl control) {
    final page = currentPage;
    control.gridW = control.gridW.clamp(1, page.gridCols);
    control.gridH = control.gridH.clamp(1, page.gridRows);
    control.gridX = control.gridX.clamp(0, page.gridCols - control.gridW);
    control.gridY = control.gridY.clamp(0, page.gridRows - control.gridH);
    control.value = control.value.clamp(
      control.min <= control.max ? control.min : control.max,
      control.min <= control.max ? control.max : control.min,
    );
    notifyListeners();
    _save();
  }

  void removeControl(OscControl control) {
    currentPage.controls.remove(control);
    notifyListeners();
    _save();
  }

  void addPage() {
    pages.add(OscPage(name: 'Page ${pages.length + 1}'));
    currentPageIndex = pages.length - 1;
    _applyOrientation();
    notifyListeners();
    _save();
  }

  void renamePage(int index, String name) {
    pages[index].name = name;
    notifyListeners();
    _save();
  }

  void removePage(int index) {
    if (pages.length <= 1) return;
    pages.removeAt(index);
    if (currentPageIndex >= pages.length) currentPageIndex = pages.length - 1;
    _applyOrientation();
    notifyListeners();
    _save();
  }

  void selectPage(int index) {
    currentPageIndex = index;
    _applyOrientation();
    notifyListeners();
  }

  void setPageOrientation(int index, PageOrientation orientation) {
    final page = pages[index];
    page.orientation = orientation;
    // Keep all controls inside the new grid bounds.
    for (final c in page.controls) {
      c.gridW = c.gridW.clamp(1, page.gridCols);
      c.gridH = c.gridH.clamp(1, page.gridRows);
      c.gridX = c.gridX.clamp(0, page.gridCols - c.gridW);
      c.gridY = c.gridY.clamp(0, page.gridRows - c.gridH);
    }
    if (index == currentPageIndex) _applyOrientation();
    notifyListeners();
    _save();
  }

  void _applyOrientation() {
    if (_controlEditorOpen) {
      SystemChrome.setPreferredOrientations([]);
      return;
    }
    final landscape =
        currentPage.orientation == PageOrientation.landscape &&
        !(editMode && settings.editInPortrait);
    SystemChrome.setPreferredOrientations(
      landscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );
  }

  // ---- export / import ----

  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'settings': settings.toJson(),
    'pages': pages.map((p) => p.toJson()).toList(),
  });

  /// Returns null on success, or an error message.
  String? importJson(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final loadedPages = (json['pages'] as List<dynamic>)
          .map((p) => OscPage.fromJson(p as Map<String, dynamic>))
          .toList();
      if (loadedPages.isEmpty) return 'File contains no pages';
      if (json['settings'] is Map<String, dynamic>) {
        settings = AppSettings.fromJson(
          json['settings'] as Map<String, dynamic>,
        );
        _osc.bind(settings.listenPort);
      }
      pages
        ..clear()
        ..addAll(loadedPages);
      currentPageIndex = 0;
      _applyOrientation();
      notifyListeners();
      _save();
      return null;
    } catch (e) {
      return 'Invalid file: $e';
    }
  }

  Future<void> updateSettings({
    String? targetIp,
    int? targetPort,
    int? listenPort,
  }) async {
    if (targetIp != null) settings.targetIp = targetIp;
    if (targetPort != null) settings.targetPort = targetPort;
    if (listenPort != null && listenPort != settings.listenPort) {
      settings.listenPort = listenPort;
      await _osc.bind(listenPort);
    }
    notifyListeners();
    await _save();
  }

  // ---- persistence ----

  Timer? _saveTimer;
  void _saveDebounced() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _save);
  }

  Future<void> _save({bool requireSuccess = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      'project',
      jsonEncode({
        'settings': settings.toJson(),
        'pages': pages.map((p) => p.toJson()).toList(),
      }),
    );
    if (!saved && requireSuccess) throw StateError('Could not save project');
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('project');
    showWelcomeTutorial =
        raw == null && !(prefs.getBool('welcomeTutorialDismissed') ?? false);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      settings = AppSettings.fromJson(json['settings'] as Map<String, dynamic>);
      final loadedPages = (json['pages'] as List<dynamic>)
          .map((p) => OscPage.fromJson(p as Map<String, dynamic>))
          .toList();
      if (loadedPages.isNotEmpty) {
        pages
          ..clear()
          ..addAll(loadedPages);
      }
    } catch (_) {
      // Corrupt save: start fresh.
    }
  }

  Future<void> dismissWelcomeTutorial() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool('welcomeTutorialDismissed', true)) {
      throw StateError('Could not save tutorial preference');
    }
    showWelcomeTutorial = false;
  }

  @override
  void dispose() {
    _webEditor?.close();
    _saveTimer?.cancel();
    _oscSub?.cancel();
    _osc.dispose();
    super.dispose();
  }
}
