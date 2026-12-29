import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:osc_magician/osc.dart';
import 'package:osc_magician/osc_service.dart';

void main() {
  late RawDatagramSocket receiver;
  late Completer<void> received;
  late OscService osc;

  setUp(() async {
    received = Completer<void>();
    receiver = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    receiver.listen((event) {
      if (event == RawSocketEvent.read && receiver.receive() != null) {
        if (!received.isCompleted) received.complete();
      }
    });
    osc = OscService();
    await osc.bind(0);
  });

  tearDown(() {
    osc.dispose();
    receiver.close();
  });

  void send(String address) =>
      osc.send(OscMessage(address, []), '127.0.0.1', receiver.port);

  test('keeps sending after a failed send closed the socket', () async {
    final failed = Completer<void>();
    osc.onErrorChanged = () {
      if (osc.sendError != null && !failed.isCompleted) failed.complete();
    };
    send('/${'x' * 70000}'); // Too large for one UDP datagram.
    await failed.future.timeout(const Duration(seconds: 2));
    await osc.bind(0);

    send('/after');
    await received.future.timeout(const Duration(seconds: 2));
    expect(osc.sendError, isNull);
  });

  test('sends after reconnecting', () async {
    await osc.reconnect();

    send('/after');
    await received.future.timeout(const Duration(seconds: 2));
  });

  test('reconnects on the same port without it being in use', () async {
    final probe = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final port = probe.port;
    probe.close();
    await osc.bind(port);

    for (var i = 0; i < 1000; i++) {
      await osc.reconnect();
      expect(osc.lastError, isNull, reason: 'reconnect $i');
    }
  });
}
