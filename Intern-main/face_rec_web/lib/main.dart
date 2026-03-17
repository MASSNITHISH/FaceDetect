import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:dio/dio.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'web_registrar_stub.dart' if (dart.library.html) 'web_registrar.dart' as web_reg;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    // Detect host dynamically for network access
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    web_reg.registerPlatformView('video-stream-view-default', '$baseUrl/video_feed');
  }
  
  final prefs = await SharedPreferences.getInstance();
  final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
  final savedUser = prefs.getString('username');
  final savedEmail = prefs.getString('email');
  final savedPass = prefs.getString('password');
  final savedRole = prefs.getString('role') ?? 'user';

  runApp(AttendanceApp(
    isLoggedIn: isLoggedIn,
    savedUser: savedUser,
    savedEmail: savedEmail,
    savedPass: savedPass,
    savedRole: savedRole,
  ));
}

class AttendanceApp extends StatelessWidget {
  final bool isLoggedIn;
  final String? savedUser;
  final String? savedEmail;
  final String? savedPass;
  final String savedRole;
 
  const AttendanceApp({
    super.key, 
    this.isLoggedIn = false,
    this.savedUser,
    this.savedEmail,
    this.savedPass,
    this.savedRole = 'user',
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Security Dash - FaceRec',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        primaryColor: const Color(0xFF38BDF8),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF818CF8),
          surface: Color(0xFF1E293B),
        ),
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
        useMaterial3: true,
      ),
      home: isLoggedIn 
        ? DashboardScreen(
            autoLoginCreds: {
              'username': savedUser ?? '',
              'email': savedEmail ?? '',
              'password': savedPass ?? '',
            },
            role: savedRole,
          ) 
        : const LoginScreen(),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isLoading = false;

  void _handleLogin() async {
    if (_nameCtrl.text.trim().isEmpty || 
        _emailCtrl.text.trim().isEmpty || 
        _passCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter all fields (Username, Email, and Password)'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    
    // Use relative URL helper or dynamic host
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    
    try {
      final response = await Dio().post(
        '$baseUrl/login', 
        data: {
          'username': _nameCtrl.text.trim(),
          'email': _emailCtrl.text.trim(),
          'password': _passCtrl.text.trim(),
        },
        options: Options(
          validateStatus: (status) => true, // Handle 401 manually
        ),
      );

      if (!mounted) return;

      if (response.statusCode == 200 && response.data['status'] == 'success') {
        final role = response.data['role'] ?? 'user';
        final username = response.data['username'] ?? _nameCtrl.text.trim();

        // Save session
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isLoggedIn', true);
        await prefs.setString('username', username);
        await prefs.setString('email', _emailCtrl.text.trim());
        await prefs.setString('password', _passCtrl.text.trim());
        await prefs.setString('role', role);
 
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => DashboardScreen(
              autoLoginCreds: {
                'username': username,
                'email': _emailCtrl.text.trim(),
                'password': _passCtrl.text.trim(),
              },
              role: role,
            ),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      } else {
        setState(() => _isLoading = false);
        String msg = response.data['message'] ?? 'Invalid credentials';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not connect to backend system. Please ensure it is running.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isMobile = constraints.maxWidth < 800;
          
          Widget formContent = Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobile ? 32 : 64.0),
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Welcome Back',
                    style: GoogleFonts.outfit(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sign in to your admin account',
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(height: 48),
                  TextField(
                    controller: _nameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'User Name',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.person_outline_rounded, color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF38BDF8)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _emailCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Email Address',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.email_outlined, color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF38BDF8)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.lock_outline_rounded, color: Colors.white54),
                      filled: true,
                      fillColor: const Color(0xFF1E293B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF38BDF8)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF38BDF8),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 8,
                      ),
                      child: _isLoading 
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
                          )
                        : const Text(
                            'Sign In',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          );

          if (isMobile) {
            return Center(child: formContent);
          }

          return Row(
            children: [
              Expanded(
                flex: 5,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF38BDF8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.face_retouching_natural_rounded, size: 120, color: Colors.white),
                        const SizedBox(height: 24),
                        Text(
                          'Security Dash',
                          style: GoogleFonts.outfit(
                            fontSize: 48,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Next-Gen Face Recognition System',
                          style: GoogleFonts.outfit(
                            fontSize: 18,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Center(child: formContent),
              ),
            ],
          );
        },
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final Map<String, String>? autoLoginCreds;
  final String role;
  const DashboardScreen({super.key, this.autoLoginCreds, this.role = 'user'});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
  // No changes here, just keeping context for placement
    _screens = [
      MonitoringView(isAdmin: widget.role == 'admin'),
      EmployeeListView(isAdmin: widget.role == 'admin'),
      const AttendanceLogsView(),
      const VideoArchiveView(),
    ];
    _ensureBackendStarted();
  }

  void _ensureBackendStarted() async {
    // If we have credentials, ping /login just in case the backend was restarted
    if (widget.autoLoginCreds != null && widget.autoLoginCreds!['username']!.isNotEmpty) {
      try {
        final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
        final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
        final String baseUrl = 'http://$host:$port';

        await Dio().post(
          '$baseUrl/login',
          data: widget.autoLoginCreds,
        );
        debugPrint("Auto-login/Background start triggered");
      } catch (e) {
        debugPrint("Auto-login trigger error: $e");
      }
    }
  }

  void _handleLogout() async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    try {
      await Dio().post('$baseUrl/logout');
    } catch (e) {
      debugPrint("Logout backend error: $e");
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
            backgroundColor: const Color(0xFF020617),
            labelType: NavigationRailLabelType.selected,
            indicatorColor: const Color(0xFF38BDF8).withOpacity(0.2),
            selectedIconTheme: const IconThemeData(color: Color(0xFF38BDF8)),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.dashboard_rounded), label: Text('Dashboard')),
              NavigationRailDestination(icon: Icon(Icons.people_alt_rounded), label: Text('Employees')),
              NavigationRailDestination(icon: Icon(Icons.history_rounded), label: Text('Logs')),
              NavigationRailDestination(icon: Icon(Icons.video_library_rounded), label: Text('Archive')),
            ],
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24.0),
                  child: IconButton(
                    icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                    onPressed: _handleLogout,
                    tooltip: 'Logout',
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(thickness: 1, width: 1, color: Colors.white10),
          Expanded(child: _screens[_selectedIndex]),
        ],
      ),
    );
  }
}

// --- Dashboard / Monitoring View ---

class MonitoringView extends StatefulWidget {
  final bool isAdmin;
  const MonitoringView({super.key, this.isAdmin = false});

  @override
  State<MonitoringView> createState() => _MonitoringViewState();
}

class _MonitoringViewState extends State<MonitoringView> {
  Map<String, dynamic>? stats;
  bool loading = true;
  bool isBackendOnline = false;
  String? selectedCameraId;
  List<dynamic> configuredCameras = [];
  List<dynamic> activeSessions = [];
  Set<String> registeredViews = {'video-stream-view-default'};
  Timer? timer;
  Timer? rotationTimer;
  int cameraPageIndex = 0;

  @override
  void initState() {
    super.initState();
    fetchStats();
    timer = Timer.periodic(const Duration(seconds: 5), (t) => fetchStats());
    rotationTimer = Timer.periodic(const Duration(seconds: 30), (t) {
      if (configuredCameras.length > 4) {
        setState(() {
          cameraPageIndex = (cameraPageIndex + 1) % ((configuredCameras.length / 4).ceil());
        });
      } else {
        setState(() => cameraPageIndex = 0);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    rotationTimer?.cancel();
    super.dispose();
  }

  Future<void> fetchStats() async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';

    try {
      final response = await Dio().get('$baseUrl/stats');
      final camResponse = await Dio().get('$baseUrl/cameras');
      final sessionRes = await Dio().get('$baseUrl/active_sessions');
      
      if (mounted) {
        setState(() { 
          stats = response.data; 
          loading = false; 
          isBackendOnline = true;
          activeSessions = sessionRes.data is List ? sessionRes.data : [];
          
          List<dynamic> configured = camResponse.data['configured'] ?? [];
          configuredCameras = configured;
          if (configured.isNotEmpty) {
            if (selectedCameraId == null) {
              selectedCameraId = configured[0]['id'];
            }
            
            for (var cam in configured) {
              String id = cam['id'];
              String viewId = 'video-stream-view-$id';
              if (!registeredViews.contains(viewId) && kIsWeb) {
                final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
                final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
                final String baseUrl = 'http://$host:$port';
                web_reg.registerPlatformView(viewId, '$baseUrl/video_feed?camera_id=$id');
                registeredViews.add(viewId);
              }
            }
          }
        });
      }
    } catch (e) {
      debugPrint("API Error: $e");
      if (mounted) {
        setState(() {
          isBackendOnline = false;
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('Live Monitoring', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  if (configuredCameras.length > 4) ...[
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.3)),
                      ),
                      child: Text(
                        'Page ${cameraPageIndex + 1} / ${(configuredCameras.length / 4).ceil()}',
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
              Row(
                children: [
                  if (widget.isAdmin) ...[
                    ElevatedButton.icon(
                      onPressed: _showCameraManagerDialog,
                      icon: const Icon(Icons.videocam_rounded),
                      label: const Text('Manage Cameras'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        foregroundColor: const Color(0xFF38BDF8),
                        side: const BorderSide(color: Color(0xFF38BDF8), width: 1),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: (isBackendOnline ? Colors.green : Colors.red).withOpacity(0.1), 
                      borderRadius: BorderRadius.circular(20), 
                      border: Border.all(color: (isBackendOnline ? Colors.green : Colors.red).withOpacity(0.5))
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(radius: 4, backgroundColor: isBackendOnline ? Colors.green : Colors.red),
                        const SizedBox(width: 8),
                        Text(
                          isBackendOnline ? 'SYSTEM ONLINE' : 'SYSTEM OFFLINE', 
                          style: TextStyle(color: isBackendOnline ? Colors.green : Colors.red, fontWeight: FontWeight.bold, fontSize: 12)
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _buildStatCard('Total Employees', stats?['total_employees']?.toString() ?? '...', Icons.person_rounded),
              const SizedBox(width: 16),
              _buildStatCard('Entries Today', stats?['today_entries']?.toString() ?? '...', Icons.login_rounded),
              const SizedBox(width: 16),
              _buildCameraStatCard('Active Camera', stats?['camera'] ?? '...', Icons.videocam_rounded),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: isBackendOnline 
                  ? (kIsWeb 
                      ? (configuredCameras.isEmpty
                          ? const Center(child: Text("No Cameras Configured"))
                          : Builder(
                              builder: (context) {
                                final startIndex = cameraPageIndex * 4;
                                final count = configuredCameras.length;
                                if (startIndex >= count && count > 0) {
                                  Future.microtask(() => setState(() => cameraPageIndex = 0));
                                  return const SizedBox.shrink();
                                }
                                
                                final visibleCameras = configuredCameras
                                    .skip(startIndex)
                                    .take(4)
                                    .toList();
                                
                                return GridView.builder(
                                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: visibleCameras.length > 1 ? 2 : 1,
                                    childAspectRatio: 16 / 9,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                  ),
                                  padding: const EdgeInsets.all(8),
                                  itemCount: visibleCameras.length,
                                  itemBuilder: (context, index) {
                                    final cam = visibleCameras[index];
                                    final String camId = cam['id'];
                                    return Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Colors.white24),
                                        borderRadius: BorderRadius.circular(12),
                                        color: Colors.black,
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Stack(
                                          children: [
                                            Positioned.fill(
                                              child: HtmlElementView(
                                                key: ValueKey(camId),
                                                viewType: 'video-stream-view-$camId',
                                              ),
                                            ),
                                            Positioned(
                                              top: 8,
                                              left: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: Colors.black54,
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  cam['name'] ?? 'Camera',
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            )
                        )
                      : const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.mobile_friendly_rounded, size: 64, color: Colors.white24),
                              SizedBox(height: 16),
                              Text('Mobile Video Stream Not Yet Supported', style: TextStyle(color: Colors.white54)),
                              Text('Use the Web Dashboard for live monitoring', style: TextStyle(color: Colors.white38, fontSize: 12)),
                            ],
                          ),
                        )
                    )
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cloud_off_rounded, size: 64, color: Colors.white24),
                          const SizedBox(height: 16),
                          Text(
                            'Waiting for Backend...',
                            style: TextStyle(color: Colors.white54, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ensure the backend is running (e.g., via start_system.bat)',
                            style: TextStyle(color: Colors.white38, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
              ),
            ),
          ),
          // ── Currently Inside Panel ──────────────────────────────
          if (isBackendOnline) ...[  
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 5,
                        backgroundColor: activeSessions.isEmpty ? Colors.white24 : Colors.greenAccent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Currently Inside  (${activeSessions.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  if (activeSessions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text('No one currently detected inside.', style: TextStyle(color: Colors.white38, fontSize: 13)),
                    )
                  else
                    const SizedBox(height: 10),
                  if (activeSessions.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: activeSessions.map<Widget>((s) {
                          final durSec = s['duration_seconds'] as int? ?? 0;
                          final durStr = durSec < 60 ? '${durSec}s' : '${(durSec / 60).toStringAsFixed(0)}m';
                          return Container(
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.greenAccent.withOpacity(0.07),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.greenAccent.withOpacity(0.25)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.person_rounded, color: Colors.greenAccent, size: 20),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s['name'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    Text('Inside for $durStr', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCameraStatCard(String title, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF38BDF8).withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: const Color(0xFF38BDF8)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white60, fontSize: 13)),
                  Row(
                    children: [
                      Expanded(child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
                      IconButton(
                        icon: const Icon(Icons.settings_rounded, size: 20, color: Color(0xFF38BDF8)),
                        onPressed: _showCameraPickerDialog,
                        tooltip: 'Switch Camera',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFF38BDF8).withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: const Color(0xFF38BDF8)),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white60, fontSize: 13)),
                Text(value, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCameraManagerDialog() async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';

    try {
      final camerasResponse = await Dio().get('$baseUrl/cameras');
      List<dynamic> configured = camerasResponse.data['configured'] ?? [];
      List<int> available = List<int>.from(camerasResponse.data['available_indices'] ?? []);
      
      if (!mounted) return;
      
      showDialog(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: const Row(
              children: [
                Icon(Icons.camera_rounded, color: Color(0xFF38BDF8)),
                SizedBox(width: 8),
                Text('Camera Management'),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (configured.isNotEmpty) ...[
                      const Text('Active Cameras', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),
                      ...configured.map((c) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: ListTile(
                          leading: const Icon(Icons.videocam_rounded, color: Color(0xFF38BDF8)),
                          title: Text(c['name'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Source: ${c['source'] ?? c['id']}', style: const TextStyle(color: Colors.white38, fontSize: 12)),
                          trailing: widget.isAdmin
                              ? IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  tooltip: 'Remove Camera',
                                  onPressed: () async {
                                    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
                                    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
                                    final String baseUrl = 'http://$host:$port';
                                    final res = await Dio().post('$baseUrl/delete_camera', data: {'cam_id': c['id']});
                                    if (res.data['status'] == 'success') {
                                      if (mounted) Navigator.pop(context);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Camera ${c['name']} removed. Restart backend to stop its thread.')),
                                      );
                                      fetchStats();
                                    }
                                  },
                                )
                              : null,
                        ),
                      )).toList(),
                      const Divider(color: Colors.white12, height: 24),
                    ] else const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text('No cameras configured yet.', style: TextStyle(color: Colors.white54)),
                    ),
                    if (widget.isAdmin && available.isNotEmpty) ...[
                      const Text('Detected Local Cameras', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: available.map((idx) => ActionChip(
                          avatar: const Icon(Icons.add_circle_outline_rounded, size: 18),
                          label: Text('Webcam $idx'),
                          backgroundColor: const Color(0xFF0F172A),
                          onPressed: () async {
                            final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
                            final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
                            final String baseUrl = 'http://$host:$port';
                            await Dio().post('$baseUrl/add_camera', data: {'name': 'Webcam $idx', 'source': idx});
                            if (mounted) Navigator.pop(context);
                            fetchStats();
                          },
                        )).toList(),
                      ),
                      const Divider(color: Colors.white12, height: 24),
                    ],
                    if (widget.isAdmin) ...[
                      const Text('Add IP / RTSP Camera', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 12),
                      _buildAddCameraForm(context),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint("Error fetching cameras: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not connect to backend to fetch cameras.')),
        );
      }
    }
  }

  Widget _buildAddCameraForm(BuildContext ctx) {
    final nameCtrl = TextEditingController();
    final sourceCtrl = TextEditingController();
    return StatefulBuilder(
      builder: (context, setState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: 'Camera Name',
                hintText: 'e.g. Front Gate, Reception',
                hintStyle: const TextStyle(color: Colors.white24),
                labelStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: sourceCtrl,
              decoration: InputDecoration(
                labelText: 'RTSP URL or Camera Index',
                hintText: 'rtsp://admin:pass@192.168.1.100:554/stream  or  0',
                hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
                labelStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                suffixIcon: Tooltip(
                  message: 'Use 0,1,2 for local webcams or rtsp:// URL for IP cameras',
                  child: const Icon(Icons.help_outline_rounded, color: Colors.white38),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final source = sourceCtrl.text.trim();
                  if (name.isEmpty || source.isEmpty) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Please fill in both Name and Source fields.'), backgroundColor: Colors.redAccent),
                    );
                    return;
                  }
                  try {
                    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
                    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
                    final String baseUrl = 'http://$host:$port';
                    final res = await Dio().post('$baseUrl/add_camera', data: {'name': name, 'source': source});
                    if (res.data['status'] == 'success') {
                      if (mounted) Navigator.pop(ctx);
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('Camera "$name" added successfully!')),
                      );
                      fetchStats();
                    } else {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(res.data['message'] ?? 'Error'), backgroundColor: Colors.redAccent),
                      );
                    }
                  } catch (e) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Failed to add camera. Is the backend running?'), backgroundColor: Colors.redAccent),
                    );
                  }
                },
                icon: const Icon(Icons.add_a_photo_rounded),
                label: const Text('Add Camera'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // Keep old method references working
  void _showCameraPickerDialog() => _showCameraManagerDialog();
  void _showAddIPCameraDialog() => _showCameraManagerDialog();
}


// --- Employee List View ---

class EmployeeListView extends StatefulWidget {
  final bool isAdmin;
  const EmployeeListView({super.key, this.isAdmin = false});

  @override
  State<EmployeeListView> createState() => _EmployeeListViewState();
}

class _EmployeeListViewState extends State<EmployeeListView> {
  List<dynamic> employees = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    fetchEmployees();
  }

  Future<void> fetchEmployees() async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    try {
      final response = await Dio().get('$baseUrl/employees');
      setState(() { employees = response.data; loading = false; });
    } catch (e) {
      debugPrint("API Error: $e");
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Employee Management', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              if (widget.isAdmin)
                ElevatedButton.icon(
                  onPressed: _showAddEmployeeDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Employee'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: loading 
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  itemCount: employees.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final emp = employees[index];
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: const Color(0xFF38BDF8).withOpacity(0.1),
                            child: Text(emp['name'][0], style: const TextStyle(color: Color(0xFF38BDF8))),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(emp['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Text('Code: ${emp['employee_code']}', style: const TextStyle(color: Colors.white60, fontSize: 13)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: emp['has_embedding'] ? Colors.green.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              emp['has_embedding'] ? 'Registered' : 'Pending',
                              style: TextStyle(
                                color: emp['has_embedding'] ? Colors.green : Colors.orange,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (!emp['has_embedding']) 
                            IconButton(
                              onPressed: () => _captureFace(emp['employee_code'], emp['name']),
                              icon: const Icon(Icons.camera_alt_rounded, color: Color(0xFF38BDF8)),
                              tooltip: 'Capture Face',
                            ),
                          const SizedBox(width: 8),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert_rounded, color: Colors.white38),
                            color: const Color(0xFF1E293B),
                            onSelected: (value) {
                              if (value == 'delete') {
                                _showDeleteDialog(emp['employee_code'], emp['name']);
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                                    SizedBox(width: 8),
                                    Text('Delete', style: TextStyle(color: Colors.redAccent)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }

  void _showAddEmployeeDialog() {
    final nameController = TextEditingController();
    final codeController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add New Employee'),
        backgroundColor: const Color(0xFF1E293B),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Full Name')),
            const SizedBox(height: 16),
            TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Employee Code')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
              final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
              final String baseUrl = 'http://$host:$port';
              try {
                await Dio().post('$baseUrl/add_employee_manual', data: {
                  'name': nameController.text,
                  'employee_code': codeController.text,
                });
                if (mounted) Navigator.pop(context);
                fetchEmployees();
              } catch (e) {
                debugPrint("Error adding employee: $e");
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _captureFace(String code, String name) async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    try {
      final response = await Dio().post('$baseUrl/launch_registration', data: {
        'employee_code': code,
        'name': name
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Registration window opened for $name')),
        );
      }
    } catch (e) {
      debugPrint("Error launching registration: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: Could not launch registration window')),
        );
      }
    }
  }

  Future<void> _deleteEmployee(String code) async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    try {
      await Dio().delete('$baseUrl/delete_employee', data: {'employee_code': code});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Employee deleted successfully')),
        );
        fetchEmployees();
      }
    } catch (e) {
      debugPrint("Error deleting employee: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: Could not delete employee')),
        );
      }
    }
  }

  void _showDeleteDialog(String code, String name) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Employee?'),
        backgroundColor: const Color(0xFF1E293B),
        content: Text('This will permanently remove $name and all their attendance history. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteEmployee(code);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

// --- Attendance Logs View ---

class AttendanceLogsView extends StatefulWidget {
  const AttendanceLogsView({super.key});

  @override
  State<AttendanceLogsView> createState() => _AttendanceLogsViewState();
}

class _AttendanceLogsViewState extends State<AttendanceLogsView> {
  List<dynamic> logs = [];
  bool loading = true;
  final TextEditingController _searchCtrl = TextEditingController();
  DateTime? _dateFrom;
  DateTime? _dateTo;
  TimeOfDay? _timeFrom;
  TimeOfDay? _timeTo;

  @override
  void initState() {
    super.initState();
    fetchLogs();
  }

  Future<void> fetchLogs({String? search}) async {
    setState(() => loading = true);
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';

    try {
      final params = <String, String>{};
      final q = search ?? _searchCtrl.text.trim();
      if (q.isNotEmpty) params['search'] = q;
      if (_dateFrom != null) params['date_from'] = DateFormat('yyyy-MM-dd').format(_dateFrom!);
      if (_dateTo != null) params['date_to'] = DateFormat('yyyy-MM-dd').format(_dateTo!);
      if (_timeFrom != null) params['time_from'] = '${_timeFrom!.hour.toString().padLeft(2, '0')}:${_timeFrom!.minute.toString().padLeft(2, '0')}';
      if (_timeTo != null) params['time_to'] = '${_timeTo!.hour.toString().padLeft(2, '0')}:${_timeTo!.minute.toString().padLeft(2, '0')}';

      final response = await Dio().get(
        '$baseUrl/attendance',
        queryParameters: params.isEmpty ? null : params,
      );
      if (mounted) setState(() { logs = response.data; loading = false; });
    } catch (e) {
      debugPrint("API Error: $e");
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _pickDate(bool isFrom) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? (_dateFrom ?? now) : (_dateTo ?? now),
      firstDate: DateTime(2020),
      lastDate: now,
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF38BDF8), surface: Color(0xFF1E293B)),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() { if (isFrom) _dateFrom = picked; else _dateTo = picked; });
      fetchLogs();
    }
  }

  Future<void> _pickTime(bool isFrom) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isFrom ? (_timeFrom ?? TimeOfDay.now()) : (_timeTo ?? TimeOfDay.now()),
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: Color(0xFF38BDF8), surface: Color(0xFF1E293B)),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() { if (isFrom) _timeFrom = picked; else _timeTo = picked; });
      fetchLogs();
    }
  }

  void _exportCsvWeb() {
    final params = <String>[];
    final q = _searchCtrl.text.trim();
    if (q.isNotEmpty) params.add('search=${Uri.encodeComponent(q)}');
    if (_dateFrom != null) params.add('date_from=${DateFormat('yyyy-MM-dd').format(_dateFrom!)}');
    if (_dateTo   != null) params.add('date_to=${DateFormat('yyyy-MM-dd').format(_dateTo!)}');
    if (_timeFrom != null) params.add('time_from=${_timeFrom!.hour.toString().padLeft(2, '0')}:${_timeFrom!.minute.toString().padLeft(2, '0')}');
    if (_timeTo   != null) params.add('time_to=${_timeTo!.hour.toString().padLeft(2, '0')}:${_timeTo!.minute.toString().padLeft(2, '0')}');
    
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';

    final query = params.isEmpty ? '' : '?${params.join('&')}';
    web_reg.openUrl('$baseUrl/export/attendance$query');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──────────────────────────────────────────────
          Wrap(

            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Attendance History',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              // Date From
              _buildDateChip(
                label: _dateFrom != null ? 'From: ${DateFormat('MMM dd').format(_dateFrom!)}' : 'From Date',
                onTap: () => _pickDate(true),
                onClear: _dateFrom != null ? () { setState(() => _dateFrom = null); fetchLogs(); } : null,
              ),
              // Date To
              _buildDateChip(
                label: _dateTo != null ? 'To: ${DateFormat('MMM dd').format(_dateTo!)}' : 'To Date',
                onTap: () => _pickDate(false),
                onClear: _dateTo != null ? () { setState(() => _dateTo = null); fetchLogs(); } : null,
              ),
              // Time From
              _buildDateChip(
                icon: Icons.access_time_rounded,
                label: _timeFrom != null ? 'From: ${_timeFrom!.format(context)}' : 'From Time',
                onTap: () => _pickTime(true),
                onClear: _timeFrom != null ? () { setState(() => _timeFrom = null); fetchLogs(); } : null,
              ),
              // Time To
              _buildDateChip(
                icon: Icons.access_time_rounded,
                label: _timeTo != null ? 'To: ${_timeTo!.format(context)}' : 'To Time',
                onTap: () => _pickTime(false),
                onClear: _timeTo != null ? () { setState(() => _timeTo = null); fetchLogs(); } : null,
              ),
              // Search
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search Name or ID...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: const Color(0xFF1E293B),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () { _searchCtrl.clear(); fetchLogs(); },
                          )
                        : null,
                  ),
                  onSubmitted: (val) => fetchLogs(search: val),
                  onChanged: (val) { if (val.isEmpty) fetchLogs(); setState(() {}); },
                ),
              ),
              // Export CSV button
              Tooltip(
                message: 'Download current view as CSV (respects filters)',
                child: ElevatedButton.icon(
                  onPressed: _exportCsvWeb,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Export CSV'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E293B),
                    foregroundColor: Colors.greenAccent,
                    side: const BorderSide(color: Colors.greenAccent, width: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // ── Table ──────────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              clipBehavior: Clip.antiAlias,
              child: loading
                ? const Center(child: CircularProgressIndicator())
                : logs.isEmpty
                  ? const Center(child: Text("No records found"))
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width - 100),
                        child: DataTable(
                          headingRowColor: MaterialStateProperty.all(const Color(0xFF0F172A)),
                          columns: const [
                            DataColumn(label: Text('NAME', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('CODE', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('CAMERA', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('ENTRY TIME', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('EXIT TIME', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('DURATION', style: TextStyle(color: Colors.white54))),
                            DataColumn(label: Text('FOOTAGE', style: TextStyle(color: Colors.white54))),
                          ],
                          rows: logs.map((log) {
                            final duration = log['duration'];
                            final exitTime = log['exit_time'];
                            final captureUrl = log['capture_path'];
                            final videoUrl = log['video_path'];
                            return DataRow(cells: [
                              DataCell(Text(log['name'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.w500))),
                              DataCell(Text(log['employee_code'])),
                              DataCell(Text(log['camera_name'] ?? '-')),
                              DataCell(Text(DateFormat('MMM dd, HH:mm:ss').format(DateTime.parse(log['entry_time'])))),
                              DataCell(Text(exitTime != null ? DateFormat('HH:mm:ss').format(DateTime.parse(exitTime)) : '--:--:--')),
                              DataCell(Text(duration != null ? '${(duration / 60).toStringAsFixed(1)}m' : '-')),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (captureUrl != null)
                                      IconButton(
                                        icon: const Icon(Icons.image_rounded, color: Color(0xFF38BDF8)),
                                        onPressed: () => _showFootageDialog(captureUrl, log['name']),
                                        tooltip: 'View Frame',
                                      ),
                                    if (videoUrl != null)
                                      IconButton(
                                        icon: const Icon(Icons.play_circle_fill_rounded, color: Colors.greenAccent),
                                        onPressed: () => _showVideoDialog(videoUrl, log['name']),
                                        tooltip: 'Play Video',
                                      ),
                                    if (captureUrl == null && videoUrl == null)
                                      const Icon(Icons.no_photography_rounded, color: Colors.white24, size: 20)
                                  ],
                                ),
                              ),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ),
          if (!loading)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '${logs.length} record${logs.length == 1 ? '' : 's'} shown',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDateChip({required String label, required VoidCallback onTap, VoidCallback? onClear, IconData icon = Icons.calendar_today_rounded}) {
    final isActive = onClear != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isActive ? const Color(0xFF38BDF8) : Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isActive ? const Color(0xFF38BDF8) : Colors.white38),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 13, color: isActive ? const Color(0xFF38BDF8) : Colors.white54)),
            if (isActive) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onClear,
                child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF38BDF8)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showFootageDialog(String url, String? name) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: Text('Entrance Footage - ${name ?? 'Unknown'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                // Use relative check or dynamic host
                Uri.base.host.isNotEmpty 
                  ? 'http://${Uri.base.host}:${Uri.base.port}$url' 
                  : 'http://127.0.0.1:8000$url',
                errorBuilder: (context, error, stackTrace) => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Text('Could not load image'),
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showVideoDialog(String url, String? name) {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    showDialog(
      context: context,
      builder: (context) => VideoPlayerDialog(
        url: '$baseUrl$url',
        title: 'Security Footage - ${name ?? 'Unknown'}',
      ),
    );
  }
}

class VideoPlayerDialog extends StatefulWidget {
  final String url;
  final String title;
  const VideoPlayerDialog({super.key, required this.url, required this.title});

  @override
  State<VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<VideoPlayerDialog> {
  late VideoPlayerController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) {
          setState(() { _initialized = true; });
          _controller.play();
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      title: Text(widget.title),
      content: SizedBox(
        width: 800,
        child: AspectRatio(
          aspectRatio: _initialized ? _controller.value.aspectRatio : 16 / 9,
          child: _initialized 
            ? Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  VideoPlayer(_controller),
                  VideoProgressIndicator(_controller, allowScrubbing: true),
                ],
              )
            : const Center(child: CircularProgressIndicator()),
        ),
      ),
      actions: [
        ValueListenableBuilder(
          valueListenable: _controller,
          builder: (context, VideoPlayerValue value, child) {
            return IconButton(
              icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: () => value.isPlaying ? _controller.pause() : _controller.play(),
            );
          },
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}

class VideoArchiveView extends StatefulWidget {
  const VideoArchiveView({super.key});

  @override
  State<VideoArchiveView> createState() => _VideoArchiveViewState();
}

class _VideoArchiveViewState extends State<VideoArchiveView> {
  List<dynamic> videos = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    fetchVideos();
  }

  Future<void> fetchVideos() async {
    final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
    final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
    final String baseUrl = 'http://$host:$port';
    try {
      final response = await Dio().get('$baseUrl/archive/videos');
      if (mounted) {
        setState(() { videos = response.data; loading = false; });
      }
    } catch (e) {
      debugPrint("Archive Error: $e");
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Video Archive', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          Expanded(
            child: loading 
              ? const Center(child: CircularProgressIndicator())
              : videos.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.folder_open_rounded, size: 64, color: Colors.white24),
                        SizedBox(height: 16),
                        Text('No videos found in the storage folder', style: TextStyle(color: Colors.white54)),
                      ],
                    ),
                  )
                : GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 1.2,
                    ),
                    itemCount: videos.length,
                    itemBuilder: (context, index) {
                      final video = videos[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                                ),
                                child: Center(
                                  child: Icon(Icons.movie_rounded, size: 48, color: Colors.white10),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    video['name'],
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Size: ${(video['size'] / (1024 * 1024)).toStringAsFixed(1)} MB',
                                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        final String host = Uri.base.host.isNotEmpty ? Uri.base.host : '127.0.0.1';
                                        final String port = Uri.base.port != 0 ? Uri.base.port.toString() : '8000';
                                        final String baseUrl = 'http://$host:$port';
                                        showDialog(
                                          context: context,
                                          builder: (context) => VideoPlayerDialog(
                                            url: '$baseUrl${video['url']}',
                                            title: video['name'],
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.play_arrow_rounded),
                                      label: const Text('Play'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF38BDF8).withOpacity(0.1),
                                        foregroundColor: const Color(0xFF38BDF8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
