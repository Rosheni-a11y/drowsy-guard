import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/event_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _ipController = TextEditingController();
  bool _isTesting = false;
  bool _isScanning = false;
  String _status = '';
  Color _statusColor = Colors.white54;

  @override
  void initState() {
    super.initState();
    _ipController.text = EventService().ip;
  }

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }

  Future<void> _findServer() async {
    setState(() {
      _isScanning = true;
      _status = 'Scanning network...';
      _statusColor = Colors.white54;
    });

    String? deviceIp;
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && addr.address.startsWith('192.168')) {
            deviceIp = addr.address;
          }
        }
      }
    } catch (_) {}

    if (deviceIp == null) {
      setState(() {
        _isScanning = false;
        _status = 'Could not detect local network';
        _statusColor = Colors.redAccent;
      });
      return;
    }

    final subnet = deviceIp.substring(0, deviceIp.lastIndexOf('.'));
    final futures = <Future<String?>>[];
    for (int i = 1; i <= 254; i++) {
      final ip = '$subnet.$i';
      futures.add(_checkHost(ip));
    }

    final results = await Future.wait(futures);
    final found = results.whereType<String>().toList();

    setState(() {
      _isScanning = false;
      if (found.isNotEmpty) {
        _ipController.text = found.first;
        _status = 'Found server at ${found.first}';
        _statusColor = Colors.greenAccent;
        EventService().setIp(found.first);
      } else {
        _status = 'No server found on $subnet.*';
        _statusColor = Colors.redAccent;
      }
    });
  }

  Future<String?> _checkHost(String ip) async {
    try {
      final response = await http
          .get(Uri.parse('http://$ip:${EventService.defaultPort}/health'))
          .timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) return ip;
    } catch (_) {}
    return null;
  }

  Future<void> _saveAndTest() async {
    final ip = _ipController.text.trim();
    if (ip.isEmpty) return;

    setState(() {
      _isTesting = true;
      _status = 'Connecting...';
      _statusColor = Colors.white54;
    });

    await EventService().setIp(ip);
    final ok = await EventService().testConnection();

    setState(() {
      _isTesting = false;
      if (ok) {
        _status = 'Connected successfully';
        _statusColor = Colors.greenAccent;
      } else {
        _status = 'Cannot reach server at $ip:${EventService.defaultPort}';
        _statusColor = Colors.redAccent;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Settings',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 32),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.dns, color: Colors.cyanAccent, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Backend Server',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Enter your computer\'s IP address to connect the app to the backend server.',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _ipController,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Server IP Address',
                        labelStyle: const TextStyle(color: Colors.white38),
                        hintText: '192.168.1.xxx',
                        hintStyle: const TextStyle(color: Colors.white24),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.05),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.cyanAccent),
                        ),
                        prefixIcon: const Icon(Icons.wifi, color: Colors.white38),
                        suffixText: ':${EventService.defaultPort}',
                        suffixStyle: const TextStyle(color: Colors.white38),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: (_isScanning || _isTesting) ? null : _findServer,
                        icon: _isScanning
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.cyanAccent,
                                ),
                              )
                            : const Icon(Icons.search, size: 18),
                        label: Text(_isScanning ? 'Scanning...' : 'Auto-Find Server'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.cyanAccent,
                          side: const BorderSide(color: Colors.cyanAccent),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isTesting ? null : _saveAndTest,
                        icon: _isTesting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline, size: 18),
                        label: Text(_isTesting ? 'Testing...' : 'Save & Test Connection'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.cyanAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    if (_status.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            _statusColor == Colors.greenAccent
                                ? Icons.check_circle
                                : _statusColor == Colors.redAccent
                                    ? Icons.error
                                    : Icons.info,
                            color: _statusColor,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _status,
                              style: TextStyle(color: _statusColor, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                padding: const EdgeInsets.all(20),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.cyanAccent, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'About',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Drowsy Guard v1.0.0',
                      style: TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Real-time drowsy driving detection using ML Kit and OpenCV with MediaPipe Face Mesh.',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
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
