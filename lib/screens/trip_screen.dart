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
  List<Map<String, dynamic>> _trips = [];
  bool _isLoading = true;
  String _error = '';
  final Set<int> _expandedTrips = {};

  @override
  void initState() {
    super.initState();
    _fetchTrips();
  }

  Future<void> _fetchTrips() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });

    try {
      final url = '${EventService().baseUrl}/trips';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _trips = data.cast<Map<String, dynamic>>();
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
      case 'head_tilt':
        return Icons.swap_horiz;
      case 'head_turn':
        return Icons.turn_slight_right;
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
      case 'head_tilt':
        return Colors.deepOrangeAccent;
      case 'head_turn':
        return Colors.purpleAccent;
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
      case 'head_tilt':
        return 'Head Tilt';
      case 'head_turn':
        return 'Head Turn';
      case 'no_face':
        return 'No Face';
      case 'yawning':
        return 'Yawning';
      default:
        return type;
    }
  }

  String _formatDuration(String startStr, String? endStr) {
    final start = DateTime.parse(startStr).toLocal();
    final end = endStr != null ? DateTime.parse(endStr).toLocal() : DateTime.now();
    final diff = end.difference(start);
    if (diff.inHours > 0) {
      return '${diff.inHours}h ${diff.inMinutes % 60}m';
    }
    return '${diff.inMinutes}m ${diff.inSeconds % 60}s';
  }

  String _formatTime(String isoStr) {
    final dt = DateTime.parse(isoStr).toLocal();
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatDate(String isoStr) {
    final dt = DateTime.parse(isoStr).toLocal();
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  List<Map<String, dynamic>> _allEvents() {
    final events = <Map<String, dynamic>>[];
    for (final trip in _trips) {
      final tripEvents = trip['events'] as List<dynamic>? ?? [];
      events.addAll(tripEvents.cast<Map<String, dynamic>>());
    }
    return events;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchTrips,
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
              else if (_trips.isEmpty)
                SliverFillRemaining(child: _buildEmpty())
              else ...[
                SliverToBoxAdapter(child: _buildHabitsCard()),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Text(
                      'Trips (${_trips.length})',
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
                    (context, index) => _buildTripCard(_trips[index]),
                    childCount: _trips.length,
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
              onPressed: _fetchTrips,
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
              onPressed: _fetchTrips,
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
            'No trips yet',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 8),
          Text(
            'Start a trip from the Monitor tab to track events',
            style: TextStyle(color: Colors.white38, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildHabitsCard() {
    final events = _allEvents();
    if (events.isEmpty) return const SizedBox.shrink();

    final typeCounts = <String, int>{};
    double totalDuration = 0;
    final hourCounts = <int, int>{};

    for (final event in events) {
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

    final avgDuration = events.isNotEmpty
        ? (totalDuration / events.length).toStringAsFixed(1)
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
                    'Total Events', '${events.length}', Colors.redAccent),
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

  Widget _buildTripCard(Map<String, dynamic> trip) {
    final tripId = trip['id'] as int;
    final startTime = trip['start_time'] as String;
    final endTime = trip['end_time'] as String?;
    final events = (trip['events'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final isExpanded = _expandedTrips.contains(tripId);
    final isActive = endTime == null;

    final typeCounts = <String, int>{};
    for (final e in events) {
      final t = e['type'] as String;
      typeCounts[t] = (typeCounts[t] ?? 0) + 1;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: isActive
              ? Border.all(color: Colors.greenAccent.withValues(alpha: 0.3))
              : null,
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedTrips.remove(tripId);
                  } else {
                    _expandedTrips.add(tripId);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: (isActive
                                    ? Colors.greenAccent
                                    : Colors.cyanAccent)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isActive ? Icons.directions_car : Icons.route,
                            color: isActive
                                ? Colors.greenAccent
                                : Colors.cyanAccent,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${_formatDate(startTime)}  ${_formatTime(startTime)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (isActive) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.greenAccent
                                            .withValues(alpha: 0.2),
                                        borderRadius:
                                            BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'LIVE',
                                        style: TextStyle(
                                          color: Colors.greenAccent,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${_formatDuration(startTime, endTime)} · ${events.length} event${events.length == 1 ? '' : 's'}',
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          color: Colors.white24,
                        ),
                      ],
                    ),
                    if (typeCounts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: typeCounts.entries.map((entry) {
                          final color = _colorForType(entry.key);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(_iconForType(entry.key),
                                      color: color, size: 12),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${entry.value}',
                                    style: TextStyle(
                                        color: color,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (isExpanded && events.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.06)),
                  ),
                ),
                child: Column(
                  children: events
                      .map((event) => _buildEventTile(event))
                      .toList(),
                ),
              ),
            if (isExpanded && events.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'No events in this trip',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.3),
                      fontSize: 13),
                ),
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
    final color = _colorForType(type);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(_iconForType(type), color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _labelForType(type),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Text(
            '${duration}s',
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(width: 12),
          Text(
            timeStr,
            style: const TextStyle(color: Colors.white24, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
