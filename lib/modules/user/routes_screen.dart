import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

// Import shared ETA engine from active_trip_screen
import '../driver/active_trip_screen.dart' show EtaEngine;

class RoutesScreen extends StatelessWidget {
  const RoutesScreen({super.key});

  final Color primaryNavy = const Color(0xFF2B4C7E);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Active Routes",
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('buses')
            .where('tripStatus', isEqualTo: 'active')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryNavy));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                "No active buses at the moment.",
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              var doc = snapshot.data!.docs[index];
              var data = doc.data() as Map<String, dynamic>;

              String vehicleNum = data['vehicleNumber'] ?? "Unknown Bus";
              String startName = data['startPoint']?['name'] ?? "Unknown Start";
              String endName = data['endPoint']?['name'] ?? "Unknown End";
              int stopCount = (data['stops'] as List?)?.length ?? 0;

              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RouteTimelineScreen(busId: doc.id),
                    ),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border:
                        Border(left: BorderSide(color: primaryNavy, width: 5)),
                    boxShadow: [
                      BoxShadow(color: Colors.grey.shade100, blurRadius: 10)
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.directions_bus, color: primaryNavy, size: 28),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              vehicleNum,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "$startName ➔ $endName",
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "$stopCount Stops on Route",
                              style: TextStyle(
                                  fontSize: 12,
                                  color: primaryNavy.withOpacity(0.8),
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios,
                          size: 16, color: Colors.grey),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// =============================================================================
// LIVE ROUTE TIMELINE — ETA synced with driver via EtaEngine
// =============================================================================
class RouteTimelineScreen extends StatefulWidget {
  final String busId;
  const RouteTimelineScreen({super.key, required this.busId});

  @override
  State<RouteTimelineScreen> createState() => _RouteTimelineScreenState();
}

class _RouteTimelineScreenState extends State<RouteTimelineScreen> {
  final Color brandRed = const Color(0xFFD90429);

  /// Rolling speed buffer — same window as driver (EtaEngine.kSpeedWindow = 5)
  final List<double> _speedHistory = [];

  double? _parseCoord(dynamic val) {
    if (val == null) return null;
    if (val is double) return val;
    if (val is int) return val.toDouble();
    if (val is String) return double.tryParse(val);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Live Route Timeline",
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 1,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('buses')
            .doc(widget.busId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: brandRed));
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text("Bus data not found."));
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;

          // ── Build sequential timeline ───────────────────────────────────
          List<Map<String, dynamic>> sequence = [];

          sequence.add({
            'name': data['startPoint']?['name'] ?? 'Start Point',
            'lat': _parseCoord(data['startPoint']?['lat']),
            'lng': _parseCoord(data['startPoint']?['lng']),
            'isReached': true,
            'isStart': true,
            'isEnd': false,
          });

          List stops = data['stops'] ?? [];
          for (var stop in stops) {
            sequence.add({
              'name': stop['name'] ?? 'Stop',
              'lat': _parseCoord(stop['lat']),
              'lng': _parseCoord(stop['lng']),
              'isReached': stop['isReached'] == true,
              'isStart': false,
              'isEnd': false,
            });
          }

          sequence.add({
            'name': data['endPoint']?['name'] ?? 'Destination',
            'lat': _parseCoord(data['endPoint']?['lat']),
            'lng': _parseCoord(data['endPoint']?['lng']),
            'isReached': data['tripStatus'] == 'completed',
            'isStart': false,
            'isEnd': true,
          });

          // ── Next stop index ────────────────────────────────────────────
          int nextStopIndex =
              sequence.indexWhere((node) => node['isReached'] == false);

          // ── Sequential ETA Engine — synced with driver ─────────────────
          var currLoc = data['currentLocation'];
          if (currLoc != null) {
            double currLat = _parseCoord(currLoc['lat']) ?? 0.0;
            double currLng = _parseCoord(currLoc['lng']) ?? 0.0;
            double hwSpeed = _parseCoord(currLoc['speed']) ?? 0.0;

            // Same rolling-average logic as EtaEngine / driver app
            final smoothed = EtaEngine.smoothedSpeed(_speedHistory, hwSpeed);
            final effectiveSpeed = EtaEngine.effectiveSpeed(smoothed);

            double accumulatedDistance = 0.0;
            double lastLat = currLat;
            double lastLng = currLng;

            for (int i = 0; i < sequence.length; i++) {
              var node = sequence[i];
              if (node['isReached'] == true) {
                node['eta'] = "Passed";
                node['etaMinutes'] = -1;
              } else {
                double nLat = node['lat'] ?? 0.0;
                double nLng = node['lng'] ?? 0.0;

                if (nLat != 0.0 && nLng != 0.0 && currLat != 0.0) {
                  // Straight-line segment + city routing multiplier
                  double dist =
                      Geolocator.distanceBetween(lastLat, lastLng, nLat, nLng);
                  accumulatedDistance +=
                      dist * EtaEngine.kCityRoutingMultiplier;

                  final eta =
                      EtaEngine.etaFromMeters(accumulatedDistance, smoothed);
                  node['etaMinutes'] = eta.minutes;
                  node['eta'] =
                      eta.minutes <= 0 ? "Arriving Now" : "${eta.minutes} min";

                  lastLat = nLat;
                  lastLng = nLng;
                } else {
                  node['eta'] = "--";
                  node['etaMinutes'] = -1;
                }
              }
            }
          } else {
            for (var node in sequence) {
              node['eta'] = node['isReached'] ? "Passed" : "Locating...";
              node['etaMinutes'] = -1;
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withOpacity(0.05), blurRadius: 10)
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: brandRed.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.directions_bus,
                            color: brandRed, size: 30),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(data['vehicleNumber'] ?? "Bus",
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 5),
                            Text(
                                "Driver: ${data['driverName'] ?? 'Unassigned'}",
                                style: const TextStyle(
                                    color: Colors.grey,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                const Text("Trip Progress & ETAs",
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87)),
                const SizedBox(height: 20),

                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sequence.length,
                  itemBuilder: (context, index) {
                    bool isFirst = index == 0;
                    bool isLast = index == sequence.length - 1;
                    bool isReached = sequence[index]['isReached'];
                    bool isNextStop = index == nextStopIndex;
                    String etaText = sequence[index]['eta'] ?? "--";

                    return _buildTimelineNode(
                      title: sequence[index]['name'],
                      etaText: etaText,
                      isReached: isReached,
                      isNextStop: isNextStop,
                      isFirst: isFirst,
                      isLast: isLast,
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimelineNode({
    required String title,
    required String etaText,
    required bool isReached,
    required bool isNextStop,
    required bool isFirst,
    required bool isLast,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline graphics
          SizedBox(
            width: 50,
            child: Column(
              children: [
                Container(
                  width: 3,
                  height: 20,
                  color: isFirst
                      ? Colors.transparent
                      : (isReached || isNextStop
                          ? Colors.green
                          : Colors.grey.shade300),
                ),
                if (isNextStop)
                  _buildPulsingBus()
                else
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: isReached ? Colors.green : Colors.white,
                      border: Border.all(
                        color: isReached ? Colors.green : Colors.grey.shade400,
                        width: 3,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                Expanded(
                  child: Container(
                    width: 3,
                    color: isLast
                        ? Colors.transparent
                        : (isReached ? Colors.green : Colors.grey.shade300),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // Content card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 30),
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                    color: isNextStop ? Colors.blue.shade50 : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isNextStop
                          ? Colors.blue.shade300
                          : Colors.grey.shade200,
                    ),
                    boxShadow: [
                      if (isNextStop)
                        BoxShadow(
                            color: Colors.blue.withOpacity(0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                    ]),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isNextStop)
                            Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade600,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Text("NEXT STOP",
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5)),
                            ),
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isNextStop
                                  ? FontWeight.w900
                                  : FontWeight.bold,
                              color: isReached
                                  ? Colors.grey.shade500
                                  : Colors.black87,
                              decoration: isReached && !isLast
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isReached
                            ? Colors.green.shade50
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        etaText,
                        style: TextStyle(
                            color: isReached
                                ? Colors.green.shade700
                                : Colors.blueGrey.shade800,
                            fontWeight: FontWeight.w900,
                            fontSize: 12),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPulsingBus() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.8, end: 1.2),
      duration: const Duration(seconds: 1),
      curve: Curves.easeInOut,
      builder: (context, scale, child) {
        return Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: Colors.blue.shade600,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.withOpacity(0.4),
                    blurRadius: 10,
                    spreadRadius: 2,
                  )
                ]),
            child:
                const Icon(Icons.directions_bus, color: Colors.white, size: 16),
          ),
        );
      },
    );
  }
}
