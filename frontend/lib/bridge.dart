import 'dart:async';

import 'package:flutter/services.dart';

class GamepadBridge {
  static const _method = MethodChannel('fc_gamepad/bridge');
  static const _events = EventChannel('fc_gamepad/events');

  Stream<Map<String, dynamic>> watch() {
    return _events.receiveBroadcastStream().map((e) {
      return Map<String, dynamic>.from(e as Map);
    });
  }

  Future<Map<String, dynamic>> status() async {
    final raw = await _method.invokeMethod<Map>('getStatus');
    return Map<String, dynamic>.from(raw ?? {});
  }

  Future<Map<String, dynamic>> diagnostics() async {
    final raw = await _method.invokeMethod<Map>('getDiagnostics');
    return Map<String, dynamic>.from(raw ?? {});
  }

  Future<void> setMappingEnabled(bool enabled) {
    return _method.invokeMethod('setMappingEnabled', enabled);
  }

  Future<void> setProfile({
    required Map<String, OffsetPoint> buttons,
    required Map<String, StickZone> sticks,
  }) {
    return _method.invokeMethod('setProfile', {
      'buttons': buttons.map((k, v) => MapEntry(k, {'x': v.x, 'y': v.y})),
      'sticks': sticks.map(
        (k, v) => MapEntry(k, {'x': v.x, 'y': v.y, 'radius': v.radius}),
      ),
    });
  }

  Future<SizePoints> screenSize() async {
    final raw = await _method.invokeMethod<Map>('screenSize');
    final m = Map<String, dynamic>.from(raw ?? {});
    return SizePoints(
      width: (m['width'] as num?)?.toDouble() ?? 0,
      height: (m['height'] as num?)?.toDouble() ?? 0,
      scale: (m['scale'] as num?)?.toDouble() ?? 1,
    );
  }

  Future<Map<String, dynamic>> testTap(double x, double y) async {
    final raw = await _method.invokeMethod<dynamic>('testTap', {'x': x, 'y': y});
    if (raw is bool) return {'available': raw, 'dispatched': raw};
    return Map<String, dynamic>.from(raw as Map? ?? {});
  }

  Future<void> releaseAll() => _method.invokeMethod('releaseAll');
}

class OffsetPoint {
  const OffsetPoint(this.x, this.y);
  final double x;
  final double y;

  Map<String, double> toJson() => {'x': x, 'y': y};

  factory OffsetPoint.fromJson(Map<String, dynamic> j) => OffsetPoint(
        (j['x'] as num).toDouble(),
        (j['y'] as num).toDouble(),
      );
}

class StickZone {
  const StickZone(this.x, this.y, this.radius);
  final double x;
  final double y;
  final double radius;

  Map<String, double> toJson() => {'x': x, 'y': y, 'radius': radius};

  factory StickZone.fromJson(Map<String, dynamic> j) => StickZone(
        (j['x'] as num).toDouble(),
        (j['y'] as num).toDouble(),
        (j['radius'] as num).toDouble(),
      );
}

class SizePoints {
  const SizePoints({
    required this.width,
    required this.height,
    required this.scale,
  });
  final double width;
  final double height;
  final double scale;
}
