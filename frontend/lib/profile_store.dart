import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'bridge.dart';

class ProfileStore {
  static const _key = 'fc_profile_v1';

  /// Pontos padrão em % da tela (landscape iPhone).
  /// Ajuste fino na calibração.
  static Map<String, OffsetPoint> defaultButtonsNorm() => {
        'a': const OffsetPoint(0.88, 0.62), // chute / ação principal
        'b': const OffsetPoint(0.80, 0.78), // passe
        'x': const OffsetPoint(0.72, 0.62), // desarme / cruzamento
        'y': const OffsetPoint(0.80, 0.46), // através
        'l1': const OffsetPoint(0.18, 0.22),
        'r1': const OffsetPoint(0.82, 0.22),
        'l2': const OffsetPoint(0.10, 0.22),
        'r2': const OffsetPoint(0.90, 0.22),
        'dpad_up': const OffsetPoint(0.12, 0.55),
        'dpad_down': const OffsetPoint(0.12, 0.75),
        'dpad_left': const OffsetPoint(0.06, 0.65),
        'dpad_right': const OffsetPoint(0.18, 0.65),
      };

  static Map<String, StickZone> defaultSticksNorm() => {
        'left_stick': const StickZone(0.22, 0.72, 0.10),
        'right_stick': const StickZone(0.70, 0.72, 0.09),
      };

  Future<GamepadProfile> load(SizePoints screen) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) {
      return GamepadProfile.fromNormalized(
        buttonsNorm: defaultButtonsNorm(),
        sticksNorm: defaultSticksNorm(),
        screen: screen,
      );
    }
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return GamepadProfile.fromJson(json, screen);
  }

  Future<void> save(GamepadProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(profile.toJson()));
  }
}

class GamepadProfile {
  GamepadProfile({
    required this.buttons,
    required this.sticks,
    required this.screenW,
    required this.screenH,
  });

  final Map<String, OffsetPoint> buttons;
  final Map<String, StickZone> sticks;
  final double screenW;
  final double screenH;

  factory GamepadProfile.fromNormalized({
    required Map<String, OffsetPoint> buttonsNorm,
    required Map<String, StickZone> sticksNorm,
    required SizePoints screen,
  }) {
    final buttons = buttonsNorm.map(
      (k, v) => MapEntry(
        k,
        OffsetPoint(v.x * screen.width, v.y * screen.height),
      ),
    );
    final sticks = sticksNorm.map(
      (k, v) => MapEntry(
        k,
        StickZone(
          v.x * screen.width,
          v.y * screen.height,
          v.radius * screen.width,
        ),
      ),
    );
    return GamepadProfile(
      buttons: buttons,
      sticks: sticks,
      screenW: screen.width,
      screenH: screen.height,
    );
  }

  factory GamepadProfile.fromJson(Map<String, dynamic> json, SizePoints screen) {
    final buttonsRaw = Map<String, dynamic>.from(json['buttons'] as Map? ?? {});
    final sticksRaw = Map<String, dynamic>.from(json['sticks'] as Map? ?? {});
    final storedW = (json['screenW'] as num?)?.toDouble() ?? screen.width;
    final storedH = (json['screenH'] as num?)?.toDouble() ?? screen.height;

    // Recalcula se a resolução mudou.
    final sx = screen.width / (storedW == 0 ? screen.width : storedW);
    final sy = screen.height / (storedH == 0 ? screen.height : storedH);

    final buttons = buttonsRaw.map((k, v) {
      final p = OffsetPoint.fromJson(Map<String, dynamic>.from(v as Map));
      return MapEntry(k, OffsetPoint(p.x * sx, p.y * sy));
    });
    final sticks = sticksRaw.map((k, v) {
      final z = StickZone.fromJson(Map<String, dynamic>.from(v as Map));
      return MapEntry(k, StickZone(z.x * sx, z.y * sy, z.radius * sx));
    });

    return GamepadProfile(
      buttons: buttons,
      sticks: sticks,
      screenW: screen.width,
      screenH: screen.height,
    );
  }

  Map<String, dynamic> toJson() => {
        'screenW': screenW,
        'screenH': screenH,
        'buttons': buttons.map((k, v) => MapEntry(k, v.toJson())),
        'sticks': sticks.map((k, v) => MapEntry(k, v.toJson())),
      };
}

const buttonLabels = <String, String>{
  'a': 'A (chute)',
  'b': 'B (passe)',
  'x': 'X',
  'y': 'Y',
  'l1': 'L1',
  'r1': 'R1',
  'l2': 'L2',
  'r2': 'R2',
  'l3': 'L3',
  'r3': 'R3',
  'dpad_up': 'D-pad ↑',
  'dpad_down': 'D-pad ↓',
  'dpad_left': 'D-pad ←',
  'dpad_right': 'D-pad →',
  'options': 'Options',
  'share': 'Share',
  'ps': 'PS',
};
