import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'home_screen.dart';
import 'control_screen.dart';
import 'logs_screen.dart';
import 'settings_screen.dart';

// ════════════════════════════════════════════════════════════════════════════
//  GRASSBOT — IoT Solar Grass Cutting Robot
//  Flutter app → WiFi HTTP → Flask (laptop) → Serial → Arduino → Motors
//
//  Screens:
//    0  HomeScreen      — status cards, live camera, mode toggle
//    1  ControlScreen   — D-pad, speed slider, blade, auto grid
//    2  LogsScreen      — obstacle events, battery log, session stats
//    3  SettingsScreen  — IP config, safety toggles, grid config
// ════════════════════════════════════════════════════════════════════════════

void main() async {
  // Ensure Flutter engine is ready before any async work
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait orientation — robot control app
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Style the Android status bar to match app theme
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF1A1D27),
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // Load saved laptop IP from device storage before showing UI
  await ApiService.instance.loadSettings();

  runApp(const GrassBotApp());
}

// ─── Root App Widget ─────────────────────────────────────────────────────────
class GrassBotApp extends StatelessWidget {
  const GrassBotApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GrassBot',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: const MainNavigation(),
    );
  }

  // ── Dark purple theme ───────────────────────────────────────────────────────
  ThemeData _buildTheme() {
    const Color primary     = Color(0xFF534AB7); // deep purple
    const Color primaryLight= Color(0xFF7F77DD); // lighter purple
    const Color bg          = Color(0xFF111318); // near-black background
    const Color surface     = Color(0xFF1E2130); // card surface
    const Color surfaceVar  = Color(0xFF1A1D27); // slightly lighter surface
    const Color border      = Color(0xFF2A2D3A); // subtle border
    const Color textPrimary = Color(0xFFF1F5F9); // near-white text
    const Color textMuted   = Color(0xFF9CA3AF); // muted text
    const Color green       = Color(0xFF1D9E75); // success / connected
    const Color red         = Color(0xFFE24B4A); // error / danger

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,

      // ── Colour scheme ────────────────────────────────────────────────────
      colorScheme: const ColorScheme.dark(
        primary:          primary,
        onPrimary:        Colors.white,
        secondary:        primaryLight,
        onSecondary:      Colors.white,
        surface:          surface,
        onSurface:        textPrimary,
        error:            red,
        onError:          Colors.white,
        outline:          border,
      ),

      // ── Scaffold ─────────────────────────────────────────────────────────
      scaffoldBackgroundColor: bg,

      // ── App bar ──────────────────────────────────────────────────────────
      appBarTheme: const AppBarTheme(
        backgroundColor:  surfaceVar,
        foregroundColor:  textPrimary,
        elevation:        0,
        centerTitle:      false,
        titleTextStyle: TextStyle(
          fontSize:     18,
          fontWeight:   FontWeight.w500,
          color:        textPrimary,
          fontFamily:   'sans-serif',
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor:            Colors.transparent,
          statusBarIconBrightness:   Brightness.light,
        ),
      ),

      // ── Bottom nav bar ───────────────────────────────────────────────────
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor:          surfaceVar,
        selectedItemColor:        primaryLight,
        unselectedItemColor:      Color(0xFF6B7280),
        selectedLabelStyle:       TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
        unselectedLabelStyle:     TextStyle(fontSize: 10),
        showUnselectedLabels:     true,
        type:                     BottomNavigationBarType.fixed,
        elevation:                0,
      ),

      // ── Card ─────────────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        color:        surface,
        elevation:    0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: border, width: 0.5),
        ),
        margin: EdgeInsets.zero,
      ),

      // ── Elevated button ──────────────────────────────────────────────────
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor:  primary,
          foregroundColor:  Colors.white,
          elevation:        0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),

      // ── Text button ──────────────────────────────────────────────────────
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryLight,
          textStyle: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),

      // ── Outlined button ──────────────────────────────────────────────────
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryLight,
          side:            const BorderSide(color: primary),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10)),
        ),
      ),

      // ── Divider ──────────────────────────────────────────────────────────
      dividerTheme: const DividerThemeData(
        color:     border,
        thickness: 0.5,
        space:     0,
      ),

      // ── Input / text field ───────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled:          true,
        fillColor:       surface,
        contentPadding:  const EdgeInsets.symmetric(
            horizontal: 14, vertical: 12),
        hintStyle:       const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
        labelStyle:      const TextStyle(color: textMuted, fontSize: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   const BorderSide(color: border, width: 0.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   const BorderSide(color: red, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   const BorderSide(color: red, width: 1.5),
        ),
      ),

      // ── Switch ───────────────────────────────────────────────────────────
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.white : textMuted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? green : border),
      ),

      // ── Slider ───────────────────────────────────────────────────────────
      sliderTheme: const SliderThemeData(
        activeTrackColor:   primary,
        inactiveTrackColor: border,
        thumbColor:         primaryLight,
        overlayColor:       Color(0x22534AB7),
        trackHeight:        4,
      ),

      // ── Snack bar ────────────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceVar,
        contentTextStyle:
            const TextStyle(color: textPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10)),
        behavior: SnackBarBehavior.floating,
      ),

      // ── Tab bar ──────────────────────────────────────────────────────────
      tabBarTheme: const TabBarThemeData(
        indicatorColor:         primaryLight,
        labelColor:             primaryLight,
        unselectedLabelColor:   Color(0xFF6B7280),
        labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        unselectedLabelStyle: TextStyle(fontSize: 13),
        indicatorSize: TabBarIndicatorSize.tab,
      ),

      // ── Progress indicator ───────────────────────────────────────────────
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color:                  green,
        linearTrackColor:       border,
        circularTrackColor:     border,
      ),

      // ── Icon ─────────────────────────────────────────────────────────────
      iconTheme: const IconThemeData(color: textMuted, size: 20),
    );
  }
}

// ─── Main Navigation Shell ───────────────────────────────────────────────────
class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  // Screens — created once, kept alive while switching tabs
  final List<Widget> _screens = const [
    HomeScreen(),
    ControlScreen(),
    LogsScreen(),
    SettingsScreen(),
  ];

  // Nav bar items
  static const List<_NavItem> _navItems = [
    _NavItem(
      icon:         Icons.home_outlined,
      activeIcon:   Icons.home_rounded,
      label:        'Home',
    ),
    _NavItem(
      icon:         Icons.gamepad_outlined,
      activeIcon:   Icons.gamepad_rounded,
      label:        'Control',
    ),
    _NavItem(
      icon:         Icons.list_alt_outlined,
      activeIcon:   Icons.list_alt_rounded,
      label:        'Logs',
    ),
    _NavItem(
      icon:         Icons.settings_outlined,
      activeIcon:   Icons.settings_rounded,
      label:        'Settings',
    ),
  ];

  void _onTabTapped(int index) {
    // Haptic feedback on tab change
    HapticFeedback.lightImpact();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps all screens alive — no rebuild on tab switch
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0xFF2A2D3A), width: 0.5),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped,
        items: _navItems.map((item) {
          final isActive = _navItems.indexOf(item) == _currentIndex;
          return BottomNavigationBarItem(
            icon:       Icon(item.icon),
            activeIcon: _activeNavIcon(item.activeIcon),
            label:      item.label,
          );
        }).toList(),
      ),
    );
  }

  // Active icon gets a subtle purple pill background
  Widget _activeNavIcon(IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color:        const Color(0xFF1E1B3A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: const Color(0xFF7F77DD)),
    );
  }
}

// ─── Nav Item Data Class ─────────────────────────────────────────────────────
class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String   label;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  // needed for indexOf()
  @override
  bool operator ==(Object other) =>
      other is _NavItem && other.label == label;

  @override
  int get hashCode => label.hashCode;
}