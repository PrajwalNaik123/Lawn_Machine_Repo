import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// ─── Config ────────────────────────────────────────────────────────────────
// Change this to your laptop's WiFi IP address
const String laptopIp = '192.168.1.5';
const String baseUrl = 'http://$laptopIp:5000';

// ─── Data model ────────────────────────────────────────────────────────────
class RobotStatus {
  final double batteryPct;
  final double solarW;
  final String motorStatus;
  final bool bladeOn;
  final bool obstacleDetected;
  final int cellsCovered;
  final int totalCells;
  final bool connected;

  RobotStatus({
    required this.batteryPct,
    required this.solarW,
    required this.motorStatus,
    required this.bladeOn,
    required this.obstacleDetected,
    required this.cellsCovered,
    required this.totalCells,
    required this.connected,
  });

  // Default values shown before first server response
  factory RobotStatus.empty() => RobotStatus(
        batteryPct: 0,
        solarW: 0,
        motorStatus: 'idle',
        bladeOn: false,
        obstacleDetected: false,
        cellsCovered: 0,
        totalCells: 300,
        connected: false,
      );

  factory RobotStatus.fromJson(Map<String, dynamic> j) => RobotStatus(
        batteryPct: (j['battery_pct'] ?? 0).toDouble(),
        solarW: (j['solar_w'] ?? 0).toDouble(),
        motorStatus: j['motor_status'] ?? 'idle',
        bladeOn: j['blade_on'] ?? false,
        obstacleDetected: j['obstacle_detected'] ?? false,
        cellsCovered: j['cells_covered'] ?? 0,
        totalCells: j['total_cells'] ?? 300,
        connected: true,
      );
}

// ─── Home Screen ───────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  RobotStatus _status = RobotStatus.empty();
  bool _isAutoMode = false;
  bool _cameraError = false;
  Timer? _pollTimer;

  // Obstacle event log
  final List<Map<String, String>> _log = [];

  @override
  void initState() {
    super.initState();
    _fetchStatus(); // fetch immediately on load
    // Poll server every 2 seconds
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _fetchStatus());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchStatus() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/status'))
          .timeout(const Duration(seconds: 2));
      if (res.statusCode == 200) {
        final newStatus = RobotStatus.fromJson(jsonDecode(res.body));
        if (newStatus.obstacleDetected && !_status.obstacleDetected) {
          // New obstacle — add to log
          _log.insert(0, {
            'time': TimeOfDay.now().format(context),
            'event': 'Obstacle detected — auto stopped',
          });
          if (_log.length > 20) _log.removeLast();
        }
        setState(() => _status = newStatus);
      }
    } catch (_) {
      // Server unreachable — mark disconnected
      setState(() => _status = RobotStatus.empty());
    }
  }

  Future<void> _sendCommand(String cmd) async {
    try {
      await http
          .get(Uri.parse('$baseUrl/command/$cmd'))
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111318),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatusCards(),
                    const SizedBox(height: 14),
                    _buildCameraFeed(),
                    const SizedBox(height: 14),
                    _buildModeToggle(),
                    const SizedBox(height: 14),
                    _buildCoverageBar(),
                    const SizedBox(height: 14),
                    _buildObstacleAlert(),
                    const SizedBox(height: 14),
                    _buildActivityLog(),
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

  // ── Top bar ───────────────────────────────────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF1A1D27),
        border: Border(bottom: BorderSide(color: Color(0xFF2A2D3A))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'GrassBot',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Color(0xFFF1F5F9),
            ),
          ),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _status.connected
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFFE24B4A),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _status.connected ? 'Connected · $laptopIp' : 'Disconnected',
                style: TextStyle(
                  fontSize: 11,
                  color: _status.connected
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFFE24B4A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Status cards ──────────────────────────────────────────────────────────
  Widget _buildStatusCards() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _statCard(
              label: 'Battery',
              value: '${_status.batteryPct.toStringAsFixed(0)}%',
              barValue: _status.batteryPct / 100,
              barColor: _batteryColor(_status.batteryPct),
            )),
            const SizedBox(width: 10),
            Expanded(child: _statCard(
              label: 'Solar input',
              value: '${_status.solarW.toStringAsFixed(1)} W',
              barValue: _status.solarW / 20, // max 20W panel
              barColor: const Color(0xFFEF9F27),
            )),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _motorCard()),
            const SizedBox(width: 10),
            Expanded(child: _statCard(
              label: 'Coverage',
              value: _status.totalCells > 0
                  ? '${(_status.cellsCovered / _status.totalCells * 100).toStringAsFixed(0)}%'
                  : '0%',
              barValue: _status.totalCells > 0
                  ? _status.cellsCovered / _status.totalCells
                  : 0,
              barColor: const Color(0xFF534AB7),
            )),
          ],
        ),
      ],
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    required double barValue,
    required Color barColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2D3A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFF1F5F9))),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: barValue.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: const Color(0xFF2A2D3A),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _motorCard() {
    final color = _motorColor(_status.motorStatus);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2D3A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Motor',
              style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
          const SizedBox(height: 4),
          Text(
            _status.motorStatus.toUpperCase(),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w500, color: color),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 6, height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle, color: color),
              ),
              const SizedBox(width: 5),
              Text(
                _status.bladeOn ? 'Blade ON' : 'Blade OFF',
                style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Camera feed ───────────────────────────────────────────────────────────
  Widget _buildCameraFeed() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Live camera',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF6B7280),
                letterSpacing: 0.8)),
        const SizedBox(height: 6),
        Container(
          height: 200,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF0D0F14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF2A2D3A)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _status.connected && !_cameraError
                ? Stack(
                    children: [
                      Image.network(
                        '$baseUrl/video',
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        errorBuilder: (_, __, ___) {
                          _cameraError = true;
                          return _cameraPlaceholder('Camera stream unavailable');
                        },
                      ),
                      // LIVE badge overlay
                      Positioned(
                        top: 10, left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE24B4A),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.circle,
                                  size: 6, color: Colors.white),
                              SizedBox(width: 4),
                              Text('LIVE',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ),
                      // Obstacle warning overlay
                      if (_status.obstacleDetected)
                        Positioned(
                          bottom: 10, left: 10, right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE24B4A).withOpacity(0.9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    color: Colors.white, size: 16),
                                SizedBox(width: 6),
                                Text('Obstacle detected — stopped',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  )
                : _cameraPlaceholder(
                    _status.connected
                        ? 'Camera stream error'
                        : 'Robot not connected'),
          ),
        ),
      ],
    );
  }

  Widget _cameraPlaceholder(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.videocam_off_rounded,
              color: Color(0xFF378ADD), size: 32),
          const SizedBox(height: 8),
          Text(message,
              style: const TextStyle(
                  color: Color(0xFF6B7280), fontSize: 12)),
          const SizedBox(height: 4),
          Text('$baseUrl/video',
              style: const TextStyle(
                  color: Color(0xFF378ADD), fontSize: 10)),
        ],
      ),
    );
  }

  // ── Mode toggle ───────────────────────────────────────────────────────────
  Widget _buildModeToggle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Mode',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF6B7280),
                letterSpacing: 0.8)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: _modeCard(
              label: 'Manual',
              subtitle: 'D-pad control',
              icon: Icons.gamepad_outlined,
              selected: !_isAutoMode,
              onTap: () {
                setState(() => _isAutoMode = false);
                _sendCommand('S'); // stop current motion
              },
            )),
            const SizedBox(width: 10),
            Expanded(child: _modeCard(
              label: 'Auto',
              subtitle: 'Grid navigation',
              icon: Icons.auto_mode_rounded,
              selected: _isAutoMode,
              onTap: () {
                setState(() => _isAutoMode = true);
                _sendCommand('AUTO_START');
              },
            )),
          ],
        ),
      ],
    );
  }

  Widget _modeCard({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF1E1B3A)
              : const Color(0xFF1E2130),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF534AB7)
                : const Color(0xFF2A2D3A),
            width: selected ? 1.5 : 0.5,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                size: 24,
                color: selected
                    ? const Color(0xFF7F77DD)
                    : const Color(0xFF6B7280)),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: selected
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF9CA3AF))),
            const SizedBox(height: 2),
            Text(subtitle,
                style: const TextStyle(
                    fontSize: 10, color: Color(0xFF6B7280))),
          ],
        ),
      ),
    );
  }

  // ── Coverage bar ──────────────────────────────────────────────────────────
  Widget _buildCoverageBar() {
    final pct = _status.totalCells > 0
        ? (_status.cellsCovered / _status.totalCells * 100)
        : 0.0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2D3A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Lawn coverage',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF9CA3AF))),
              Text(
                '${_status.cellsCovered} / ${_status.totalCells} cells',
                style: const TextStyle(
                    fontSize: 11, color: Color(0xFF6B7280)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: const Color(0xFF2A2D3A),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(Color(0xFF534AB7)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${pct.toStringAsFixed(1)}% complete',
            style: const TextStyle(
                fontSize: 11, color: Color(0xFF534AB7)),
          ),
        ],
      ),
    );
  }

  // ── Obstacle alert ────────────────────────────────────────────────────────
  Widget _buildObstacleAlert() {
    if (!_status.obstacleDetected) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF2D1515),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE24B4A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFE24B4A), size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Obstacle detected',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFE24B4A))),
                SizedBox(height: 2),
                Text('Robot has automatically stopped',
                    style: TextStyle(
                        fontSize: 11, color: Color(0xFFF09595))),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _sendCommand('F'),
            child: const Text('Resume',
                style: TextStyle(
                    fontSize: 12, color: Color(0xFF1D9E75))),
          ),
        ],
      ),
    );
  }

  // ── Activity log ──────────────────────────────────────────────────────────
  Widget _buildActivityLog() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Activity log',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF6B7280),
                letterSpacing: 0.8)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0D0F14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF2A2D3A)),
          ),
          child: _log.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: Text('No events yet',
                        style: TextStyle(
                            fontSize: 12, color: Color(0xFF6B7280))),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _log.length.clamp(0, 8),
                  separatorBuilder: (_, __) => const Divider(
                      height: 1, color: Color(0xFF1A1D27)),
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        Text(_log[i]['time'] ?? '',
                            style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF378ADD),
                                fontFamily: 'monospace')),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(_log[i]['event'] ?? '',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF9CA3AF))),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Color _batteryColor(double pct) {
    if (pct > 40) return const Color(0xFF1D9E75);
    if (pct > 20) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }

  Color _motorColor(String status) {
    switch (status.toLowerCase()) {
      case 'fwd':
      case 'forward':
        return const Color(0xFF1D9E75);
      case 'bck':
      case 'backward':
        return const Color(0xFFEF9F27);
      case 'turning':
      case 'left':
      case 'right':
        return const Color(0xFF378ADD);
      case 'stopped':
      case 'stop':
        return const Color(0xFFE24B4A);
      default:
        return const Color(0xFF6B7280);
    }
  }
}