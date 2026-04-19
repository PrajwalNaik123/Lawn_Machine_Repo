import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ════════════════════════════════════════════════════════════════════════════
//  GRASSBOT API SERVICE
//  Handles all HTTP communication between Flutter app and Flask laptop server
//  Usage: ApiService.sendCommand('F')   → sends Forward command to Arduino
//         ApiService.getStatus()        → gets battery, solar, motor data
//         ApiService.getCameraUrl()     → returns MJPEG stream URL
// ════════════════════════════════════════════════════════════════════════════

// ─── Robot Status Model ──────────────────────────────────────────────────────
class RobotStatus {
  final double batteryPct;
  final double solarW;
  final String motorStatus;  // idle | fwd | bck | left | right | stopped
  final bool bladeOn;
  final bool obstacleDetected;
  final int cellsCovered;
  final int totalCells;
  final int uptimeSeconds;
  final bool connected;
  final String errorMessage;

  const RobotStatus({
    required this.batteryPct,
    required this.solarW,
    required this.motorStatus,
    required this.bladeOn,
    required this.obstacleDetected,
    required this.cellsCovered,
    required this.totalCells,
    required this.uptimeSeconds,
    required this.connected,
    this.errorMessage = '',
  });

  // Empty/disconnected state
  factory RobotStatus.disconnected() => const RobotStatus(
        batteryPct: 0,
        solarW: 0,
        motorStatus: 'idle',
        bladeOn: false,
        obstacleDetected: false,
        cellsCovered: 0,
        totalCells: 300,
        uptimeSeconds: 0,
        connected: false,
        errorMessage: 'Robot not connected',
      );

  // Parse JSON from Flask /status endpoint
  factory RobotStatus.fromJson(Map<String, dynamic> j) => RobotStatus(
        batteryPct: (j['battery_pct'] ?? 0).toDouble(),
        solarW: (j['solar_w'] ?? 0).toDouble(),
        motorStatus: j['motor_status'] ?? 'idle',
        bladeOn: j['blade_on'] ?? false,
        obstacleDetected: j['obstacle_detected'] ?? false,
        cellsCovered: j['cells_covered'] ?? 0,
        totalCells: j['total_cells'] ?? 300,
        uptimeSeconds: j['uptime_s'] ?? 0,
        connected: true,
      );

  // Coverage percentage 0.0 – 1.0
  double get coverageFraction =>
      totalCells > 0 ? (cellsCovered / totalCells).clamp(0.0, 1.0) : 0.0;

  // Uptime as formatted string e.g. "4m 32s"
  String get uptimeFormatted {
    final m = uptimeSeconds ~/ 60;
    final s = uptimeSeconds % 60;
    return m > 0 ? '${m}m ${s}s' : '${s}s';
  }

  @override
  String toString() =>
      'RobotStatus(batt:$batteryPct%, solar:${solarW}W, motor:$motorStatus, '
      'blade:$bladeOn, obstacle:$obstacleDetected, '
      'coverage:$cellsCovered/$totalCells, connected:$connected)';
}

// ─── Obstacle Event Model ────────────────────────────────────────────────────
class ObstacleEvent {
  final DateTime time;
  final double confidence;
  final String action; // stopped | rerouted

  const ObstacleEvent({
    required this.time,
    required this.confidence,
    required this.action,
  });

  factory ObstacleEvent.fromJson(Map<String, dynamic> j) => ObstacleEvent(
        time: DateTime.tryParse(j['timestamp'] ?? '') ?? DateTime.now(),
        confidence: (j['confidence'] ?? 0.0).toDouble(),
        action: j['action_taken'] ?? 'stopped',
      );

  String get timeFormatted =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:'
      '${time.second.toString().padLeft(2, '0')}';
}

// ─── Command Result Model ────────────────────────────────────────────────────
class CommandResult {
  final bool success;
  final String command;
  final String message;
  final int statusCode;

  const CommandResult({
    required this.success,
    required this.command,
    required this.message,
    required this.statusCode,
  });

  factory CommandResult.success(String cmd) => CommandResult(
        success: true,
        command: cmd,
        message: 'Command sent successfully',
        statusCode: 200,
      );

  factory CommandResult.failure(String cmd, String msg, [int code = 0]) =>
      CommandResult(
        success: false,
        command: cmd,
        message: msg,
        statusCode: code,
      );
}

// ════════════════════════════════════════════════════════════════════════════
//  MAIN API SERVICE CLASS
// ════════════════════════════════════════════════════════════════════════════
class ApiService {
  // ── Singleton ──────────────────────────────────────────────────────────────
  ApiService._();
  static final ApiService instance = ApiService._();
  factory ApiService() => instance;

  // ── Config ─────────────────────────────────────────────────────────────────
  static const String _defaultIp   = '192.168.1.5'; // change to your laptop IP
  static const int    _defaultPort = 5000;
  static const Duration _timeout   = Duration(seconds: 3);
  static const Duration _fastTimeout = Duration(seconds: 1); // for commands

  // ── State ──────────────────────────────────────────────────────────────────
  String _ip   = _defaultIp;
  int    _port = _defaultPort;
  int    _commandsSent    = 0;
  int    _commandsFailed  = 0;
  DateTime? _lastSuccessTime;

  // ── Getters ────────────────────────────────────────────────────────────────
  String get ip   => _ip;
  int    get port => _port;
  String get baseUrl => 'http://$_ip:$_port';
  String get cameraUrl => '$baseUrl/video';
  int    get commandsSent   => _commandsSent;
  int    get commandsFailed => _commandsFailed;
  DateTime? get lastSuccessTime => _lastSuccessTime;

  // ════════════════════════════════════════════════════════════════════════
  //  SETTINGS — save/load laptop IP from device storage
  // ════════════════════════════════════════════════════════════════════════

  /// Load saved IP from SharedPreferences (called on app start)
  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _ip   = prefs.getString('robot_ip')   ?? _defaultIp;
    _port = prefs.getInt('robot_port')    ?? _defaultPort;
  }

  /// Save IP and port to SharedPreferences
  Future<void> saveSettings({required String ip, int port = 5000}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('robot_ip', ip);
    await prefs.setInt('robot_port', port);
    _ip   = ip;
    _port = port;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  CONNECTION TEST
  // ════════════════════════════════════════════════════════════════════════

  /// Ping the Flask server — returns true if reachable
  Future<bool> testConnection() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/status'))
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ROBOT STATUS
  // ════════════════════════════════════════════════════════════════════════

  /// Fetch current robot status from Flask /status endpoint
  /// Returns RobotStatus.disconnected() on any error
  Future<RobotStatus> getStatus() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/status'))
          .timeout(_timeout);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _lastSuccessTime = DateTime.now();
        return RobotStatus.fromJson(data);
      }
      return RobotStatus.disconnected();
    } on TimeoutException {
      return RobotStatus.disconnected();
    } catch (_) {
      return RobotStatus.disconnected();
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  COMMANDS — send movement and blade commands to Arduino via Flask
  // ════════════════════════════════════════════════════════════════════════

  // ── Available commands ─────────────────────────────────────────────────
  //   'F'           → Forward
  //   'B'           → Backward
  //   'L'           → Turn Left
  //   'R'           → Turn Right
  //   'S'           → Stop
  //   'C'           → Blade ON
  //   'X'           → Blade OFF
  //   'AUTO_START'  → Start auto grid navigation
  //   'AUTO_STOP'   → Stop auto navigation
  //   'EMERGENCY'   → Emergency stop (blade + motors)

  /// Send a single character command to the robot
  /// Flask forwards this as a serial byte to Arduino
  Future<CommandResult> sendCommand(String cmd) async {
    _commandsSent++;
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/command/$cmd'))
          .timeout(_fastTimeout);

      if (res.statusCode == 200) {
        _lastSuccessTime = DateTime.now();
        return CommandResult.success(cmd);
      }
      _commandsFailed++;
      return CommandResult.failure(cmd, 'Server error', res.statusCode);
    } on TimeoutException {
      _commandsFailed++;
      return CommandResult.failure(cmd, 'Command timed out — robot may be busy');
    } catch (e) {
      _commandsFailed++;
      return CommandResult.failure(cmd, e.toString());
    }
  }

  // ── Convenience movement methods ───────────────────────────────────────
  Future<CommandResult> moveForward()  => sendCommand('F');
  Future<CommandResult> moveBackward() => sendCommand('B');
  Future<CommandResult> turnLeft()     => sendCommand('L');
  Future<CommandResult> turnRight()    => sendCommand('R');
  Future<CommandResult> stop()         => sendCommand('S');

  // ── Blade control ──────────────────────────────────────────────────────
  Future<CommandResult> bladeOn()      => sendCommand('C');
  Future<CommandResult> bladeOff()     => sendCommand('X');

  // ── Auto mode ──────────────────────────────────────────────────────────
  Future<CommandResult> startAuto()    => sendCommand('AUTO_START');
  Future<CommandResult> stopAuto()     => sendCommand('AUTO_STOP');

  // ── Emergency stop — sends STOP + blade off together ──────────────────
  Future<void> emergencyStop() async {
    await sendCommand('EMERGENCY'); // single command Flask handles both
    await sendCommand('S');         // belt-and-suspenders: also send stop
    await sendCommand('X');         // and blade off
  }

  // ── Speed control ──────────────────────────────────────────────────────
  /// Send speed value 0–255 to Arduino via Flask
  Future<CommandResult> setSpeed(int pwmValue) async {
    final speed = pwmValue.clamp(0, 255);
    return sendCommand('SPEED_$speed');
  }

  // ════════════════════════════════════════════════════════════════════════
  //  OBSTACLE LOG
  // ════════════════════════════════════════════════════════════════════════

  /// Fetch list of obstacle detection events from Flask /logs endpoint
  Future<List<ObstacleEvent>> getObstacleLogs() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/logs'))
          .timeout(_timeout);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final logs = data['logs'] as List<dynamic>? ?? [];
        return logs
            .map((e) => ObstacleEvent.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  CAMERA
  // ════════════════════════════════════════════════════════════════════════

  /// Returns the MJPEG stream URL for Image.network() widget
  String getCameraStreamUrl() => cameraUrl;

  // ════════════════════════════════════════════════════════════════════════
  //  POLLING HELPER
  // ════════════════════════════════════════════════════════════════════════

  /// Creates a periodic timer that polls robot status
  /// Use this in initState() and cancel in dispose()
  ///
  /// Example:
  ///   _timer = ApiService.instance.startPolling(
  ///     interval: Duration(seconds: 2),
  ///     onStatus: (s) => setState(() => _status = s),
  ///   );
  Timer startPolling({
    Duration interval = const Duration(seconds: 2),
    required void Function(RobotStatus) onStatus,
  }) {
    return Timer.periodic(interval, (_) async {
      final status = await getStatus();
      onStatus(status);
    });
  }

  // ════════════════════════════════════════════════════════════════════════
  //  DIAGNOSTICS
  // ════════════════════════════════════════════════════════════════════════

  /// Returns a summary map for the Settings screen
  Map<String, String> getDiagnostics() => {
        'Laptop IP': _ip,
        'Port': '$_port',
        'Base URL': baseUrl,
        'Camera URL': cameraUrl,
        'Commands sent': '$_commandsSent',
        'Commands failed': '$_commandsFailed',
        'Success rate': _commandsSent > 0
            ? '${((_commandsSent - _commandsFailed) / _commandsSent * 100).toStringAsFixed(0)}%'
            : 'N/A',
        'Last contact': _lastSuccessTime != null
            ? '${DateTime.now().difference(_lastSuccessTime!).inSeconds}s ago'
            : 'Never',
      };

  /// Reset command counters
  void resetCounters() {
    _commandsSent = 0;
    _commandsFailed = 0;
  }
}