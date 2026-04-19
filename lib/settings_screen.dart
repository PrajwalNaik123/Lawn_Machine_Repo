import 'package:flutter/material.dart';
import 'api_service.dart';

// ════════════════════════════════════════════════════════════════════════════
//  SETTINGS SCREEN — laptop IP, safety toggles, grid config, diagnostics
// ════════════════════════════════════════════════════════════════════════════

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ApiService _api = ApiService.instance;
  final _ipController = TextEditingController();
  final _portController = TextEditingController();

  bool _connecting = false;
  bool _connected  = false;
  String _connMsg  = '';

  // Safety toggles
  bool _autoStopOnObstacle  = true;
  bool _bladeOffOnStop      = true;
  bool _lowBatteryPause     = true;
  bool _nightDetection      = false;
  int  _lowBatteryThreshold = 20;

  // Grid config
  int _gridW    = 20;
  int _gridH    = 15;
  int _cellSize = 20; // cm

  @override
  void initState() {
    super.initState();
    _ipController.text   = _api.ip;
    _portController.text = _api.port.toString();
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _testAndSave() async {
    final ip   = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 5000;

    if (ip.isEmpty) {
      setState(() { _connMsg = 'Please enter an IP address'; _connected = false; });
      return;
    }

    setState(() { _connecting = true; _connMsg = 'Connecting to $ip:$port...'; });

    await _api.saveSettings(ip: ip, port: port);
    final ok = await _api.testConnection();

    setState(() {
      _connecting = false;
      _connected  = ok;
      _connMsg    = ok
          ? 'Connected to $ip:$port'
          : 'Cannot reach $ip:$port — check WiFi and Flask server';
    });

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved — robot connected!'),
          backgroundColor: Color(0xFF1D9E75),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111318),
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionLabel('Connection'),
                    const SizedBox(height: 6),
                    _connectionCard(),
                    const SizedBox(height: 16),
                    _sectionLabel('Safety settings'),
                    const SizedBox(height: 6),
                    _safetyCard(),
                    const SizedBox(height: 16),
                    _sectionLabel('Grid configuration'),
                    const SizedBox(height: 6),
                    _gridCard(),
                    const SizedBox(height: 16),
                    _sectionLabel('Diagnostics'),
                    const SizedBox(height: 6),
                    _diagnosticsCard(),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: const BoxDecoration(
      color: Color(0xFF1A1D27),
      border: Border(bottom: BorderSide(color: Color(0xFF2A2D3A))),
    ),
    child: const Text('Settings',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500,
            color: Color(0xFFF1F5F9))),
  );

  Widget _sectionLabel(String text) => Text(text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
          color: Color(0xFF6B7280), letterSpacing: 0.8));

  Widget _card(List<Widget> children) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF1E2130),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF2A2D3A)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  // ── Connection card ───────────────────────────────────────────────────────
  Widget _connectionCard() => _card([
    const Text('Laptop WiFi IP address',
        style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
    const SizedBox(height: 8),
    TextField(
      controller: _ipController,
      keyboardType: TextInputType.number,
      style: const TextStyle(fontSize: 14, color: Color(0xFFF1F5F9),
          fontFamily: 'monospace'),
      decoration: const InputDecoration(
        hintText: '192.168.1.5',
        prefixIcon: Icon(Icons.router_outlined, size: 18),
      ),
    ),
    const SizedBox(height: 10),
    const Text('Port',
        style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
    const SizedBox(height: 8),
    TextField(
      controller: _portController,
      keyboardType: TextInputType.number,
      style: const TextStyle(fontSize: 14, color: Color(0xFFF1F5F9),
          fontFamily: 'monospace'),
      decoration: const InputDecoration(
        hintText: '5000',
        prefixIcon: Icon(Icons.numbers_rounded, size: 18),
      ),
    ),
    const SizedBox(height: 12),
    SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _connecting ? null : _testAndSave,
        icon: _connecting
            ? const SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.wifi_find_rounded, size: 16),
        label: Text(_connecting ? 'Connecting...' : 'Save & test connection'),
      ),
    ),
    if (_connMsg.isNotEmpty) ...[
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _connected
              ? const Color(0xFF0D1F0D)
              : const Color(0xFF2D1515),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _connected
                ? const Color(0xFF1D9E75)
                : const Color(0xFFE24B4A),
          ),
        ),
        child: Row(children: [
          Icon(
            _connected ? Icons.check_circle_outline : Icons.error_outline,
            size: 14,
            color: _connected
                ? const Color(0xFF1D9E75)
                : const Color(0xFFE24B4A),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(_connMsg,
              style: TextStyle(
                  fontSize: 12,
                  color: _connected
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFFE24B4A)))),
        ]),
      ),
    ],
    const SizedBox(height: 8),
    const Text(
      'Find your laptop IP: open Command Prompt → run ipconfig → look for IPv4 Address under WiFi',
      style: TextStyle(fontSize: 11, color: Color(0xFF4B4F5E), height: 1.5),
    ),
  ]);

  // ── Safety card ───────────────────────────────────────────────────────────
  Widget _safetyCard() => _card([
    _toggle(
      label: 'Auto-stop on obstacle',
      sub: 'Robot stops immediately when webcam detects obstacle',
      value: _autoStopOnObstacle,
      onChanged: (v) => setState(() => _autoStopOnObstacle = v),
    ),
    _divider(),
    _toggle(
      label: 'Blade off on stop',
      sub: 'Cutting blade turns off whenever robot stops',
      value: _bladeOffOnStop,
      onChanged: (v) => setState(() => _bladeOffOnStop = v),
    ),
    _divider(),
    _toggle(
      label: 'Low battery pause',
      sub: 'Pause mowing when battery drops below threshold',
      value: _lowBatteryPause,
      onChanged: (v) => setState(() => _lowBatteryPause = v),
    ),
    if (_lowBatteryPause) ...[
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('Pause threshold',
            style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
        Text('$_lowBatteryThreshold%',
            style: const TextStyle(fontSize: 12,
                color: Color(0xFF7F77DD), fontWeight: FontWeight.w500)),
      ]),
      Slider(
        min: 10, max: 40, divisions: 6,
        value: _lowBatteryThreshold.toDouble(),
        onChanged: (v) => setState(() => _lowBatteryThreshold = v.round()),
      ),
    ],
    _divider(),
    _toggle(
      label: 'Night detection',
      sub: 'Auto-shutdown when ambient light is too low',
      value: _nightDetection,
      onChanged: (v) => setState(() => _nightDetection = v),
    ),
  ]);

  // ── Grid config card ──────────────────────────────────────────────────────
  Widget _gridCard() => _card([
    _settingRow('Grid width',  '$_gridW cells'),
    const SizedBox(height: 6),
    Slider(min: 5, max: 40, divisions: 35, value: _gridW.toDouble(),
        onChanged: (v) => setState(() => _gridW = v.round())),
    _divider(),
    _settingRow('Grid height', '$_gridH cells'),
    const SizedBox(height: 6),
    Slider(min: 5, max: 30, divisions: 25, value: _gridH.toDouble(),
        onChanged: (v) => setState(() => _gridH = v.round())),
    _divider(),
    _settingRow('Cell size', '$_cellSize cm'),
    const SizedBox(height: 6),
    Slider(min: 10, max: 50, divisions: 8, value: _cellSize.toDouble(),
        onChanged: (v) => setState(() => _cellSize = v.round())),
    _divider(),
    _settingRow('Total area',
        '${(_gridW * _cellSize / 100).toStringAsFixed(1)} × '
        '${(_gridH * _cellSize / 100).toStringAsFixed(1)} m'),
    _settingRow('Total cells', '${ _gridW * _gridH}'),
  ]);

  // ── Diagnostics card ──────────────────────────────────────────────────────
  Widget _diagnosticsCard() {
    final diag = _api.getDiagnostics();
    return _card([
      ...diag.entries.map((e) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: _settingRow(e.key, e.value),
      )),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () {
          _api.resetCounters();
          setState(() {});
        },
        icon: const Icon(Icons.refresh_rounded, size: 14),
        label: const Text('Reset counters', style: TextStyle(fontSize: 12)),
      ),
    ]);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Widget _toggle({
    required String label,
    required String sub,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(
                fontSize: 13, color: Color(0xFFF1F5F9))),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(
                fontSize: 11, color: Color(0xFF6B7280), height: 1.4)),
          ],
        )),
        const SizedBox(width: 10),
        Switch(value: value, onChanged: onChanged),
      ]);

  Widget _settingRow(String label, String value) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
      Text(value,  style: const TextStyle(fontSize: 12, color: Color(0xFFF1F5F9),
          fontWeight: FontWeight.w500)),
    ],
  );

  Widget _divider() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 10),
    child: Divider(height: 1, color: Color(0xFF2A2D3A)),
  );
}