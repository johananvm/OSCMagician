import 'dart:async';
import 'dart:io';

import 'osc.dart';

/// Handles UDP sending and listening for OSC messages.
class OscService {
  RawDatagramSocket? _socket;
  int? _boundPort;
  int? _listenPort;
  int _bindGeneration = 0;
  bool _disposed = false;

  final _incoming = StreamController<OscMessage>.broadcast();
  Stream<OscMessage> get incoming => _incoming.stream;

  String? _lastError;
  String? get lastError => _lastError;
  String? _sendError;
  String? get sendError => _sendError;
  int? get boundPort => _boundPort;

  /// Called when an error appears or clears outside of [bind].
  void Function()? onErrorChanged;

  /// (Re)binds the listening socket. The same socket is used for sending.
  Future<void> bind(int listenPort) async {
    _listenPort = listenPort;
    if (_boundPort == listenPort && _socket != null) return;
    await _open();
  }

  /// Replaces the socket, which the OS may have invalidated in the background.
  Future<void> reconnect() => _open();

  Future<void> _open() async {
    final listenPort = _listenPort;
    if (_disposed || listenPort == null) return;
    final generation = ++_bindGeneration;
    _socket?.close();
    _socket = null;
    _boundPort = null;
    try {
      final socket = await _bindWhenFree(listenPort, generation);
      // A newer bind or dispose replaced this one while it was waiting.
      if (_disposed || generation != _bindGeneration) {
        socket.close();
        return;
      }
      socket.broadcastEnabled = true;
      socket.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final datagram = socket.receive();
            if (datagram == null) return;
            for (final msg in OscMessage.decodePacket(datagram.data)) {
              _incoming.add(msg);
            }
          }
        },
        // Dart closes the socket after any error, including a failed send.
        onError: (Object error) {
          if (!identical(_socket, socket)) return;
          _socket = null;
          _setSendError('OSC network error: $error');
          _open();
        },
      );
      _socket = socket;
      _boundPort = listenPort;
      _lastError = null;
    } catch (e) {
      if (generation != _bindGeneration) return;
      _lastError = 'Could not bind port $listenPort: $e';
    }
  }

  // Dart closes sockets asynchronously, so the port of the socket just closed
  // can still be in use for a moment.
  Future<RawDatagramSocket> _bindWhenFree(int port, int generation) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      } on SocketException {
        if (attempt == 10 || _disposed || generation != _bindGeneration) {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  }

  void send(OscMessage message, String targetIp, int targetPort) {
    final socket = _socket;
    if (socket == null) return;
    try {
      final sent = socket.send(
        message.encode(),
        InternetAddress(targetIp),
        targetPort,
      );
      if (sent > 0) _setSendError(null);
    } catch (e) {
      _setSendError('Could not send to $targetIp:$targetPort: $e');
    }
  }

  void _setSendError(String? error) {
    if (_sendError == error) return;
    _sendError = error;
    onErrorChanged?.call();
  }

  /// Returns the device's local IPv4 addresses (e.g. Wi-Fi IP).
  static Future<List<String>> localIpAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      return [
        for (final iface in interfaces)
          for (final addr in iface.addresses) addr.address,
      ];
    } catch (_) {
      return [];
    }
  }

  void dispose() {
    _disposed = true;
    onErrorChanged = null;
    _socket?.close();
    _socket = null;
    _incoming.close();
  }
}
