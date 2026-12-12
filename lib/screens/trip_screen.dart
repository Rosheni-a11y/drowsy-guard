import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/event_service.dart';

class TripScreen extends StatefulWidget {
  const TripScreen({super.key});

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  List<Map<String, dynamic>> _events = [];
  bool _isLoading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _fetchEvents();
  }

  Future<void> _fetchEvents() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });

    try {
      final response = await http.get(
        Uri.parse('${EventService().baseUrl}/events'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _events = data.cast<Map<String, dynamic>>();
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load events';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Cannot connect to server';
        _isLoading = false;
      });
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'eyes_closed':
        return Icons.visibility_off;
      case 'head_down':
        return Icons.arrow_downward;
      case 'no_face':
        return Icons.face_retouching_off;
      default:
        return Icons.warning;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'eyes_closed':
        return Colors.red;
      case 'head_down':
        return Colors.orange;
      case 'no_face':
        return Colors.grey;
      default:
        return Colors.yellow;
    }
  }

  Widget _buildHabitsCard() {
    final typeCounts = <String, int>{};
    double totalDuration = 0;
    final hourCounts = <int, int>{};

    for (final event in _events) {
      final type = event['type'] as String;
      typeCounts[type] = (typeCounts[type] ?? 0) + 1;
      totalDuration += (event['duration_seconds'] as num).toDouble();
      final hour = DateTime.parse(event['timestamp']).toLocal().hour;
      hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;
    }

    String mostCommon = '-';
    int mostCount = 0;
    typeCounts.forEach((type, count) {
      if (count > mostCount) {
        mostCount = count;
        mostCommon = type.replaceAll('_', ' ');
      }
    });

    String peakTime = '-';
    int peakCount = 0;
    hourCounts.forEach((hour, count) {
      if (count > peakCount) {
        peakCount = count;
        final h = hour > 12 ? hour - 12 : hour;
        final ampm = hour >= 12 ? 'PM' : 'AM';
        peakTime = '$h:00 $ampm';
      }
    });

    final avgDuration = _events.isNotEmpty
        ? (totalDuration / _events.length).toStringAsFixed(1)
        : '0.0';

    return Card(
      color: Colors.grey[850],
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Drowsiness Habits',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            _habitRow(Icons.repeat, 'Most common', mostCommon.toUpperCase(), Colors.amber),
            _habitRow(Icons.timer, 'Avg duration', '${avgDuration}s', Colors.cyan),
            _habitRow(Icons.schedule, 'Peak drowsy time', peakTime, Colors.orange),
            _habitRow(Icons.warning_amber, 'Total events', '${_events.length}', Colors.red),
          ],
        ),
      ),
    );
  }

  Widget _habitRow(IconData icon, String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
          const Spacer(),
          Text(value, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Trip History'),
        backgroundColor: Colors.black,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchEvents,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_error, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _fetchEvents,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_events.isEmpty) {
      return const Center(
        child: Text(
          'No events yet.\nStart driving to see alerts here.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
      );
    }

    return ListView.builder(
      itemCount: _events.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHabitsCard();
        index -= 1;
        final event = _events[index];
        final type = event['type'] as String;
        final duration = (event['duration_seconds'] as num).toStringAsFixed(1);
        final timestamp = DateTime.parse(event['timestamp']).toLocal();
        final timeStr =
            '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}:${timestamp.second.toString().padLeft(2, '0')}';

        return Card(
          color: Colors.grey[900],
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: ListTile(
            leading: Icon(_iconForType(type), color: _colorForType(type), size: 32),
            title: Text(
              type.replaceAll('_', ' ').toUpperCase(),
              style: TextStyle(color: _colorForType(type), fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'Duration: ${duration}s',
              style: const TextStyle(color: Colors.white70),
            ),
            trailing: Text(
              timeStr,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        );
      },
    );
  }
}
