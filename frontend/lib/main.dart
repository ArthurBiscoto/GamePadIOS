import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bridge.dart';
import 'diagnostics_page.dart';
import 'profile_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
    DeviceOrientation.portraitUp,
  ]);
  runApp(const FcGamepadApp());
}

class FcGamepadApp extends StatelessWidget {
  const FcGamepadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FC Gamepad',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _bridge = GamepadBridge();
  final _store = ProfileStore();
  StreamSubscription? _sub;
  Map<String, dynamic> _status = {};
  GamepadProfile? _profile;
  bool _mapping = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final screen = await _bridge.screenSize();
      final profile = await _store.load(screen);
      await _bridge.setProfile(buttons: profile.buttons, sticks: profile.sticks);
      final status = await _bridge.status();
      _sub = _bridge.watch().listen((s) {
        if (mounted) setState(() => _status = s);
      });
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _status = status;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _toggleMapping(bool value) async {
    setState(() => _mapping = value);
    await _bridge.setMappingEnabled(value);
    if (value && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Mapeamento ativo. Abra o FC Mobile agora. '
            'Mantenha este app em segundo plano.',
          ),
        ),
      );
    }
  }

  Future<void> _openCalibrate() async {
    final profile = _profile;
    if (profile == null) return;
    final updated = await Navigator.of(context).push<GamepadProfile>(
      MaterialPageRoute(builder: (_) => CalibratePage(profile: profile)),
    );
    if (updated == null) return;
    await _store.save(updated);
    await _bridge.setProfile(buttons: updated.buttons, sticks: updated.sticks);
    setState(() => _profile = updated);
  }

  void _openDiagnostics() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const DiagnosticsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connected = _status['connected'] == true;
    final injector = _status['injectorAvailable'] == true;
    final name = (_status['name'] as String?)?.trim();
    final left = Map<String, dynamic>.from(_status['leftStick'] as Map? ?? {});
    final right = Map<String, dynamic>.from(_status['rightStick'] as Map? ?? {});
    final buttons = Map<String, dynamic>.from(_status['buttons'] as Map? ?? {});

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _error != null
              ? Center(child: Text(_error!, textAlign: TextAlign.center))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'FC Gamepad',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'DualShock / DualSense → toques no FC Mobile',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white70,
                          ),
                    ),
                    const SizedBox(height: 18),
                    _StatusCard(
                      connected: connected,
                      injector: injector,
                      name: (name == null || name.isEmpty) ? 'Nenhum' : name,
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: _StickPreview(
                              title: 'Analógico esquerdo',
                              x: (left['x'] as num?)?.toDouble() ?? 0,
                              y: (left['y'] as num?)?.toDouble() ?? 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StickPreview(
                              title: 'Analógico direito',
                              x: (right['x'] as num?)?.toDouble() ?? 0,
                              y: (right['y'] as num?)?.toDouble() ?? 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ButtonsPreview(buttons: buttons),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mapeamento ativo'),
                      subtitle: const Text(
                        'Ligue, depois abra o FC Mobile em landscape',
                      ),
                      value: _mapping,
                      onChanged: _profile == null ? null : _toggleMapping,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: _profile == null ? null : _openCalibrate,
                            child: const Text('Calibrar'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: _openDiagnostics,
                            child: const Text('Diagnóstico'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _toggleMapping(!_mapping),
                            child: Text(_mapping ? 'Pausar' : 'Ativar'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Se o FC Mobile não reage: use Diagnóstico. '
                      'O iOS costuma bloquear toque em outro app mesmo com calibração certa.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.white54,
                          ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.connected,
    required this.injector,
    required this.name,
  });

  final bool connected;
  final bool injector;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              connected ? Icons.sports_esports : Icons.sports_esports_outlined,
              color: connected ? Colors.greenAccent : Colors.orangeAccent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(connected ? 'Controle conectado' : 'Conecte o DualShock'),
                  Text(
                    name,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
            Chip(
              label: Text(injector ? 'Injetor OK' : 'Injetor falhou'),
              backgroundColor: injector
                  ? Colors.green.withValues(alpha: 0.2)
                  : Colors.red.withValues(alpha: 0.2),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickPreview extends StatelessWidget {
  const _StickPreview({
    required this.title,
    required this.x,
    required this.y,
  });

  final String title;
  final double x;
  final double y;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(title, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: CustomPaint(
                  painter: _StickPainter(x: x, y: y),
                ),
              ),
            ),
            Text(
              '${x.toStringAsFixed(2)} , ${y.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickPainter extends CustomPainter {
  _StickPainter({required this.x, required this.y});
  final double x;
  final double y;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.42;
    final bg = Paint()..color = Colors.white12;
    final ring = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(c, r, bg);
    canvas.drawCircle(c, r, ring);
    final knob = Offset(c.dx + x * r, c.dy - y * r);
    canvas.drawCircle(knob, 10, Paint()..color = Colors.greenAccent);
  }

  @override
  bool shouldRepaint(covariant _StickPainter old) => old.x != x || old.y != y;
}

class _ButtonsPreview extends StatelessWidget {
  const _ButtonsPreview({required this.buttons});
  final Map<String, dynamic> buttons;

  @override
  Widget build(BuildContext context) {
    final pressed = buttons.entries
        .where((e) => e.value == true)
        .map((e) => e.key.toUpperCase())
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Botões', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Expanded(
              child: pressed.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum',
                        style: TextStyle(color: Colors.white38),
                      ),
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: pressed
                          .map((b) => Chip(label: Text(b)))
                          .toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class CalibratePage extends StatefulWidget {
  const CalibratePage({super.key, required this.profile});
  final GamepadProfile profile;

  @override
  State<CalibratePage> createState() => _CalibratePageState();
}

class _CalibratePageState extends State<CalibratePage> {
  late Map<String, OffsetPoint> _buttons;
  late Map<String, StickZone> _sticks;
  String? _selected;
  final _bridge = GamepadBridge();

  @override
  void initState() {
    super.initState();
    _buttons = Map.of(widget.profile.buttons);
    _sticks = Map.of(widget.profile.sticks);
    _selected = _buttons.keys.first;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    super.dispose();
  }

  void _onDrag(DragUpdateDetails d, Size size) {
    final sel = _selected;
    if (sel == null) return;
    final pos = d.localPosition;
    final x = pos.dx.clamp(0, size.width).toDouble();
    final y = pos.dy.clamp(0, size.height).toDouble();
    setState(() {
      if (_sticks.containsKey(sel)) {
        final z = _sticks[sel]!;
        _sticks[sel] = StickZone(x, y, z.radius);
      } else {
        _buttons[sel] = OffsetPoint(x, y);
      }
    });
  }

  Future<void> _test() async {
    final sel = _selected;
    if (sel == null) return;
    if (_sticks.containsKey(sel)) {
      final z = _sticks[sel]!;
      await _bridge.testTap(z.x, z.y);
    } else {
      final p = _buttons[sel]!;
      await _bridge.testTap(p.x, p.y);
    }
  }

  void _save() {
    Navigator.pop(
      context,
      GamepadProfile(
        buttons: _buttons,
        sticks: _sticks,
        screenW: widget.profile.screenW,
        screenH: widget.profile.screenH,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = [..._sticks.keys, ..._buttons.keys];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calibrar'),
        actions: [
          TextButton(onPressed: _test, child: const Text('Testar toque')),
          FilledButton(onPressed: _save, child: const Text('Salvar')),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: keys.map((k) {
                final selected = k == _selected;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(buttonLabels[k] ?? k),
                    selected: selected,
                    onSelected: (_) => setState(() => _selected = k),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final size = Size(c.maxWidth, c.maxHeight);
                return GestureDetector(
                  onPanUpdate: (d) => _onDrag(d, size),
                  onTapDown: (d) {
                    final sel = _selected;
                    if (sel == null) return;
                    setState(() {
                      if (_sticks.containsKey(sel)) {
                        final z = _sticks[sel]!;
                        _sticks[sel] = StickZone(
                          d.localPosition.dx,
                          d.localPosition.dy,
                          z.radius,
                        );
                      } else {
                        _buttons[sel] = OffsetPoint(
                          d.localPosition.dx,
                          d.localPosition.dy,
                        );
                      }
                    });
                  },
                  child: CustomPaint(
                    size: size,
                    painter: _CalibratePainter(
                      buttons: _buttons,
                      sticks: _sticks,
                      selected: _selected,
                    ),
                    child: Container(
                      alignment: Alignment.center,
                      child: Text(
                        'Toque/arraste para posicionar · layout landscape do FC Mobile',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_selected != null && _sticks.containsKey(_selected))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  const Text('Raio do stick'),
                  Expanded(
                    child: Slider(
                      min: 20,
                      max: 140,
                      value: _sticks[_selected]!.radius.clamp(20, 140),
                      onChanged: (v) {
                        final z = _sticks[_selected]!;
                        setState(() {
                          _sticks[_selected!] = StickZone(z.x, z.y, v);
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CalibratePainter extends CustomPainter {
  _CalibratePainter({
    required this.buttons,
    required this.sticks,
    required this.selected,
  });

  final Map<String, OffsetPoint> buttons;
  final Map<String, StickZone> sticks;
  final String? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1;
    for (var i = 1; i < 8; i++) {
      final x = size.width * i / 8;
      final y = size.height * i / 8;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (final e in sticks.entries) {
      final active = e.key == selected;
      final p = Paint()
        ..color = active ? Colors.lightBlueAccent : Colors.blueGrey
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 3 : 2;
      canvas.drawCircle(Offset(e.value.x, e.value.y), e.value.radius, p);
      canvas.drawCircle(
        Offset(e.value.x, e.value.y),
        6,
        Paint()..color = p.color,
      );
      _label(canvas, e.key, Offset(e.value.x, e.value.y - e.value.radius - 10));
    }

    for (final e in buttons.entries) {
      final active = e.key == selected;
      canvas.drawCircle(
        Offset(e.value.x, e.value.y),
        active ? 16 : 12,
        Paint()
          ..color = active
              ? Colors.greenAccent
              : Colors.greenAccent.withValues(alpha: 0.55),
      );
      _label(canvas, e.key.toUpperCase(), Offset(e.value.x, e.value.y + 22));
    }
  }

  void _label(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(at.dx - tp.width / 2, at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _CalibratePainter old) => true;
}
