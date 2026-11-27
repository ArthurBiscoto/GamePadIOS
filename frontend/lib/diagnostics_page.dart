import 'dart:async';

import 'package:flutter/material.dart';

import 'bridge.dart';

class DiagnosticsPage extends StatefulWidget {
  const DiagnosticsPage({super.key});

  @override
  State<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

class _DiagnosticsPageState extends State<DiagnosticsPage> {
  final _bridge = GamepadBridge();
  final _targetKey = GlobalKey();
  StreamSubscription? _sub;

  Map<String, dynamic> _status = {};
  int _hits = 0;
  int _misses = 0;
  bool _waitingHit = false;
  DateTime? _armedUntil;
  String _verdict = 'Faça o teste abaixo (não toque a tela com o dedo).';
  Color _targetColor = Colors.white12;
  String? _lastNative;

  @override
  void initState() {
    super.initState();
    _refresh();
    _sub = _bridge.watch().listen((s) {
      if (mounted) setState(() => _status = s);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await _bridge.diagnostics();
    if (!mounted) return;
    setState(() => _status = s);
  }

  Offset? _targetCenterInScreen() {
    final box = _targetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft + Offset(box.size.width / 2, box.size.height / 2);
  }

  Future<void> _runInjectionTest() async {
    final center = _targetCenterInScreen();
    if (center == null) return;

    setState(() {
      _waitingHit = true;
      _armedUntil = DateTime.now().add(const Duration(milliseconds: 700));
      _targetColor = Colors.amber.withValues(alpha: 0.35);
      _verdict = 'Disparando toque sintético no alvo… não use o dedo.';
    });

    final result = await _bridge.testTap(center.dx, center.dy);
    setState(() {
      _lastNative =
          'dispatch=${result['dispatched']} count=${result['dispatchCount']} err=${result['lastError'] ?? ''}';
    });

    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (!mounted) return;

    if (_waitingHit) {
      // Nenhum PointerDown chegou a tempo.
      setState(() {
        _waitingHit = false;
        _misses += 1;
        _targetColor = Colors.red.withValues(alpha: 0.35);
        _verdict =
            'FALHOU neste app: o iOS não entregou o toque sintético. '
            'Se nem aqui funciona, no FC Mobile também não vai.';
      });
    }
  }

  void _onPointerDown(PointerDownEvent e) {
    final armed = _armedUntil;
    if (!_waitingHit || armed == null || DateTime.now().isAfter(armed)) {
      return;
    }
    setState(() {
      _waitingHit = false;
      _hits += 1;
      _targetColor = Colors.greenAccent.withValues(alpha: 0.45);
      _verdict =
          'OK neste app: o toque sintético chegou. '
          'Se no FC Mobile não funciona, o iOS bloqueou toque em outro app '
          '(limitação comum no iPhone 15 / iOS 17+).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final connected = _status['connected'] == true;
    final injector = _status['injectorAvailable'] == true;
    final mapping = _status['mappingEnabled'] == true;
    final mappedButtons = (_status['mappedButtons'] as num?)?.toInt() ?? 0;
    final mappedSticks = (_status['mappedSticks'] as num?)?.toInt() ?? 0;
    final name = (_status['name'] as String?)?.trim();
    final inj = Map<String, dynamic>.from(_status['injector'] as Map? ?? {});
    final buttons = Map<String, dynamic>.from(_status['buttons'] as Map? ?? {});
    final pressed = buttons.entries
        .where((e) => e.value == true)
        .map((e) => e.key.toUpperCase())
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnóstico'),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: ListView(
                  children: [
                    Text(
                      'Pipeline do mapeamento',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _Check(
                      ok: connected,
                      label: '1. Controle conectado',
                      detail: (name == null || name.isEmpty) ? '—' : name,
                    ),
                    _Check(
                      ok: injector,
                      label: '2. Injetor IOHID carregado',
                      detail: injector
                          ? 'símbolos privados encontrados'
                          : 'API indisponível neste iOS',
                    ),
                    _Check(
                      ok: mappedButtons + mappedSticks > 0,
                      label: '3. Perfil calibrado',
                      detail: '$mappedButtons botões · $mappedSticks sticks',
                    ),
                    _Check(
                      ok: mapping,
                      label: '4. Mapeamento ligado',
                      detail: mapping ? 'ativo' : 'desligado na home',
                    ),
                    _Check(
                      ok: _hits > 0,
                      label: '5. Toque chega DENTRO deste app',
                      detail: _hits > 0
                          ? 'sim ($_hits ok / $_misses falha)'
                          : 'ainda não testado ($_misses falha)',
                    ),
                    _Check(
                      ok: false,
                      warn: true,
                      label: '6. Toque em OUTRO app (FC Mobile)',
                      detail:
                          'o iOS normalmente bloqueia — por isso o jogo não reage',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _verdict,
                      style: const TextStyle(height: 1.35),
                    ),
                    if (_lastNative != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Nativo: $_lastNative',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Dispatch count: ${inj['dispatchCount'] ?? 0}'
                      '${(inj['lastError'] as String?)?.isNotEmpty == true ? ' · err: ${inj['lastError']}' : ''}',
                      style: const TextStyle(fontSize: 12, color: Colors.white54),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      pressed.isEmpty
                          ? 'Botões do controle agora: nenhum'
                          : 'Botões do controle agora: ${pressed.join(', ')}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 4,
                child: Column(
                  children: [
                    Expanded(
                      child: Listener(
                        onPointerDown: _onPointerDown,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          key: _targetKey,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: _targetColor,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white24, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'ALVO\n\nNão toque com o dedo.\nUse o botão abaixo\npara disparar toque sintético.',
                              textAlign: TextAlign.center,
                              style: TextStyle(height: 1.35),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _runInjectionTest,
                        child: const Text('Testar injeção no alvo'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Se o alvo ficar verde sozinho = injeção OK neste app.\n'
                      'Vermelho = bloqueado até aqui (FC Mobile também falha).',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.white54),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.ok,
    required this.label,
    required this.detail,
    this.warn = false,
  });

  final bool ok;
  final bool warn;
  final String label;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final color = warn
        ? Colors.orangeAccent
        : (ok ? Colors.greenAccent : Colors.white38);
    final icon = warn
        ? Icons.info_outline
        : (ok ? Icons.check_circle : Icons.cancel_outlined);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label),
      subtitle: Text(detail),
    );
  }
}
