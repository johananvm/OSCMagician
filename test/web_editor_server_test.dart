import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:osc_magician/app_state.dart';
import 'package:osc_magician/models.dart';
import 'package:osc_magician/osc_service.dart';
import 'package:osc_magician/web_editor_server.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'web editor authenticates, validates, saves and detects conflicts',
    () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(OscService());
      state.webEditorLandscapeAspectRatio = 2.4;
      state.currentPage.controls.add(
        OscControl(id: 'fader', type: ControlType.hSlider, value: 0.1),
      );
      final server = WebEditorServer(state);
      await server.start();
      final client = HttpOverrides.runWithHttpOverrides(
        () => HttpClient(),
        _RealHttpOverrides(),
      );
      addTearDown(() async {
        client.close(force: true);
        await server.close();
        state.dispose();
      });
      expect(server.accessCode, matches(RegExp(r'^\d{6}$')));

      Future<(int, String)> request(
        String method,
        String path, {
        String? code,
        Object? body,
      }) async {
        final req = await client.openUrl(
          method,
          Uri.parse('http://127.0.0.1:${server.port}$path'),
        );
        if (code != null) req.headers.set('X-Access-Code', code);
        if (body != null) req.write(jsonEncode(body));
        final response = await req.close();
        return (response.statusCode, await utf8.decoder.bind(response).join());
      }

      final page = await request('GET', '/');
      expect(page.$1, 200);
      expect(page.$2, contains('OSC Magician web editor'));
      expect((await request('GET', '/api/project')).$1, 401);
      expect((await request('GET', '/api/project', code: 'wrong')).$1, 401);

      final response = await request(
        'GET',
        '/api/project',
        code: server.accessCode,
      );
      final snapshot = jsonDecode(response.$2) as Map<String, dynamic>;
      expect(snapshot['landscapeAspectRatio'], 2.4);
      final project = snapshot['project'] as Map<String, dynamic>;
      final pages = project['pages'] as List;
      final control = ((pages.first as Map)['controls'] as List).first as Map;
      (project['settings'] as Map)['targetPort'] = 8123;
      (pages.first as Map)['name'] = 'Mix';
      control['name'] = 'Volume';
      state.currentPage.controls.first.value = 0.75;
      final saved = await request(
        'PUT',
        '/api/project',
        code: server.accessCode,
        body: {'base': snapshot['base'], 'project': project},
      );
      expect(saved.$1, 200, reason: saved.$2);
      expect(state.currentPage.name, 'Mix');
      expect(state.currentPage.controls.first.name, 'Volume');
      expect(state.currentPage.controls.first.value, 0.75);
      expect(state.settings.targetPort, 8123);
      final persisted = jsonDecode(
        (await SharedPreferences.getInstance()).getString('project')!,
      ) as Map;
      expect((persisted['settings'] as Map)['targetPort'], 8123);

      final stale = await request(
        'PUT',
        '/api/project',
        code: server.accessCode,
        body: {'base': snapshot['base'], 'project': project},
      );
      expect(stale.$1, 409);

      final updated = jsonDecode(saved.$2) as Map<String, dynamic>;
      final changedProject = updated['project'] as Map<String, dynamic>;
      final changedControl =
          (((changedProject['pages'] as List).first as Map)['controls'] as List)
                  .first
              as Map;
      changedControl['gridW'] = 99;
      final invalid = await request(
        'PUT',
        '/api/project',
        code: server.accessCode,
        body: {'base': updated['base'], 'project': changedProject},
      );
      expect(invalid.$1, 400);
      expect(state.currentPage.controls.first.gridW, 4);

      state.setControlEditorOpen(true);
      final busy = await request(
        'PUT',
        '/api/project',
        code: server.accessCode,
        body: {'base': updated['base'], 'project': changedProject},
      );
      expect(busy.$1, 409);
      state.setControlEditorOpen(false);
    },
  );

  test('web editor temporarily blocks repeated invalid access codes', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService());
    final server = WebEditorServer(state);
    await server.start();
    final client = HttpOverrides.runWithHttpOverrides(
      () => HttpClient(),
      _RealHttpOverrides(),
    );
    addTearDown(() async {
      client.close(force: true);
      await server.close();
      state.dispose();
    });

    Future<int> request() async {
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/api/project'),
      );
      req.headers.set('X-Access-Code', 'wrong');
      final response = await req.close();
      await response.drain<void>();
      return response.statusCode;
    }

    for (var attempt = 0; attempt < 4; attempt++) {
      expect(await request(), 401);
    }
    expect(await request(), 429);
  });

  test('web editor reuses its port across server instances', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService());
    addTearDown(state.dispose);
    final first = WebEditorServer(state);
    await first.start();
    final firstPort = first.port;
    await first.close();

    final second = WebEditorServer(state);
    await second.start();
    addTearDown(second.close);
    expect(second.port, firstPort);
    expect(
      (await SharedPreferences.getInstance()).getInt('webEditorPort'),
      firstPort,
    );
  });

  test('web editor port remains readable while and after closing', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(OscService());
    addTearDown(state.dispose);
    final server = WebEditorServer(state);
    await server.start();
    final port = server.port;
    final closing = server.close();
    expect(server.port, port);
    await closing;
    expect(server.port, port);
  });

  test('web editor chooses a new port if the saved port is in use', () async {
    SharedPreferences.setMockInitialValues({});
    final occupied = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    addTearDown(occupied.close);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('webEditorPort', occupied.port);
    final state = AppState(OscService());
    addTearDown(state.dispose);
    final server = WebEditorServer(state);
    await server.start();
    addTearDown(server.close);

    expect(server.port, isNot(occupied.port));
    expect(prefs.getInt('webEditorPort'), server.port);
    final replacementPort = server.port;
    await server.close();
    final next = WebEditorServer(state);
    await next.start();
    addTearDown(next.close);
    expect(next.port, replacementPort);
  });
}
