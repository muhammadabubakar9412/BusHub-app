import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

import '../driver/active_trip_screen.dart' show EtaEngine;
import 'bus_booking_screen.dart';
import 'user_profile_screen.dart';
import 'my_tickets_screen.dart';
import 'wallet_screen.dart';
import 'routes_screen.dart';
import 'support_screen.dart';

const String MAPBOX_ACCESS_TOKEN =
    'pk.eyJ1IjoiYWJ1YmFrYXItNTgxIiwiYSI6ImNtb2tkNzg5ajAxajcycHBoZ2c0MmU1YWkifQ.hC9xw3Sqc6mWhnRXpped1A';

class BusTracker {
  static Map<String, Map<String, dynamic>> data = {};
}

// =============================================================================
// USER DASHBOARD
// =============================================================================
class UserDashboard extends StatefulWidget {
  const UserDashboard({super.key});

  @override
  State<UserDashboard> createState() => _UserDashboardState();
}

class _UserDashboardState extends State<UserDashboard> {
  int _currentIndex = 0;
  final Color brandRed = const Color(0xFFD90429);
  final User? user = FirebaseAuth.instance.currentUser;

  final List<Widget> _screens = [
    const _HomeTab(),
    const MyTicketsScreen(),
    const UserProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 20,
              offset: const Offset(0, -5),
            )
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          selectedItemColor: brandRed,
          unselectedItemColor: Colors.grey.shade400,
          backgroundColor: Colors.white,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          unselectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          onTap: (index) => setState(() => _currentIndex = index),
          items: const [
            BottomNavigationBarItem(
                icon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.map_outlined)),
                activeIcon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.map_rounded)),
                label: "Home"),
            BottomNavigationBarItem(
                icon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.confirmation_number_outlined)),
                activeIcon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.confirmation_number_rounded)),
                label: "Tickets"),
            BottomNavigationBarItem(
                icon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.person_outline)),
                activeIcon: Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Icon(Icons.person_rounded)),
                label: "Profile"),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// HOME TAB — MAP & BUS LIST
// =============================================================================
class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  final Color brandRed = const Color(0xFFD90429);

  mapbox.MapboxMap? mapboxMap;
  mapbox.CircleAnnotationManager? circleAnnotationManager;
  mapbox.PointAnnotationManager? pointAnnotationManager;
  mapbox.PolylineAnnotationManager? polylineAnnotationManager;

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  StreamSubscription? _tripSubscription;

  List<Map<String, dynamic>> _liveBuses = [];
  Map<String, dynamic>? _activeRouteBusData;
  List<mapbox.Position> _activeRouteCoordinates = [];

  bool _isFetchingRoute = false;

  @override
  void dispose() {
    _tripSubscription?.cancel();
    _sheetController.dispose();
    super.dispose();
  }

  Future<void> _initializeMapManagers() async {
    if (mapboxMap == null) return;

    circleAnnotationManager ??=
        await mapboxMap!.annotations.createCircleAnnotationManager();
    pointAnnotationManager ??=
        await mapboxMap!.annotations.createPointAnnotationManager();
    polylineAnnotationManager ??=
        await mapboxMap!.annotations.createPolylineAnnotationManager();

    _enableLiveLocationAndFly();
    _listenForTripStartsAndMapMarkers();
  }

  Future<void> _enableLiveLocationAndFly() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) return;
    }

    mapboxMap?.location.updateSettings(mapbox.LocationComponentSettings(
      enabled: true,
      puckBearingEnabled: true,
    ));

    Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);

    mapboxMap?.flyTo(
      mapbox.CameraOptions(
        center: mapbox.Point(
            coordinates:
                mapbox.Position(position.longitude, position.latitude)),
        zoom: 14.5,
      ),
      mapbox.MapAnimationOptions(duration: 2000, startDelay: 0),
    );
  }

  Future<void> _updateMapVisuals() async {
    if (mapboxMap == null ||
        circleAnnotationManager == null ||
        pointAnnotationManager == null ||
        polylineAnnotationManager == null) return;

    await circleAnnotationManager!.deleteAll();
    await pointAnnotationManager!.deleteAll();
    await polylineAnnotationManager!.deleteAll();

    List<mapbox.CircleAnnotationOptions> circles = [];
    List<mapbox.PointAnnotationOptions> textLabels = [];

    if (_activeRouteCoordinates.isNotEmpty) {
      await polylineAnnotationManager!.create(mapbox.PolylineAnnotationOptions(
        geometry: mapbox.LineString(coordinates: _activeRouteCoordinates),
        lineColor: const Color(0xFF1967D2).value,
        lineWidth: 8.0,
        lineJoin: mapbox.LineJoin.ROUND,
      ));

      await polylineAnnotationManager!.create(mapbox.PolylineAnnotationOptions(
        geometry: mapbox.LineString(coordinates: _activeRouteCoordinates),
        lineColor: const Color(0xFF4A89F3).value,
        lineWidth: 5.0,
        lineJoin: mapbox.LineJoin.ROUND,
      ));
    }

    for (var bus in _liveBuses) {
      var locData = bus['currentLocation'];
      if (locData != null) {
        double lat = locData['lat'];
        double lng = locData['lng'];
        String vehicleNumber = bus['vehicleNumber']?.toString() ?? "Bus";

        circles.add(mapbox.CircleAnnotationOptions(
          geometry: mapbox.Point(coordinates: mapbox.Position(lng, lat)),
          circleRadius: 10.0,
          circleColor: brandRed.value,
          circleStrokeWidth: 2.0,
          circleStrokeColor: Colors.white.value,
        ));

        circles.add(mapbox.CircleAnnotationOptions(
          geometry: mapbox.Point(coordinates: mapbox.Position(lng, lat)),
          circleRadius: 20.0,
          circleColor: brandRed.withOpacity(0.25).value,
        ));

        textLabels.add(mapbox.PointAnnotationOptions(
          geometry: mapbox.Point(coordinates: mapbox.Position(lng, lat)),
          textField: vehicleNumber,
          textColor: Colors.black.value,
          textHaloColor: Colors.white.value,
          textHaloWidth: 2.0,
          textOffset: [0.0, -1.5],
        ));
      }
    }

    if (_activeRouteBusData != null) {
      if (_activeRouteBusData!['startPoint'] != null) {
        circles.add(_createStopMarker(
            mapbox.Position(_activeRouteBusData!['startPoint']['lng'],
                _activeRouteBusData!['startPoint']['lat']),
            Colors.green));
      }
      List stops = _activeRouteBusData!['stops'] ?? [];
      for (var stop in stops) {
        circles.add(_createStopMarker(mapbox.Position(stop['lng'], stop['lat']),
            stop['isReached'] == true ? Colors.grey : Colors.blue));
      }
      if (_activeRouteBusData!['endPoint'] != null) {
        circles.add(_createStopMarker(
            mapbox.Position(_activeRouteBusData!['endPoint']['lng'],
                _activeRouteBusData!['endPoint']['lat']),
            Colors.red));
      }
    }

    if (circles.isNotEmpty) await circleAnnotationManager!.createMulti(circles);
    if (textLabels.isNotEmpty)
      await pointAnnotationManager!.createMulti(textLabels);
  }

  mapbox.CircleAnnotationOptions _createStopMarker(
      mapbox.Position pos, Color color) {
    return mapbox.CircleAnnotationOptions(
      geometry: mapbox.Point(coordinates: pos),
      circleRadius: 8.0,
      circleColor: color.value,
      circleStrokeWidth: 2.0,
      circleStrokeColor: Colors.white.value,
    );
  }

  void _listenForTripStartsAndMapMarkers() {
    _tripSubscription = FirebaseFirestore.instance
        .collection('buses')
        .where('tripStatus', isEqualTo: 'active')
        .snapshots()
        .listen((snapshot) {
      _liveBuses = snapshot.docs
          .map((doc) => doc.data() as Map<String, dynamic>)
          .toList();
      _updateMapVisuals();
    });
  }

  double? _parseCoord(dynamic val) {
    if (val == null) return null;
    if (val is double) return val;
    if (val is int) return val.toDouble();
    if (val is String) return double.tryParse(val);
    return null;
  }

  Future<void> _onLocateBus(Map<String, dynamic> busData) async {
    if (_isFetchingRoute) return;
    setState(() => _isFetchingRoute = true);

    try {
      if (_sheetController.isAttached) {
        _sheetController.animateTo(0.15,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut);
      }

      _activeRouteBusData = busData;
      _activeRouteCoordinates.clear();

      List<mapbox.Position> waypoints = [];

      if (busData['startPoint'] != null) {
        double? lat = _parseCoord(busData['startPoint']['lat']);
        double? lng = _parseCoord(busData['startPoint']['lng']);
        if (lat != null && lng != null)
          waypoints.add(mapbox.Position(lng, lat));
      }

      List stops = busData['stops'] ?? [];
      for (var stop in stops) {
        double? lat = _parseCoord(stop['lat']);
        double? lng = _parseCoord(stop['lng']);
        if (lat != null && lng != null) {
          if (waypoints.isEmpty ||
              waypoints.last.lng != lng ||
              waypoints.last.lat != lat) {
            waypoints.add(mapbox.Position(lng, lat));
          }
        }
      }

      if (busData['endPoint'] != null) {
        double? lat = _parseCoord(busData['endPoint']['lat']);
        double? lng = _parseCoord(busData['endPoint']['lng']);
        if (lat != null && lng != null) {
          if (waypoints.isEmpty ||
              waypoints.last.lng != lng ||
              waypoints.last.lat != lat) {
            waypoints.add(mapbox.Position(lng, lat));
          }
        }
      }

      if (waypoints.length > 25) waypoints = waypoints.sublist(0, 25);

      if (waypoints.length > 1) {
        final coordStr = waypoints.map((p) => '${p.lng},${p.lat}').join(';');
        final url = Uri.parse(
            'https://api.mapbox.com/directions/v5/mapbox/driving/$coordStr?geometries=geojson&overview=full&access_token=$MAPBOX_ACCESS_TOKEN');

        final response = await http.get(url);

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['routes'] != null && data['routes'].isNotEmpty) {
            final geometry =
                data['routes'][0]['geometry']['coordinates'] as List;
            _activeRouteCoordinates =
                geometry.map((c) => mapbox.Position(c[0], c[1])).toList();
          }
        } else {
          // Fallback: start → end only
          final sp = waypoints.first;
          final ep = waypoints.last;
          final fbUrl = Uri.parse(
              'https://api.mapbox.com/directions/v5/mapbox/driving/${sp.lng},${sp.lat};${ep.lng},${ep.lat}?geometries=geojson&overview=full&access_token=$MAPBOX_ACCESS_TOKEN');
          final fbRes = await http.get(fbUrl);
          if (fbRes.statusCode == 200) {
            final fbData = json.decode(fbRes.body);
            if (fbData['routes'] != null && fbData['routes'].isNotEmpty) {
              final geo =
                  fbData['routes'][0]['geometry']['coordinates'] as List;
              _activeRouteCoordinates =
                  geo.map((c) => mapbox.Position(c[0], c[1])).toList();
            }
          } else {
            _activeRouteCoordinates = waypoints;
          }
        }
      }

      await _updateMapVisuals();

      var curr = busData['currentLocation'];
      if (curr != null) {
        double? currLat = _parseCoord(curr['lat']);
        double? currLng = _parseCoord(curr['lng']);
        if (currLat != null && currLng != null) {
          mapboxMap?.flyTo(
            mapbox.CameraOptions(
                center: mapbox.Point(
                    coordinates: mapbox.Position(currLng, currLat)),
                zoom: 14.5),
            mapbox.MapAnimationOptions(duration: 1500),
          );
        }
      }
    } catch (e) {
      debugPrint("Locate Route Error: $e");
    } finally {
      setState(() => _isFetchingRoute = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: mapbox.MapWidget(
            key: const ValueKey("userMapWidget"),
            styleUri: mapbox.MapboxStyles.MAPBOX_STREETS,
            onMapCreated: (map) => mapboxMap = map,
            onStyleLoadedListener: (style) => _initializeMapManagers(),
            cameraOptions: mapbox.CameraOptions(
              center:
                  mapbox.Point(coordinates: mapbox.Position(67.0011, 24.8607)),
              zoom: 11.0,
            ),
          ),
        ),
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.17,
          right: 15,
          child: FloatingActionButton(
            heroTag: "recenter",
            mini: true,
            backgroundColor: Colors.white,
            elevation: 4,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.my_location, color: brandRed),
            onPressed: () => _enableLiveLocationAndFly(),
          ),
        ),
        _buildDraggableBottomSheet(),
      ],
    );
  }

  Widget _buildDraggableBottomSheet() {
    return DraggableScrollableSheet(
      controller: _sheetController,
      initialChildSize: 0.4,
      minChildSize: 0.15,
      maxChildSize: 0.85,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF8F9FA),
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black26, blurRadius: 25, offset: Offset(0, -5))
            ],
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.only(top: 12),
            children: [
              Center(
                  child: Container(
                      width: 45,
                      height: 5,
                      decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(10)))),
              const SizedBox(height: 25),
              _buildQuickActions(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 30, 20, 15),
                child: Row(
                  children: [
                    const Text("Active Buses",
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: Color(0xFF2B2D42))),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.green.shade200)),
                      child: Row(
                        children: [
                          Icon(Icons.sensors,
                              color: Colors.green.shade700, size: 14),
                          const SizedBox(width: 6),
                          Text("Live Nearby",
                              style: TextStyle(
                                  color: Colors.green.shade800,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  ],
                ),
              ),
              _buildBusList(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _actionIcon(Icons.account_balance_wallet_rounded, "Wallet",
            Colors.orange.shade600, const WalletScreen()),
        _actionIcon(Icons.alt_route_rounded, "Routes", Colors.blue.shade600,
            const RoutesScreen()),
        _actionIcon(Icons.headset_mic_rounded, "Support", Colors.green.shade600,
            const SupportScreen()),
      ],
    );
  }

  Widget _actionIcon(IconData icon, String label, Color color, Widget page) {
    return GestureDetector(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: color.withOpacity(0.15),
                      blurRadius: 15,
                      offset: const Offset(0, 5))
                ]),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 10),
          Text(label,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildBusList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('buses')
          .where('tripStatus', isEqualTo: 'active')
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
              child: Padding(
                  padding: EdgeInsets.all(30.0),
                  child: CircularProgressIndicator()));
        }

        var docs = snapshot.data!.docs.toList();

        if (docs.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(40.0),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.bus_alert, size: 60, color: Colors.grey.shade300),
                  const SizedBox(height: 15),
                  Text("No active buses available.",
                      style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 15,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 40),
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          itemBuilder: (context, i) {
            Map<String, dynamic> data =
                docs[i].data() as Map<String, dynamic>? ?? {};
            return _StylishBusCard(
              key: ValueKey(docs[i].id),
              busId: docs[i].id,
              busData: data,
              isLocating: _isFetchingRoute &&
                  _activeRouteBusData?['vehicleNumber'] ==
                      data['vehicleNumber'],
              onLocateTap: () => _onLocateBus(data),
            );
          },
        );
      },
    );
  }
}

// =============================================================================
// STYLISH BUS CARD — ETA synced with EtaEngine
// =============================================================================
class _StylishBusCard extends StatefulWidget {
  final String busId;
  final Map<String, dynamic> busData;
  final VoidCallback onLocateTap;
  final bool isLocating;

  const _StylishBusCard({
    super.key,
    required this.busId,
    required this.busData,
    required this.onLocateTap,
    this.isLocating = false,
  });

  @override
  State<_StylishBusCard> createState() => _StylishBusCardState();
}

class _StylishBusCardState extends State<_StylishBusCard> {
  /// Rolling speed buffer — synced with EtaEngine (window = 5)
  final List<double> _speedHistory = [];

  @override
  Widget build(BuildContext context) {
    final Color brandRed = const Color(0xFFD90429);

    String vehicleNo =
        widget.busData['vehicleNumber']?.toString() ?? "Local Bus";
    String startPoint = widget.busData['startPoint']?['name'] ?? "Origin";
    String endPoint = widget.busData['endPoint']?['name'] ?? "Destination";

    String nextStopName = "Unknown";
    int etaMinutes = 0;
    double straightDistance = 0.0;
    bool isTraffic = false;

    var currLoc = widget.busData['currentLocation'];
    List stops = widget.busData['stops'] ?? [];
    Map<String, dynamic>? nextDestination;

    for (var stop in stops) {
      if (stop['isReached'] == false || stop['isReached'] == null) {
        nextDestination = stop as Map<String, dynamic>;
        break;
      }
    }
    nextDestination ??= widget.busData['endPoint'];

    if (nextDestination != null && currLoc != null) {
      nextStopName = nextDestination['name'] ?? "Destination";

      final double currentLat =
          double.tryParse(currLoc['lat'].toString()) ?? 0.0;
      final double currentLng =
          double.tryParse(currLoc['lng'].toString()) ?? 0.0;
      final double destLat =
          double.tryParse(nextDestination['lat'].toString()) ?? 0.0;
      final double destLng =
          double.tryParse(nextDestination['lng'].toString()) ?? 0.0;

      straightDistance =
          Geolocator.distanceBetween(currentLat, currentLng, destLat, destLng);

      // ── Use EtaEngine for speed smoothing ──────────────────────────────
      final double hwSpeed =
          currLoc['speed'] != null ? (currLoc['speed'] as num).toDouble() : 0.0;
      final double smoothed = EtaEngine.smoothedSpeed(_speedHistory, hwSpeed);
      final double effectiveSpeed = EtaEngine.effectiveSpeed(smoothed);

      isTraffic =
          smoothed <= EtaEngine.kMovingThresholdMps && straightDistance > 100;

      // Road distance = straight-line × city multiplier
      final double routedDistance =
          straightDistance * EtaEngine.kCityRoutingMultiplier;
      final eta = EtaEngine.etaFromMeters(routedDistance, smoothed);
      etaMinutes = eta.minutes;
    }

    String etaDisplay;
    if (currLoc == null) {
      etaDisplay = "Locating...";
    } else if (straightDistance < 80) {
      etaDisplay = "Arriving Now";
    } else {
      etaDisplay = "$etaMinutes min${etaMinutes > 1 ? 's' : ''}";
      if (isTraffic) etaDisplay += " (Traffic)";
    }

    String price = "0";
    if (stops.isNotEmpty) {
      price = stops[0]['segmentFare']?.toString() ?? "0";
    }

    int totalSeats =
        int.tryParse(widget.busData['totalSeats']?.toString() ?? "40") ?? 40;
    int bookedCount = widget.busData['bookedSeats'] is List
        ? (widget.busData['bookedSeats'] as List).length
        : (widget.busData['bookedSeats'] ?? 0);
    int availableSeats = widget.busData['availableSeats'] != null
        ? (int.tryParse(widget.busData['availableSeats'].toString()) ??
            totalSeats)
        : (totalSeats - bookedCount);
    if (availableSeats < 0) availableSeats = 0;

    Color seatsColor = availableSeats > 10
        ? Colors.green.shade600
        : (availableSeats > 0 ? Colors.orange.shade600 : brandRed);
    Color etaBadgeColor = isTraffic ? Colors.orange.shade50 : Colors.white;
    Color etaTextColor =
        isTraffic ? Colors.orange.shade900 : Colors.blueGrey.shade800;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade100, width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 20,
              offset: const Offset(0, 8))
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: brandRed.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10)),
                        child: Icon(Icons.directions_bus_rounded,
                            color: brandRed, size: 18)),
                    const SizedBox(width: 10),
                    Text(vehicleNo,
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                            color: Color(0xFF2B2D42))),
                  ],
                ),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12)),
                    child: Text("Rs. $price",
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: Colors.blue.shade700))),
              ],
            ),
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, thickness: 1)),

            // Route row
            Row(
              children: [
                const Icon(Icons.trip_origin, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(startPoint,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(Icons.arrow_forward_rounded,
                        color: Colors.grey.shade400, size: 20)),
                const Icon(Icons.location_on,
                    size: 18, color: Color(0xFFD90429)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(endPoint,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: 16),

            // Next stop + ETA
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blueGrey.shade100)),
              child: Row(
                children: [
                  Icon(Icons.my_location,
                      size: 16, color: Colors.blueGrey.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Next Stop",
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.blueGrey.shade500)),
                        Text(nextStopName,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Colors.blueGrey.shade900),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                        color: etaBadgeColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: isTraffic
                                ? Colors.orange.shade300
                                : Colors.blueGrey.shade200)),
                    child: Row(
                      children: [
                        Icon(isTraffic ? Icons.traffic : Icons.schedule,
                            size: 12, color: etaTextColor),
                        const SizedBox(width: 4),
                        Text(etaDisplay,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: etaTextColor)),
                      ],
                    ),
                  )
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seats + actions
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color: seatsColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: seatsColor.withOpacity(0.3))),
                  child: Row(
                    children: [
                      Icon(
                          availableSeats > 0
                              ? Icons.event_seat_rounded
                              : Icons.event_busy_rounded,
                          size: 16,
                          color: seatsColor),
                      const SizedBox(width: 6),
                      Text(
                          availableSeats > 0
                              ? "$availableSeats Seats Left"
                              : "Bus Full",
                          style: TextStyle(
                              color: seatsColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 12)),
                    ],
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: widget.onLocateTap,
                  child: Container(
                      height: 42,
                      width: 42,
                      decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12)),
                      child: widget.isLocating
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.my_location_rounded,
                              color: Colors.blue, size: 20)),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: availableSeats > 0
                      ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => BusBookingScreen(
                                    busId: widget.busId,
                                    busData: widget.busData,
                                  )))
                      : null,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2B2D42),
                      foregroundColor: Colors.white,
                      elevation: 5,
                      shadowColor: const Color(0xFF2B2D42).withOpacity(0.4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  child: const Text("Book",
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
