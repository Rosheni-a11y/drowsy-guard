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
      final url = '${EventService().baseUrl}/events';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _events = data.cast<Map<String, dynamic>>();
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Server returned ${response.statusCode}';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Connection failed: $e';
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
      case 'yawning':
        return Icons.air;
      default:
        return Icons.warning;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'eyes_closed':
        return Colors.redAccent;
      case 'head_down':
        return Colors.orangeAccent;
      case 'no_face':
        return Colors.grey;
      case 'yawning':
        return Colors.amberAccent;
      default:
        return Colors.yellow;
    }
  }

  String _labelForType(String type) {
    switch (type) {
      case 'eyes_closed':
        return 'Eyes Closed';
      case 'head_down':
        return 'Head Down';
      case 'no_face':
        return 'No Face';
      case 'yawning':
        return 'Yawning';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchEvents,
          color: Colors.cyanAccent,
          child: CustomScrollView(
            slivers: [
              _buildHeader(),
              if (_isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.cyanAccent),
                  ),
                )
              else if (_error.isNotEmpty)
                SliverFillRemaining(child: _buildError())
              else if (_events.isEmpty)
                SliverFillRemaining(child: _buildEmpty())
              else ...[
                SliverToBoxAdapter(child: _buildHabitsCard()),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Text(
                      'Recent Events (${_events.length})',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildEventTile(_events[index]),
                    childCount: _events.length,
                  ),
                ),
                const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Trip History',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white54),
              onPressed: _fetchEvents,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, color: Colors.white24, size: 64),
            const SizedBox(height: 16),
            Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 14),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _fetchEvents,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.cyanAccent,
                side: const BorderSide(color: Colors.cyanAccent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.drive_eta, color: Colors.white24, size: 64),
          SizedBox(height: 16),
          Text(
            'No events yet',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 8),
          Text(
            'Start a monitoring session to see alerts here',
            style: TextStyle(color: Colors.white38, fontSize: 14),
          ),
        ],
      ),
    );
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
        mostCommon = _labelForType(type);
      }
    });

    String peakTime = '-';
    int peakCount = 0;
    hourCounts.forEach((hour, count) {
      if (count > peakCount) {
        peakCount = count;
        final h = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
        final ampm = hour >= 12 ? 'PM' : 'AM';
        peakTime = '$h:00 $ampm';
      }
    });

    final avgDuration = _events.isNotEmpty
        ? (totalDuration / _events.length).toStringAsFixed(1)
        : '0.0';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.cyanAccent.withValues(alpha: 0.08),
              Colors.blueAccent.withValues(alpha: 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: Colors.cyanAccent.withValues(alpha: 0.15)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.insights, color: Colors.cyanAccent, size: 20),
                SizedBox(width: 8),
                Text(
                  'Drowsiness Habits',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _statBox('Most Common', mostCommon, Colors.amberAccent),
                const SizedBox(width: 12),
                _statBox('Avg Duration', '${avgDuration}s', Colors.cyanAccent),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _statBox('Peak Time', peakTime, Colors.orangeAccent),
                const SizedBox(width: 12),
                _statBox(
                    'Total Events', '${_events.length}', Colors.redAccent),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                  color: color, fontSize: 16, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventTile(Map<String, dynamic> event) {
    final type = event['type'] as String;
    final duration = (event['duration_seconds'] as num).toStringAsFixed(1);
    final timestamp = DateTime.parse(event['timestamp']).toLocal();
    final timeStr =
        '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    final dateStr =
        '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    final color = _colorForType(type);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(_iconForType(type), color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _labelForType(type),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${duration}s duration',
                    style:
                        const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  timeStr,
                  style:
                      const TextStyle(color: Colors.white54, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  dateStr,
                  style:
                      const TextStyle(color: Colors.white24, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
