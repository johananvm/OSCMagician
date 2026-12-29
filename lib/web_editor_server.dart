import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'models.dart';

/// An explicitly enabled, temporary HTTP editor for trusted networks.
class WebEditorServer {
  WebEditorServer(this.state);

  final AppState state;
  HttpServer? _server;
  late final String accessCode;
  late final String _html;
  late final int port;
  bool _saving = false;
  final Map<String, ({int failures, DateTime? blockedUntil})> _accessAttempts =
      {};

  Future<void> start() async {
    _html = await rootBundle.loadString('assets/web_editor.html');
    final random = Random.secure();
    accessCode = random.nextInt(1000000).toString().padLeft(6, '0');
    final prefs = await SharedPreferences.getInstance();
    final savedPort = prefs.getInt('webEditorPort') ?? 0;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, savedPort);
    } on SocketException catch (error) {
      final addressInUse = Platform.isWindows
          ? 10048
          : Platform.isLinux || Platform.isAndroid
          ? 98
          : 48;
      final sameProcessConflict =
          error.osError?.errorCode == -1 &&
          error.osError?.message ==
              'The shared flag to bind() needs to be `true` if binding multiple times on the same (address, port) combination.';
      if (savedPort == 0 ||
          (error.osError?.errorCode != addressInUse && !sameProcessConflict)) {
        rethrow;
      }
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    port = _server!.port;
    if (port != savedPort) {
      try {
        if (!await prefs.setInt('webEditorPort', port)) {
          throw StateError('Could not remember the web editor port');
        }
      } catch (_) {
        await _server!.close(force: true);
        _server = null;
        rethrow;
      }
    }
    _server!.listen(_handle);
  }

  Future<void> close() async => _server?.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.headers.set('Cache-Control', 'no-store');
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Referrer-Policy', 'no-referrer');
    response.headers.set(
      'Content-Security-Policy',
      "default-src 'none'; script-src 'unsafe-inline'; "
          "style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; "
          "frame-ancestors 'none'; form-action 'none'",
    );
    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        response.headers.contentType = ContentType.html;
        response.write(_html);
      } else if (request.uri.path == '/api/project') {
        final clientAddress =
            request.connectionInfo?.remoteAddress.address ?? 'unknown';
        final attempt = _accessAttempts[clientAddress];
        final now = DateTime.now();
        if (attempt?.blockedUntil case final blockedUntil?
            when blockedUntil.isAfter(now)) {
          _error(
            response,
            HttpStatus.tooManyRequests,
            'Too many invalid access codes. Try again in one minute.',
          );
        } else if (request.headers.value('X-Access-Code') != accessCode) {
          final failures = (attempt?.failures ?? 0) + 1;
          if (failures >= 5) {
            _accessAttempts[clientAddress] = (
              failures: failures,
              blockedUntil: now.add(const Duration(minutes: 1)),
            );
            _error(
              response,
              HttpStatus.tooManyRequests,
              'Too many invalid access codes. Try again in one minute.',
            );
          } else {
            _accessAttempts[clientAddress] = (
              failures: failures,
              blockedUntil: null,
            );
            _error(response, HttpStatus.unauthorized, 'Invalid access code');
          }
        } else {
          _accessAttempts.remove(clientAddress);
          if (request.method == 'GET') {
            final snapshot = state.exportJson();
            _json(response, {
              'base': snapshot,
              'project': jsonDecode(snapshot),
              'landscapeAspectRatio': state.webEditorLandscapeAspectRatio,
            });
          } else if (request.method == 'PUT') {
            if (_saving || state.controlEditorOpen) {
              _error(
                response,
                HttpStatus.conflict,
                'Close the device control editor or wait for the current save.',
              );
            } else {
              final body = await _readBody(request);
              final data = jsonDecode(body);
              if (data is! Map<String, dynamic> || data['base'] is! String) {
                throw const FormatException('Invalid request');
              }
              if (_saving ||
                  state.controlEditorOpen ||
                  _withoutValues(data['base'] as String) !=
                      _withoutValues(state.exportJson())) {
                _error(
                  response,
                  HttpStatus.conflict,
                  'The project changed on the device or in another browser. Reload before saving.',
                );
              } else {
                final project = _validateProject(data['project']);
                final currentControls = {
                  for (final page in state.pages)
                    for (final control in page.controls) control.id: control,
                };
                for (final page in project.$2) {
                  for (final control in page.controls) {
                    final current = currentControls[control.id];
                    if (current != null) {
                      control.value = current.value.clamp(
                        min(control.min, control.max),
                        max(control.min, control.max),
                      );
                    }
                  }
                }
                _saving = true;
                try {
                  await state.applyWebProject(project.$1, project.$2);
                  final snapshot = state.exportJson();
                  _json(response, {
                    'base': snapshot,
                    'project': jsonDecode(snapshot),
                    'landscapeAspectRatio': state.webEditorLandscapeAspectRatio,
                  });
                } finally {
                  _saving = false;
                }
              }
            }
          } else {
            _error(response, HttpStatus.methodNotAllowed, 'Method not allowed');
          }
        }
      } else {
        _error(response, HttpStatus.notFound, 'Not found');
      }
    } on FormatException catch (error) {
      _error(response, HttpStatus.badRequest, error.message);
    } catch (error) {
      _error(
        response,
        HttpStatus.internalServerError,
        'Could not save or load project: $error',
      );
    } finally {
      await response.close();
    }
  }

  Future<String> _readBody(HttpRequest request) async {
    const limit = 2 * 1024 * 1024;
    if (request.contentLength > limit) {
      throw const FormatException('Project is too large');
    }
    final bytes = <int>[];
    await for (final chunk in request.timeout(const Duration(seconds: 15))) {
      bytes.addAll(chunk);
      if (bytes.length > limit) {
        throw const FormatException('Project is too large');
      }
    }
    return utf8.decode(bytes);
  }

  void _json(HttpResponse response, Object body) {
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
  }

  void _error(HttpResponse response, int status, String message) {
    response.statusCode = status;
    _json(response, {'error': message});
  }

  (AppSettings, List<OscPage>) _validateProject(dynamic value) {
    if (value is! Map<String, dynamic> ||
        value['settings'] is! Map<String, dynamic> ||
        value['pages'] is! List) {
      throw const FormatException('Invalid project');
    }
    final settings = value['settings'] as Map<String, dynamic>;
    if (settings['targetIp'] is! String ||
        InternetAddress.tryParse(settings['targetIp'] as String)?.type !=
            InternetAddressType.IPv4 ||
        !_port(settings['targetPort']) ||
        !_port(settings['listenPort']) ||
        settings['editInPortrait'] is! bool) {
      throw const FormatException(
        'Enter a valid IPv4 address and ports from 1 to 65535',
      );
    }
    final pages = value['pages'] as List;
    if (pages.isEmpty || pages.length > 100) {
      throw const FormatException(
        'A project must have between 1 and 100 pages',
      );
    }
    final ids = <String>{};
    for (final page in pages) {
      if (page is! Map<String, dynamic> ||
          page['name'] is! String ||
          (page['name'] as String).trim().isEmpty ||
          !PageOrientation.values.any((o) => o.name == page['orientation']) ||
          page['controls'] is! List ||
          (page['controls'] as List).length > 500) {
        throw const FormatException('Invalid page');
      }
      // Older files use a grid half as fine; OscPage.fromJson converts them.
      final scale = page['gridVersion'] == kGridVersion ? 1 : 2;
      final portrait = page['orientation'] == 'portrait';
      final cols = (portrait ? kGridCols : kGridRows) ~/ scale;
      final rows = (portrait ? kGridRows : kGridCols) ~/ scale;
      for (final control in page['controls'] as List) {
        if (control is! Map<String, dynamic> ||
            control['id'] is! String ||
            (control['id'] as String).isEmpty ||
            !ids.add(control['id'] as String) ||
            !ControlType.values.any((t) => t.name == control['type']) ||
            control['name'] is! String ||
            control['address'] is! String ||
            !(control['address'] as String).startsWith('/') ||
            control['receiveOscText'] is! bool ||
            !_finite(control['min']) ||
            !_finite(control['max']) ||
            !_finite(control['value']) ||
            (control['value'] as num) <
                min(control['min'] as num, control['max'] as num) ||
            (control['value'] as num) >
                max(control['min'] as num, control['max'] as num) ||
            !_color(control['color']) ||
            (control['fillColor'] != null && !_color(control['fillColor'])) ||
            (control['type'] == 'shape' &&
                (!_finite(control['fillOpacity']) ||
                    (control['fillOpacity'] as num) < 0 ||
                    (control['fillOpacity'] as num) > 1)) ||
            control['gridX'] is! int ||
            control['gridY'] is! int ||
            control['gridW'] is! int ||
            control['gridH'] is! int ||
            (control['gridX'] as int) < 0 ||
            (control['gridY'] as int) < 0 ||
            (control['gridW'] as int) < 1 ||
            (control['gridH'] as int) < 1 ||
            (control['gridX'] as int) + (control['gridW'] as int) > cols ||
            (control['gridY'] as int) + (control['gridH'] as int) > rows) {
          throw const FormatException(
            'Invalid control: check address, range, colors and grid bounds',
          );
        }
      }
    }
    return (
      AppSettings.fromJson(settings),
      pages.map((p) => OscPage.fromJson(p as Map<String, dynamic>)).toList(),
    );
  }

  bool _port(dynamic value) => value is int && value > 0 && value <= 65535;
  bool _finite(dynamic value) => value is num && value.isFinite;
  bool _color(dynamic value) =>
      value is int && value >= 0 && value <= 0xffffffff;

  String _withoutValues(String snapshot) {
    final project = jsonDecode(snapshot) as Map<String, dynamic>;
    for (final page in project['pages'] as List) {
      for (final control in page['controls'] as List) {
        (control as Map<String, dynamic>).remove('value');
      }
    }
    return jsonEncode(project);
  }
}
