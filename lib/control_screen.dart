import 'dart:async';
import 'package:flutter/material.dart';
import 'api_service.dart';

// ════════════════════════════════════════════════════════════════════════════
//  CONTROL SCREEN
//  D-pad manual control + speed slider + blade toggle + auto grid navigation
// ════════════════════════════════════════════════════════════════════════════

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService.instance;

  // ── State ──────────────────────────────────────────────────────────────────
  bool _isAutoMode     = false;
  bool _bladeOn        = false;
  bool _isMoving       = false;
  double _speed        = 180;        // PWM 0–255
  String _activeBtn    = '';         // which dpad button is pressed
  String _lastCommand  = 'None';
  bool _cmdSuccess     = true;
  RobotStatus _status  = RobotStatus.disconnected();
  Timer? _pollTimer;
  Timer? _holdTimer;                 // for continuous commands on hold

  // Auto mode grid state
  bool _autoRunning    = false;
  int  _autoCells      = 0;
  int  _totalCells     = 50;         // 10×5 preview grid
  Timer? _autoTimer;

  // Tab controller for Manual / Auto
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() => _isAutoMode = _tabController.index == 1);
    });
    // Poll status every 2 seconds
    _pollTimer = _api.startPolling(
      interval: const Duration(seconds: 2),
      onStatus: (s) => setState(() {
        _status = s;
        _bladeOn = s.bladeOn;
      }),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _holdTimer?.cancel();
    _autoTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  // ════════════════════════════════════════════════════════════════════════
  //  COMMAND HELPERS
  // ════════════════════════════════════════════════════════════════════════

  Future<void> _sendCmd(String cmd) async {
    final result = await _api.sendCommand(cmd);
    if (mounted) {
      setState(() {
        _lastCommand = cmd;
        _cmdSuccess  = result.success;
      });
    }
  }

  // Called on button press-down — sends command immediately
  void _onDpadDown(String cmd, String btnId) {
    setState(() {
      _activeBtn = btnId;
      _isMoving  = (cmd != 'S');
    });
    _sendCmd(cmd);
    // Repeat command every 300ms while held
    _holdTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      _sendCmd(cmd);
    });
  }

  // Called on button release — send stop
  void _onDpadUp() {
    _holdTimer?.cancel();
    setState(() {
      _activeBtn = '';
      _isMoving  = false;
    });
    _sendCmd('S');
  }

  // Emergency stop — stops motors + blade
  Future<void> _emergencyStop() async {
    _holdTimer?.cancel();
    _autoTimer?.cancel();
    setState(() {
      _activeBtn   = '';
      _isMoving    = false;
      _autoRunning = false;
      _bladeOn     = false;
    });
    await _api.emergencyStop();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Emergency stop activated'),
          backgroundColor: Color(0xFFE24B4A),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  // Blade toggle
  Future<void> _toggleBlade() async {
    final newState = !_bladeOn;
    setState(() => _bladeOn = newState);
    final result = newState ? await _api.bladeOn() : await _api.bladeOff();
    if (!result.success && mounted) {
      setState(() => _bladeOn = !newState); // revert on failure
    }
  }

  // Speed change — also sends updated speed to robot
  void _onSpeedChanged(double val) {
    setState(() => _speed = val);
    _api.setSpeed(val.round());
  }

  // ── Auto mode ──────────────────────────────────────────────────────────────
  void _startAuto() {
    if (_autoRunning) return;
    setState(() {
      _autoRunning = true;
      _autoCells   = 0;
    });
    _api.startAuto();
    // Simulate grid fill progress (real progress comes from _status.cellsCovered)
    _autoTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      setState(() {
        if (_autoCells < _totalCells) {
          _autoCells++;
        } else {
          _stopAuto();
        }
      });
    });
  }

  void _stopAuto() {
    _autoTimer?.cancel();
    setState(() => _autoRunning = false);
    _api.stopAuto();
  }

  // ════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111318),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            _buildStatusStrip(),
            _buildTabBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildManualTab(),
                  _buildAutoTab(),
                ],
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
          const Text('Control',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFFF1F5F9))),
          // Last command indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _cmdSuccess
                  ? const Color(0xFF0D1F0D)
                  : const Color(0xFF2D1515),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _cmdSuccess
                    ? const Color(0xFF1D9E75)
                    : const Color(0xFFE24B4A),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _cmdSuccess ? Icons.check_circle_outline : Icons.error_outline,
                  size: 12,
                  color: _cmdSuccess
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFFE24B4A),
                ),
                const SizedBox(width: 5),
                Text(
                  _lastCommand == 'None' ? 'Ready' : 'Sent: $_lastCommand',
                  style: TextStyle(
                    fontSize: 11,
                    color: _cmdSuccess
                        ? const Color(0xFF1D9E75)
                        : const Color(0xFFE24B4A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Status strip ──────────────────────────────────────────────────────────
  Widget _buildStatusStrip() {
    return Container(
      color: const Color(0xFF161920),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _stripItem(
              Icons.battery_charging_full,
              '${_status.batteryPct.toStringAsFixed(0)}%',
              _batteryColor(_status.batteryPct)),
          _stripDivider(),
          _stripItem(
              Icons.wb_sunny_outlined,
              '${_status.solarW.toStringAsFixed(1)}W',
              const Color(0xFFEF9F27)),
          _stripDivider(),
          _stripItem(
              Icons.electric_bolt_outlined,
              _status.motorStatus.toUpperCase(),
              _motorColor(_status.motorStatus)),
          _stripDivider(),
          _stripItem(
              Icons.content_cut,
              _bladeOn ? 'Blade ON' : 'Blade OFF',
              _bladeOn ? const Color(0xFF1D9E75) : const Color(0xFF6B7280)),
          const Spacer(),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _status.connected
                  ? const Color(0xFF1D9E75)
                  : const Color(0xFFE24B4A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stripItem(IconData icon, String label, Color color) => Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w500)),
        ],
      );

  Widget _stripDivider() => Container(
        width: 1,
        height: 14,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        color: const Color(0xFF2A2D3A),
      );

  // ── Tab bar ───────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      color: const Color(0xFF1A1D27),
      child: TabBar(
        controller: _tabController,
        indicatorColor: const Color(0xFF534AB7),
        indicatorWeight: 2,
        labelColor: const Color(0xFF7F77DD),
        unselectedLabelColor: const Color(0xFF6B7280),
        labelStyle: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.w500),
        tabs: const [
          Tab(text: 'Manual control'),
          Tab(text: 'Auto mode'),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  MANUAL TAB
  // ════════════════════════════════════════════════════════════════════════

  Widget _buildManualTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildDpad(),
          const SizedBox(height: 20),
          _buildSpeedSlider(),
          const SizedBox(height: 16),
          _buildBladeAndStop(),
          const SizedBox(height: 16),
          _buildObstacleWarning(),
        ],
      ),
    );
  }

  // ── D-pad ─────────────────────────────────────────────────────────────────
  Widget _buildDpad() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Direction',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF6B7280),
                    letterSpacing: 0.8)),
            Text(
              _isMoving ? 'Moving...' : 'Stopped',
              style: TextStyle(
                  fontSize: 11,
                  color: _isMoving
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFF6B7280)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Forward
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _dpadBtn(
              icon: Icons.keyboard_arrow_up_rounded,
              btnId: 'F',
              cmd: 'F',
              size: 70,
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16)),
            ),
          ],
        ),
        // Left / Stop / Right
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _dpadBtn(
              icon: Icons.keyboard_arrow_left_rounded,
              btnId: 'L',
              cmd: 'L',
              size: 70,
              borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(16)),
            ),
            _dpadCenter(),
            _dpadBtn(
              icon: Icons.keyboard_arrow_right_rounded,
              btnId: 'R',
              cmd: 'R',
              size: 70,
              borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(16)),
            ),
          ],
        ),
        // Backward
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _dpadBtn(
              icon: Icons.keyboard_arrow_down_rounded,
              btnId: 'B',
              cmd: 'B',
              size: 70,
              borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(16)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Hold button to keep moving · Release to stop',
          style: const TextStyle(fontSize: 11, color: Color(0xFF4B4F5E)),
        ),
      ],
    );
  }

  Widget _dpadBtn({
    required IconData icon,
    required String btnId,
    required String cmd,
    required double size,
    required BorderRadius borderRadius,
  }) {
    final isActive = _activeBtn == btnId;
    return GestureDetector(
      onTapDown: (_) => _onDpadDown(cmd, btnId),
      onTapUp: (_) => _onDpadUp(),
      onTapCancel: _onDpadUp,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFF534AB7)
              : const Color(0xFF1E2130),
          borderRadius: borderRadius,
          border: Border.all(
            color: isActive
                ? const Color(0xFF7F77DD)
                : const Color(0xFF2A2D3A),
          ),
        ),
        child: Icon(
          icon,
          size: 32,
          color: isActive
              ? Colors.white
              : const Color(0xFF9CA3AF),
        ),
      ),
    );
  }

  Widget _dpadCenter() {
    return GestureDetector(
      onTap: () => _sendCmd('S'),
      child: Container(
        width: 70,
        height: 70,
        color: const Color(0xFF161920),
        child: const Icon(
          Icons.stop_rounded,
          size: 28,
          color: Color(0xFF4B4F5E),
        ),
      ),
    );
  }

  // ── Speed slider ──────────────────────────────────────────────────────────
  Widget _buildSpeedSlider() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2D3A)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Motor speed',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF9CA3AF))),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1B3A),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_speed.round()} / 255 PWM',
                  style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF7F77DD),
                      fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Slow',
                  style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: const Color(0xFF534AB7),
                    inactiveTrackColor: const Color(0xFF2A2D3A),
                    thumbColor: const Color(0xFF7F77DD),
                    overlayColor: const Color(0xFF534AB7).withOpacity(0.2),
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 10),
                  ),
                  child: Slider(
                    min: 60,
                    max: 255,
                    value: _speed,
                    divisions: 39,
                    onChanged: _onSpeedChanged,
                  ),
                ),
              ),
              const Text('Fast',
                  style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
            ],
          ),
          // Speed presets
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _speedPreset('Slow', 80),
              _speedPreset('Med', 150),
              _speedPreset('Fast', 200),
              _speedPreset('Max', 255),
            ],
          ),
        ],
      ),
    );
  }

  Widget _speedPreset(String label, int value) {
    final isActive = _speed.round() == value;
    return GestureDetector(
      onTap: () => _onSpeedChanged(value.toDouble()),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFF1E1B3A)
              : const Color(0xFF161920),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive
                ? const Color(0xFF534AB7)
                : const Color(0xFF2A2D3A),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
              fontSize: 11,
              color: isActive
                  ? const Color(0xFF7F77DD)
                  : const Color(0xFF6B7280),
              fontWeight: isActive ? FontWeight.w500 : FontWeight.normal),
        ),
      ),
    );
  }

  // ── Blade toggle + emergency stop ─────────────────────────────────────────
  Widget _buildBladeAndStop() {
    return Row(
      children: [
        // Blade toggle
        Expanded(
          child: GestureDetector(
            onTap: _toggleBlade,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: _bladeOn
                    ? const Color(0xFF0D1F0D)
                    : const Color(0xFF1E2130),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _bladeOn
                      ? const Color(0xFF1D9E75)
                      : const Color(0xFF2A2D3A),
                  width: _bladeOn ? 1.5 : 0.5,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.content_cut_rounded,
                    size: 24,
                    color: _bladeOn
                        ? const Color(0xFF1D9E75)
                        : const Color(0xFF6B7280),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _bladeOn ? 'Blade ON' : 'Blade OFF',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: _bladeOn
                            ? const Color(0xFF1D9E75)
                            : const Color(0xFF9CA3AF)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _bladeOn ? 'Tap to turn off' : 'Tap to turn on',
                    style: const TextStyle(
                        fontSize: 10, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Emergency stop
        Expanded(
          child: GestureDetector(
            onTap: _emergencyStop,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF2D1515),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: const Color(0xFFE24B4A), width: 1.5),
              ),
              child: const Column(
                children: [
                  Icon(Icons.emergency_rounded,
                      size: 24, color: Color(0xFFE24B4A)),
                  SizedBox(height: 6),
                  Text('Emergency',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFE24B4A))),
                  SizedBox(height: 2),
                  Text('Stop everything',
                      style: TextStyle(
                          fontSize: 10, color: Color(0xFFF09595))),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Obstacle warning ──────────────────────────────────────────────────────
  Widget _buildObstacleWarning() {
    if (!_status.obstacleDetected) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF2D1515),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE24B4A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFE24B4A), size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Obstacle detected — robot stopped',
                style: TextStyle(
                    fontSize: 12, color: Color(0xFFE24B4A))),
          ),
          TextButton(
            onPressed: () => _sendCmd('F'),
            child: const Text('Resume',
                style: TextStyle(
                    fontSize: 12, color: Color(0xFF1D9E75))),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  AUTO TAB
  // ════════════════════════════════════════════════════════════════════════

  Widget _buildAutoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildAutoStatusCard(),
          const SizedBox(height: 14),
          _buildGridPreview(),
          const SizedBox(height: 14),
          _buildAutoControls(),
          const SizedBox(height: 14),
          _buildAutoStats(),
        ],
      ),
    );
  }

  Widget _buildAutoStatusCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _autoRunning
            ? const Color(0xFF0D1F0D)
            : const Color(0xFF1E2130),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _autoRunning
              ? const Color(0xFF1D9E75)
              : const Color(0xFF2A2D3A),
          width: _autoRunning ? 1.5 : 0.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _autoRunning
                  ? const Color(0xFF1D9E75)
                  : const Color(0xFF6B7280),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _autoRunning ? 'Auto mowing in progress...' : 'Auto mode ready',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _autoRunning
                    ? const Color(0xFF1D9E75)
                    : const Color(0xFF9CA3AF)),
          ),
          const Spacer(),
          Text(
            _autoRunning
                ? '${(_autoCells / _totalCells * 100).toStringAsFixed(0)}%'
                : 'Idle',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _autoRunning
                    ? const Color(0xFF1D9E75)
                    : const Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  // ── Grid preview ──────────────────────────────────────────────────────────
  Widget _buildGridPreview() {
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
              const Text('Coverage map',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF6B7280),
                      letterSpacing: 0.8)),
              Text(
                '$_autoCells / $_totalCells cells',
                style: const TextStyle(
                    fontSize: 11, color: Color(0xFF6B7280)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 10×5 grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 10,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
              childAspectRatio: 1,
            ),
            itemCount: _totalCells,
            itemBuilder: (_, i) {
              Color cellColor;
              if (i == _autoCells - 1 && _autoRunning) {
                cellColor = const Color(0xFF534AB7); // robot position
              } else if (i < _autoCells) {
                cellColor = const Color(0xFF1D9E75); // cut
              } else if (i == 12 || i == 31) {
                cellColor = const Color(0xFFE24B4A); // obstacles
              } else {
                cellColor = const Color(0xFF2A2D3A); // uncut
              }
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: cellColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          // Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendItem(const Color(0xFF534AB7), 'Robot'),
              const SizedBox(width: 14),
              _legendItem(const Color(0xFF1D9E75), 'Cut'),
              const SizedBox(width: 14),
              _legendItem(const Color(0xFF2A2D3A), 'Uncut'),
              const SizedBox(width: 14),
              _legendItem(const Color(0xFFE24B4A), 'Obstacle'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) => Row(
        children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: 10, color: Color(0xFF6B7280))),
        ],
      );

  // ── Auto controls ─────────────────────────────────────────────────────────
  Widget _buildAutoControls() {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: GestureDetector(
            onTap: _autoRunning ? null : _startAuto,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: _autoRunning
                    ? const Color(0xFF1A1D27)
                    : const Color(0xFF1E1B3A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _autoRunning
                      ? const Color(0xFF2A2D3A)
                      : const Color(0xFF534AB7),
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _autoRunning
                        ? Icons.hourglass_top_rounded
                        : Icons.play_arrow_rounded,
                    color: _autoRunning
                        ? const Color(0xFF6B7280)
                        : const Color(0xFF7F77DD),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _autoRunning ? 'Mowing...' : 'Start auto mow',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: _autoRunning
                            ? const Color(0xFF6B7280)
                            : const Color(0xFF7F77DD)),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: _autoRunning ? _stopAuto : null,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: _autoRunning
                    ? const Color(0xFF2D1515)
                    : const Color(0xFF1A1D27),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _autoRunning
                      ? const Color(0xFFE24B4A)
                      : const Color(0xFF2A2D3A),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.stop_rounded,
                      color: _autoRunning
                          ? const Color(0xFFE24B4A)
                          : const Color(0xFF4B4F5E),
                      size: 20),
                  const SizedBox(width: 6),
                  Text('Stop',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: _autoRunning
                              ? const Color(0xFFE24B4A)
                              : const Color(0xFF4B4F5E))),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Auto stats ────────────────────────────────────────────────────────────
  Widget _buildAutoStats() {
    final covPct = _totalCells > 0
        ? (_autoCells / _totalCells * 100).toStringAsFixed(0)
        : '0';
    return Row(
      children: [
        Expanded(child: _autoStatCard('Cells cut', '$_autoCells')),
        const SizedBox(width: 10),
        Expanded(child: _autoStatCard('Coverage', '$covPct%')),
        const SizedBox(width: 10),
        Expanded(
            child: _autoStatCard(
                'Battery', '${_status.batteryPct.toStringAsFixed(0)}%')),
      ],
    );
  }

  Widget _autoStatCard(String label, String value) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1E2130),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2A2D3A)),
        ),
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFFF1F5F9))),
            const SizedBox(height: 3),
            Text(label,
                style: const TextStyle(
                    fontSize: 10, color: Color(0xFF6B7280))),
          ],
        ),
      );

  // ════════════════════════════════════════════════════════════════════════
  //  COLOUR HELPERS
  // ════════════════════════════════════════════════════════════════════════

  Color _batteryColor(double pct) {
    if (pct > 40) return const Color(0xFF1D9E75);
    if (pct > 20) return const Color(0xFFEF9F27);
    return const Color(0xFFE24B4A);
  }

  Color _motorColor(String s) {
    switch (s.toLowerCase()) {
      case 'fwd':
      case 'forward':
        return const Color(0xFF1D9E75);
      case 'bck':
      case 'backward':
        return const Color(0xFFEF9F27);
      case 'left':
      case 'right':
      case 'turning':
        return const Color(0xFF378ADD);
      case 'stopped':
      case 'stop':
        return const Color(0xFFE24B4A);
      default:
        return const Color(0xFF6B7280);
    }
  }
}