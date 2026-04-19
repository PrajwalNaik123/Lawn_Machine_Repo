import 'dart:async';
import 'package:flutter/material.dart';
import 'api_service.dart';

// ════════════════════════════════════════════════════════════════════════════
//  LOGS SCREEN — obstacle events, battery log, session stats
// ════════════════════════════════════════════════════════════════════════════

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  final ApiService _api = ApiService.instance;
  List<ObstacleEvent> _events = [];
  RobotStatus _status = RobotStatus.disconnected();
  Timer? _pollTimer;
  bool _loading = true;

  // Simulated session log entries (will be replaced by real Flask /logs data)
  final List<Map<String, String>> _sessionLog = [
    {'time': '09:41:02', 'event': 'Robot connected',       'type': 'ok'},
    {'time': '09:41:15', 'event': 'Blade ON',              'type': 'ok'},
    {'time': '09:43:07', 'event': 'Obstacle detected',     'type': 'warn'},
    {'time': '09:43:08', 'event': 'Auto-stop triggered',   'type': 'err'},
    {'time': '09:43:12', 'event': 'Path resumed',          'type': 'ok'},
    {'time': '09:51:34', 'event': 'Obstacle detected',     'type': 'warn'},
    {'time': '09:51:35', 'event': 'Auto-stop triggered',   'type': 'err'},
    {'time': '09:51:40', 'event': 'Path resumed',          'type': 'ok'},
    {'time': '10:02:11', 'event': 'Battery below 30%',     'type': 'warn'},
    {'time': '10:02:12', 'event': 'Speed reduced',         'type': 'warn'},
  ];

  @override
  void initState() {
    super.initState();
    _loadLogs();
    _pollTimer = _api.startPolling(
      interval: const Duration(seconds: 3),
      onStatus: (s) => setState(() => _status = s),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    final events = await _api.getObstacleLogs();
    if (mounted) setState(() { _events = events; _loading = false; });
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
                    _statsRow(),
                    const SizedBox(height: 14),
                    _sectionLabel('Obstacle events'),
                    const SizedBox(height: 6),
                    _obstacleList(),
                    const SizedBox(height: 14),
                    _sectionLabel('Session activity'),
                    const SizedBox(height: 6),
                    _sessionLogList(),
                    const SizedBox(height: 14),
                    _sectionLabel('Battery log'),
                    const SizedBox(height: 6),
                    _batteryLog(),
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
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text('Logs & alerts',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500,
                color: Color(0xFFF1F5F9))),
        TextButton.icon(
          onPressed: () { setState(() { _sessionLog.clear(); _events.clear(); }); },
          icon: const Icon(Icons.delete_outline, size: 14),
          label: const Text('Clear', style: TextStyle(fontSize: 12)),
        ),
      ],
    ),
  );

  Widget _sectionLabel(String text) => Text(text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
          color: Color(0xFF6B7280), letterSpacing: 0.8));

  Widget _statsRow() {
    final stops = _sessionLog.where((e) => e['type'] == 'err').length;
    return Row(
      children: [
        Expanded(child: _statCard('Obstacle stops', '$stops', const Color(0xFFE24B4A))),
        const SizedBox(width: 10),
        Expanded(child: _statCard('Events total', '${_sessionLog.length}', const Color(0xFF534AB7))),
        const SizedBox(width: 10),
        Expanded(child: _statCard('Battery', '${_status.batteryPct.toStringAsFixed(0)}%',
            _status.batteryPct > 40 ? const Color(0xFF1D9E75) : const Color(0xFFEF9F27))),
      ],
    );
  }

  Widget _statCard(String label, String value, Color color) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF1E2130),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF2A2D3A)),
    ),
    child: Column(children: [
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: color)),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFF6B7280)),
          textAlign: TextAlign.center),
    ]),
  );

  Widget _obstacleList() => Container(
    decoration: BoxDecoration(
      color: const Color(0xFF0D0F14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF2A2D3A)),
    ),
    child: _loading
        ? const Padding(padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()))
        : _events.isEmpty
        ? const Padding(padding: EdgeInsets.all(16),
            child: Center(child: Text('No obstacle events yet',
                style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)))))
        : ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _events.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: Color(0xFF1A1D27)),
            itemBuilder: (_, i) {
              final e = _events[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  Text(e.timeFormatted,
                      style: const TextStyle(fontSize: 10, color: Color(0xFF378ADD),
                          fontFamily: 'monospace')),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Obstacle — conf ${e.confidence.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFFEF9F27)))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2D1515),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(e.action,
                        style: const TextStyle(fontSize: 10, color: Color(0xFFE24B4A))),
                  ),
                ]),
              );
            },
          ),
  );

  Widget _sessionLogList() => Container(
    decoration: BoxDecoration(
      color: const Color(0xFF0D0F14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF2A2D3A)),
    ),
    child: ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _sessionLog.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Color(0xFF1A1D27)),
      itemBuilder: (_, i) {
        final e = _sessionLog[i];
        final color = e['type'] == 'ok'
            ? const Color(0xFF1D9E75)
            : e['type'] == 'warn'
                ? const Color(0xFFEF9F27)
                : const Color(0xFFE24B4A);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Text(e['time']!,
                style: const TextStyle(fontSize: 10, color: Color(0xFF378ADD),
                    fontFamily: 'monospace')),
            const SizedBox(width: 10),
            Container(width: 6, height: 6, decoration:
                BoxDecoration(shape: BoxShape.circle, color: color)),
            const SizedBox(width: 8),
            Text(e['event']!,
                style: TextStyle(fontSize: 11, color: color)),
          ]),
        );
      },
    ),
  );

  Widget _batteryLog() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF1E2130),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF2A2D3A)),
    ),
    child: Column(
      children: [
        {'time': '09:40', 'pct': 90, 'note': 'Session started'},
        {'time': '09:51', 'pct': 85, 'note': 'Solar +14W'},
        {'time': '10:00', 'pct': 78, 'note': 'Solar +12W'},
        {'time': '10:10', 'pct': 65, 'note': 'Cloudy — solar reduced'},
        {'time': '10:20', 'pct': 52, 'note': 'Normal discharge'},
        {'time': '10:30', 'pct': 38, 'note': 'Speed reduced (< 40%)'},
      ].map((row) {
        final pct = row['pct'] as int;
        final color = pct > 40
            ? const Color(0xFF1D9E75)
            : pct > 20
                ? const Color(0xFFEF9F27)
                : const Color(0xFFE24B4A);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Text(row['time'] as String,
                style: const TextStyle(fontSize: 10, color: Color(0xFF378ADD),
                    fontFamily: 'monospace')),
            const SizedBox(width: 10),
            SizedBox(
              width: 36,
              child: Text('$pct%',
                  style: TextStyle(fontSize: 11, color: color,
                      fontWeight: FontWeight.w500)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: pct / 100,
                  minHeight: 4,
                  backgroundColor: const Color(0xFF2A2D3A),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(row['note'] as String,
                style: const TextStyle(fontSize: 10, color: Color(0xFF6B7280))),
          ]),
        );
      }).toList(),
    ),
  );
}