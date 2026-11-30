import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class EventService {
  final String baseUrl;

  EventService({this.baseUrl = 'http://10.0.2.2:8000'});

  Future<bool> sendEvent({
    required String type,
    required double durationSeconds,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/events'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'type': type,
          'duration_seconds': durationSeconds,
        }),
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
