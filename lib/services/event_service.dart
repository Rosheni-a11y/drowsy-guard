import 'dart:convert';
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
}
