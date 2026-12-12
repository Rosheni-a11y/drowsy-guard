import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class EventService {
  static final EventService _instance = EventService._internal();
  factory EventService() => _instance;
  EventService._internal();

  static const String _key = 'server_url';
  static const String defaultUrl = 'https://drowsy-guard-mmxw.onrender.com';

  String _serverUrl = defaultUrl;

  String get baseUrl => _serverUrl;
  String get serverUrl => _serverUrl;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _serverUrl = prefs.getString(_key) ?? defaultUrl;
  }

  Future<void> setServerUrl(String url) async {
    _serverUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, _serverUrl);
  }

  Future<void> setIp(String ip) async {
    await setServerUrl('http://$ip:8000');
  }

  Future<bool> testConnection() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  int? currentTripId;

  Future<int?> startTrip() async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/trips'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        currentTripId = data['id'] as int;
        return currentTripId;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> endTrip() async {
    if (currentTripId == null) return false;
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/trips/$currentTripId'),
        headers: {'Content-Type': 'application/json'},
      );
      currentTripId = null;
      return response.statusCode == 200;
    } catch (_) {
      currentTripId = null;
      return false;
    }
  }

  Future<bool> sendEvent({
    required String type,
    required double durationSeconds,
  }) async {
    try {
      final body = <String, dynamic>{
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'type': type,
        'duration_seconds': durationSeconds,
        if (currentTripId != null) 'trip_id': currentTripId,
      };
      final response = await http.post(
        Uri.parse('$baseUrl/events'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      return response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> analyzeFrame(Uint8List jpegBytes) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/analyze'),
      );
      request.files.add(http.MultipartFile.fromBytes(
        'file',
        jpegBytes,
        filename: 'frame.jpg',
      ));
      final streamed = await request.send().timeout(const Duration(seconds: 5));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
