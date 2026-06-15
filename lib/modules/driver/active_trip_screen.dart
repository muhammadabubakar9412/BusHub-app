import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

const String MAPBOX_ACCESS_TOKEN =
    'pk.eyJ1IjoiYWJ1YmFrYXItNTgxIiwiYSI6ImNtb2tkNzg5ajAxajcycHBoZ2c0MmU1YWkifQ.hC9xw3Sqc6mWhnRXpped1A';

// ─────────────────────────────────────────────────────────────────────────────
// SHARED ETA ENGINE  (single source of truth — imported by all three modules)
// ─────────────────────────────────────────────────────────────────────────────
class EtaEngine {
  /// Rolling-average window (must match across all three screens).
  static const int kSpeedWindow = 5;

  /// Default city speed when the vehicle is effectively stopped (20 km/h → m/s).
  static const double kDefaultSpeedMps = 5.55;

  /// "Stopped" threshold: below 2 km/h → use default speed.
  static const double kMovingThresholdMps = 0.55;

  /// Straight-line → road distance multiplier used by the passenger screens.
  static const double kCityRoutingMultiplier = 1.35;

  // ── Rolling-average helper ────────────────────────────────────────────────
  static double smoothedSpeed(List<double> history, double newSample) {
    final clamped = newSample < 0 ? 0.0 : newSample;
    history.add(clamped);
    if (history.length > kSpeedWindow) history.removeAt(0);
    return history.reduce((a, b) => a + b) / history.length;
  }

  // ── Effective speed (never zero) ─────────────────────────────────────────
  static double effectiveSpeed(double smoothed) =>
      smoothed > kMovingThresholdMps ? smoothed : kDefaultSpeedMps;

  // ── ETA from a route-polyline distance in metres ──────────────────────────
  static ({int minutes, int seconds}) etaFromMeters(
      double metres, double smoothedSpeedMps) {
    final speed = effectiveSpeed(smoothedSpeedMps);
    final totalSec = (metres / speed).ceil();
    return (minutes: (totalSec / 60).ceil(), seconds: totalSec);
  }

  // ── Sum remaining polyline segment from [startIndex] ────────────────────
  static double remainingPolylineMeters(
      List<mapbox.Position> coords, int startIndex) {
    double total = 0;
    for (int i = startIndex; i < coords.length - 1; i++) {
      total += Geolocator.distanceBetween(
        coords[i].lat.toDouble(),
        coords[i].lng.toDouble(),
        coords[i + 1].lat.toDouble(),
        coords[i + 1].lng.toDouble(),
      );
    }
    return total;
  }

  // ── Straight-line fallback (used before polyline is ready) ───────────────
  static double straightLineWithOverhead(
      double fromLat, double fromLng, double toLat, double toLng) {
    return Geolocator.distanceBetween(fromLat, fromLng, toLat, toLng) *
        kCityRoutingMultiplier;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ACTIVE TRIP SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({super.key});

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  final Color accentBlue = const Color(0xFF567EBB);
  final User? currentUser = FirebaseAuth.instance.currentUser;

  bool isLoading = true;
  bool isTripStarted = false;
  bool _isRouteLineDrawn = false;

  String? selectedBusId;
  Map<String, dynamic>? selectedBusData;
  String? selectedConductorId;
  String? selectedConductorName;

  Map<String, bool> safetyChecklist = {
    'Tires & Pressure Checked': false,
    'Brakes Functioning': false,
    'Fuel Level OK': false,
    'Lights & Indicators Working': false,
  };

  StreamSubscription<Position>? _positionStream;
  StreamSubscription<DocumentSnapshot>? _busDocStream;
  Stream<QuerySnapshot>? _assignedBusesStream;
  Stream<QuerySnapshot>? _conductorsStream;

  mapbox.MapboxMap? mapboxMap;
  mapbox.CircleAnnotationManager? circleManager;
  mapbox.PolylineAnnotationManager? lineManager;

  // Route state
  List<mapbox.Position> _masterRouteCoordinates = [];
  mapbox.PolylineAnnotation? _routeOutlineAnnotation;
  mapbox.PolylineAnnotation? _routeFillAnnotation;
  mapbox.PolylineAnnotation? _routeTravelledAnnotation;
  int _lastClosestIndex = 0;

  bool isAtStop = false;
  Position? currentPosition;

  // Dashboard stats
  double _currentSpeedMps = 0.0;
  double _distanceToNextMeters = 0.0;
  int _etaMinutes = 0;
  int _etaSeconds = 0;

  // ── Shared speed history (EtaEngine rolling average) ─────────────────────
  final List<double> _speedHistory = [];

  // ETA refresh timer — fires every second
  Timer? _etaRefreshTimer;

  @override
  void initState() {
    super.initState();
    _initStreams();
    _checkIfAlreadyOnActiveTrip();
  }

  void _initStreams() {
    if (currentUser != null) {
      _assignedBusesStream = FirebaseFirestore.instance
          .collection('buses')
          .where('driverId', isEqualTo: currentUser!.uid)
          .snapshots();
    }
    _conductorsStream = FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'Conductor')
        .snapshots();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _busDocStream?.cancel();
    _etaRefreshTimer?.cancel();
    super.dispose();
  }

  // ── STARTUP ───────────────────────────────────────────────────────────────
  Future<void> _checkIfAlreadyOnActiveTrip() async {
    if (currentUser == null) {
      if (mounted) setState(() => isLoading = false);
      return;
    }

    final query = await FirebaseFirestore.instance
        .collection('buses')
        .where('driverId', isEqualTo: currentUser!.uid)
        .get();

    final activeDocs = query.docs
        .where((doc) => (doc.data())['tripStatus'] == 'active')
        .toList();

    if (activeDocs.isNotEmpty) {
      final doc = activeDocs.first;
      setState(() {
        selectedBusId = doc.id;
        selectedConductorId = doc.data()['conductorId'];
        selectedConductorName = doc.data()['conductorName'];
        isTripStarted = true;
      });
      _startLiveBusSync();
      _startLocationTracking();
    }

    if (mounted) setState(() => isLoading = false);
  }

  bool _isChecklistComplete() =>
      !safetyChecklist.values.contains(false) &&
      selectedBusId != null &&
      selectedConductorId != null;

  // ── TRIP CONTROL ──────────────────────────────────────────────────────────
  Future<void> _startTrip() async {
    if (selectedBusId == null || selectedConductorId == null) return;
    setState(() => isLoading = true);

    await FirebaseFirestore.instance
        .collection('buses')
        .doc(selectedBusId)
        .update({
      'tripStatus': 'active',
      'conductorId': selectedConductorId,
      'conductorName': selectedConductorName,
      'startTime': FieldValue.serverTimestamp(),
    });

    setState(() => isTripStarted = true);
    _startLiveBusSync();
    _startLocationTracking();
    setState(() => isLoading = false);
  }

  Future<void> _endTrip({bool adminForced = false}) async {
    _positionStream?.cancel();
    _busDocStream?.cancel();
    _etaRefreshTimer?.cancel();

    if (!adminForced && selectedBusId != null) {
      await FirebaseFirestore.instance
          .collection('buses')
          .doc(selectedBusId)
          .update({'tripStatus': 'completed'});
    }

    setState(() {
      isTripStarted = false;
      _isRouteLineDrawn = false;
      selectedBusId = null;
      selectedBusData = null;
      selectedConductorId = null;
      selectedConductorName = null;
      isAtStop = false;
      _masterRouteCoordinates.clear();
      _speedHistory.clear();
      safetyChecklist.updateAll((key, value) => false);
    });

    if (adminForced && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Trip was cancelled or reassigned by Admin.")));
    }
  }

  // ── LIVE SYNC ─────────────────────────────────────────────────────────────
  void _startLiveBusSync() {
    if (selectedBusId == null) return;
    _busDocStream?.cancel();
    _busDocStream = FirebaseFirestore.instance
        .collection('buses')
        .doc(selectedBusId)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && mounted) {
        setState(() {
          selectedBusData = snapshot.data() as Map<String, dynamic>;
          if (selectedBusData!['tripStatus'] != 'active') {
            _endTrip(adminForced: true);
          }
        });
        if (isTripStarted) {
          _drawMarkers();
          if (!_isRouteLineDrawn) _drawRoadRoute();
        }
      }
    });
  }

  // ── LOCATION TRACKING ─────────────────────────────────────────────────────
  void _startLocationTracking() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    mapboxMap?.location.updateSettings(mapbox.LocationComponentSettings(
      enabled: true,
      pulsingEnabled: true,
      puckBearingEnabled: true,
      puckBearing: mapbox.PuckBearing.HEADING,
    ));

    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 2),
    ).listen((Position position) {
      if (!mounted) return;

      // ── Use shared EtaEngine for rolling average ──────────────────────
      final smoothed = EtaEngine.smoothedSpeed(_speedHistory, position.speed);

      setState(() {
        currentPosition = position;
        _currentSpeedMps = smoothed;
      });

      if (selectedBusId != null) {
        FirebaseFirestore.instance
            .collection('buses')
            .doc(selectedBusId)
            .update({
          'currentLocation': {
            'lat': position.latitude,
            'lng': position.longitude,
            'heading': position.heading,
            // Store raw speed; passengers compute their own smoothed average
            'speed': position.speed < 0 ? 0.0 : position.speed,
          },
          'lastUpdated': FieldValue.serverTimestamp(),
        });

        _recenterCamera();
        _updateDynamicRouteLine(position);
        _recalculateETAFromRoute(position);
        _checkProximityToNextStop(position.latitude, position.longitude);
      }
    });

    // ETA refresh every second even when not moving
    _etaRefreshTimer?.cancel();
    _etaRefreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || currentPosition == null) return;
      _recalculateETAFromRoute(currentPosition!);
    });
  }

  // ── ETA (uses actual route polyline — synced formula) ────────────────────
  void _recalculateETAFromRoute(Position currentPos) {
    if (_masterRouteCoordinates.isEmpty) {
      _calculateETAFallback(currentPos);
      return;
    }

    final remaining = EtaEngine.remainingPolylineMeters(
        _masterRouteCoordinates, _lastClosestIndex);
    final eta = EtaEngine.etaFromMeters(remaining, _currentSpeedMps);

    if (mounted) {
      setState(() {
        _distanceToNextMeters = remaining;
        _etaSeconds = eta.seconds;
        _etaMinutes = eta.minutes;
      });
    }
  }

  void _calculateETAFallback(Position currentPos) {
    if (selectedBusData == null) return;

    List stops = selectedBusData!['stops'] ?? [];
    Map<String, dynamic>? nextTarget;
    int nextStopIndex = stops.indexWhere((s) => s['isReached'] == false);

    if (nextStopIndex != -1) {
      nextTarget = stops[nextStopIndex];
    } else if (selectedBusData!['endPoint'] != null &&
        selectedBusData!['endPoint']['isReached'] != true) {
      nextTarget = selectedBusData!['endPoint'];
    }

    if (nextTarget == null) return;

    final double destLat = (nextTarget['lat'] as num).toDouble();
    final double destLng = (nextTarget['lng'] as num).toDouble();

    final double routedDist = EtaEngine.straightLineWithOverhead(
        currentPos.latitude, currentPos.longitude, destLat, destLng);
    final eta = EtaEngine.etaFromMeters(routedDist, _currentSpeedMps);

    if (mounted) {
      setState(() {
        _distanceToNextMeters = routedDist;
        _etaSeconds = eta.seconds;
        _etaMinutes = eta.minutes;
      });
    }
  }

  // ── ROUTE LINE (dynamic trim as bus moves) ────────────────────────────────
  Future<void> _updateDynamicRouteLine(Position currentPos) async {
    if (_masterRouteCoordinates.isEmpty || lineManager == null) return;
    if (_routeOutlineAnnotation == null || _routeFillAnnotation == null) return;

    int closestIndex = _lastClosestIndex;
    double minDistance = double.infinity;

    int searchEnd = (_lastClosestIndex + 200 < _masterRouteCoordinates.length)
        ? _lastClosestIndex + 200
        : _masterRouteCoordinates.length;

    for (int i = _lastClosestIndex; i < searchEnd; i++) {
      double dist = Geolocator.distanceBetween(
        currentPos.latitude,
        currentPos.longitude,
        _masterRouteCoordinates[i].lat.toDouble(),
        _masterRouteCoordinates[i].lng.toDouble(),
      );
      if (dist < minDistance) {
        minDistance = dist;
        closestIndex = i;
      }
    }

    if (minDistance < 80) {
      _lastClosestIndex = closestIndex;

      List<mapbox.Position> remaining =
          _masterRouteCoordinates.sublist(closestIndex);
      remaining.insert(
          0, mapbox.Position(currentPos.longitude, currentPos.latitude));

      List<mapbox.Position> travelled =
          _masterRouteCoordinates.sublist(0, closestIndex + 1);

      if (remaining.length > 1) {
        _routeOutlineAnnotation!.geometry =
            mapbox.LineString(coordinates: remaining);
        _routeFillAnnotation!.geometry =
            mapbox.LineString(coordinates: remaining);
        await lineManager?.update(_routeOutlineAnnotation!);
        await lineManager?.update(_routeFillAnnotation!);
      }

      if (travelled.length > 1 && _routeTravelledAnnotation != null) {
        _routeTravelledAnnotation!.geometry =
            mapbox.LineString(coordinates: travelled);
        await lineManager?.update(_routeTravelledAnnotation!);
      }
    }
  }

  // ── CAMERA ────────────────────────────────────────────────────────────────
  void _recenterCamera() {
    if (currentPosition == null || mapboxMap == null) return;
    mapboxMap?.flyTo(
      mapbox.CameraOptions(
        center: mapbox.Point(
            coordinates: mapbox.Position(
                currentPosition!.longitude, currentPosition!.latitude)),
        zoom: 17.0,
        pitch: 60.0,
        bearing: currentPosition!.heading,
      ),
      mapbox.MapAnimationOptions(duration: 800),
    );
  }

  // ── STOP PROXIMITY ────────────────────────────────────────────────────────
  void _checkProximityToNextStop(double lat, double lng) async {
    if (isAtStop || selectedBusData == null) return;

    List stops = selectedBusData!['stops'] ?? [];
    int nextIndex = stops.indexWhere((s) => s['isReached'] == false);

    if (nextIndex != -1) {
      var target = stops[nextIndex];
      double dist =
          Geolocator.distanceBetween(lat, lng, target['lat'], target['lng']);
      if (dist < 50) {
        setState(() => isAtStop = true);
        _showStopReachedPopup(target['name'], nextIndex, stops);
      }
    } else {
      var endPoint = selectedBusData!['endPoint'];
      if (endPoint != null && endPoint['isReached'] != true) {
        double dist = Geolocator.distanceBetween(
            lat, lng, endPoint['lat'], endPoint['lng']);
        if (dist < 50) {
          setState(() => isAtStop = true);
          _showStopReachedPopup(
              endPoint['name'] ?? "Final Destination", -1, stops,
              isFinal: true);
        }
      }
    }
  }

  // ── MARKERS ───────────────────────────────────────────────────────────────
  Future<void> _drawMarkers() async {
    if (mapboxMap == null || selectedBusData == null) return;
    circleManager ??=
        await mapboxMap!.annotations.createCircleAnnotationManager();
    await circleManager?.deleteAll();

    if (selectedBusData!['startPoint'] != null) {
      _createCircle(
        mapbox.Position(selectedBusData!['startPoint']['lng'],
            selectedBusData!['startPoint']['lat']),
        Colors.green.shade600,
        outerColor: Colors.green.shade100,
      );
    }

    List stops = selectedBusData!['stops'] ?? [];
    for (int i = 0; i < stops.length; i++) {
      var stop = stops[i];
      bool reached = stop['isReached'] == true;
      _createCircle(
        mapbox.Position(stop['lng'], stop['lat']),
        reached ? Colors.grey.shade400 : const Color(0xFF1967D2),
        outerColor: reached ? Colors.grey.shade200 : Colors.blue.shade100,
        label: "${i + 1}",
      );
    }

    if (selectedBusData!['endPoint'] != null) {
      _createCircle(
        mapbox.Position(selectedBusData!['endPoint']['lng'],
            selectedBusData!['endPoint']['lat']),
        accentBlue,
        outerColor: Colors.red.shade100,
      );
    }
  }

  void _createCircle(mapbox.Position pos, Color color,
      {Color? outerColor, String? label}) {
    if (outerColor != null) {
      circleManager?.create(mapbox.CircleAnnotationOptions(
        geometry: mapbox.Point(coordinates: pos),
        circleColor: outerColor.value,
        circleRadius: 14.0,
        circleOpacity: 0.5,
      ));
    }
    circleManager?.create(mapbox.CircleAnnotationOptions(
      geometry: mapbox.Point(coordinates: pos),
      circleColor: color.value,
      circleRadius: 9.0,
      circleStrokeWidth: 2.5,
      circleStrokeColor: Colors.white.value,
    ));
  }

  // ── ROUTE DRAWING ─────────────────────────────────────────────────────────
  Future<void> _drawRoadRoute() async {
    if (mapboxMap == null || selectedBusData == null) return;

    lineManager ??=
        await mapboxMap!.annotations.createPolylineAnnotationManager();
    await lineManager?.deleteAll();

    List<mapbox.Position> waypoints = [];

    if (currentPosition != null) {
      waypoints.add(mapbox.Position(
          currentPosition!.longitude, currentPosition!.latitude));
    } else if (selectedBusData!['startPoint'] != null) {
      waypoints.add(mapbox.Position(selectedBusData!['startPoint']['lng'],
          selectedBusData!['startPoint']['lat']));
    }

    List stops = selectedBusData!['stops'] ?? [];
    for (var stop in stops) {
      if (stop['isReached'] != true) {
        waypoints.add(mapbox.Position(stop['lng'], stop['lat']));
      }
    }

    if (selectedBusData!['endPoint'] != null) {
      waypoints.add(mapbox.Position(selectedBusData!['endPoint']['lng'],
          selectedBusData!['endPoint']['lat']));
    }

    if (waypoints.length < 2) return;

    List<Future<List<mapbox.Position>>> futures = [];
    for (int i = 0; i < waypoints.length - 1; i++) {
      futures.add(_fetchRouteSegment(waypoints[i], waypoints[i + 1]));
    }

    List<List<mapbox.Position>> segments = await Future.wait(futures);
    List<mapbox.Position> fullRoute = [];
    for (var seg in segments) {
      fullRoute.addAll(seg);
    }

    if (fullRoute.isEmpty) return;

    _masterRouteCoordinates = fullRoute;
    _lastClosestIndex = 0;

    await lineManager?.create(mapbox.PolylineAnnotationOptions(
      geometry: mapbox.LineString(coordinates: _masterRouteCoordinates),
      lineColor: const Color(0xFF0D47A1).value,
      lineWidth: 12.0,
      lineJoin: mapbox.LineJoin.ROUND,
    ));

    _routeTravelledAnnotation =
        await lineManager?.create(mapbox.PolylineAnnotationOptions(
      geometry: mapbox.LineString(coordinates: _masterRouteCoordinates),
      lineColor: const Color(0xFF90CAF9).value,
      lineWidth: 7.0,
      lineJoin: mapbox.LineJoin.ROUND,
    ));

    _routeOutlineAnnotation =
        await lineManager?.create(mapbox.PolylineAnnotationOptions(
      geometry: mapbox.LineString(coordinates: _masterRouteCoordinates),
      lineColor: const Color(0xFF1565C0).value,
      lineWidth: 9.0,
      lineJoin: mapbox.LineJoin.ROUND,
    ));

    _routeFillAnnotation =
        await lineManager?.create(mapbox.PolylineAnnotationOptions(
      geometry: mapbox.LineString(coordinates: _masterRouteCoordinates),
      lineColor: const Color(0xFF42A5F5).value,
      lineWidth: 5.0,
      lineJoin: mapbox.LineJoin.ROUND,
    ));

    _isRouteLineDrawn = true;

    if (currentPosition != null) {
      _recalculateETAFromRoute(currentPosition!);
    }
  }

  Future<List<mapbox.Position>> _fetchRouteSegment(
      mapbox.Position start, mapbox.Position end) async {
    final url = Uri.parse('https://api.mapbox.com/directions/v5/mapbox/driving/'
        '${start.lng},${start.lat};${end.lng},${end.lat}'
        '?geometries=geojson&overview=full&steps=false'
        '&access_token=$MAPBOX_ACCESS_TOKEN');
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final coords = data['routes'][0]['geometry']['coordinates'] as List;
          return coords
              .map((c) => mapbox.Position(
                  (c[0] as num).toDouble(), (c[1] as num).toDouble()))
              .toList();
        }
      }
    } catch (e) {
      debugPrint("Directions API Error: $e");
    }
    return [start, end];
  }

  // ── EMERGENCY DIALOG ──────────────────────────────────────────────────────
  void _showEmergencyDialog() {
    String selectedType = "Accident";
    TextEditingController detailsController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, setDialogState) {
        return AlertDialog(
          scrollable: true,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.red, size: 28),
            const SizedBox(width: 10),
            const Text("Report Emergency",
                style: TextStyle(color: Colors.red, fontSize: 18)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedType,
                decoration: InputDecoration(
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8)),
                items: [
                  "Accident",
                  "Vehicle Breakdown",
                  "Medical Emergency",
                  "Severe Traffic",
                  "Security Issue",
                  "Other"
                ]
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (val) => setDialogState(() => selectedType = val!),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: detailsController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: "Additional Details (Optional)",
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(context);
                await FirebaseFirestore.instance.collection('emergencies').add({
                  'busId': selectedBusId,
                  'vehicleNumber': selectedBusData?['vehicleNumber'],
                  'driverId': currentUser?.uid,
                  'conductorId': selectedConductorId,
                  'type': selectedType,
                  'details': detailsController.text,
                  'status': 'unresolved',
                  'timestamp': FieldValue.serverTimestamp(),
                  'location': currentPosition != null
                      ? {
                          'lat': currentPosition!.latitude,
                          'lng': currentPosition!.longitude,
                        }
                      : null,
                });
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content:
                          Text("Emergency alert sent to Admin immediately."),
                      backgroundColor: Colors.red));
                }
              },
              child: const Text("SEND ALERT",
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            )
          ],
        );
      }),
    );
  }

  // ── STOP REACHED POPUP ────────────────────────────────────────────────────
  void _showStopReachedPopup(String stopName, int stopIndex, List currentStops,
      {bool isFinal = false}) {
    int waitSeconds = isFinal ? 0 : 120;
    Timer? countdownTimer;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          countdownTimer ??= Timer.periodic(
            const Duration(seconds: 1),
            (timer) {
              if (!mounted) {
                timer.cancel();
                return;
              }
              setDialogState(() {
                if (waitSeconds > 0)
                  waitSeconds--;
                else
                  timer.cancel();
              });
            },
          );

          String fmt(int s) {
            final m = (s / 60).floor();
            final sec = s % 60;
            return "${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}";
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(children: [
              Icon(Icons.check_circle, color: Colors.green.shade600, size: 30),
              const SizedBox(width: 10),
              const Text("Arrived!"),
            ]),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFinal
                      ? "You have arrived at:\n$stopName"
                      : "Arrived at:\n$stopName\n\nWait for passengers to board.",
                  style: const TextStyle(fontSize: 16),
                ),
                if (!isFinal) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: waitSeconds == 0
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: waitSeconds == 0
                                ? Colors.green.shade200
                                : Colors.red.shade200)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.timer,
                          // FIX: Added 'Colors.grey' for when waitSeconds is not 0
                          color: waitSeconds == 0 ? Colors.green : Colors.grey,
                        ),
                        Text(
                          waitSeconds == 0
                              ? "Ready to depart!"
                              : "Mandatory Wait: ${fmt(waitSeconds)}",
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: waitSeconds == 0
                                  ? Colors.green.shade800
                                  : accentBlue),
                        ),
                      ],
                    ),
                  ),
                ]
              ],
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: waitSeconds > 0
                        ? Colors.grey
                        : (isFinal ? accentBlue : Colors.blue.shade800),
                    minimumSize: const Size(double.infinity, 50)),
                onPressed: waitSeconds > 0
                    ? null
                    : () async {
                        countdownTimer?.cancel();
                        Navigator.pop(context);
                        if (!isFinal) {
                          currentStops[stopIndex]['isReached'] = true;
                          await FirebaseFirestore.instance
                              .collection('buses')
                              .doc(selectedBusId)
                              .update({'stops': currentStops});
                          setState(() {
                            selectedBusData!['stops'] = currentStops;
                            isAtStop = false;
                          });
                          _isRouteLineDrawn = false;
                          _drawMarkers();
                          _drawRoadRoute();
                        } else {
                          await _endTrip();
                        }
                      },
                child: Text(isFinal ? "END TRIP" : "CONTINUE ROUTE",
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              )
            ],
          );
        },
      ),
    ).then((_) => countdownTimer?.cancel());
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
          title: Text(isTripStarted ? "Navigation" : "Start Trip",
              style: const TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 1),
      body: isLoading
          ? Center(child: CircularProgressIndicator(color: accentBlue))
          : (isTripStarted ? _buildActiveTripUI() : _buildPreTripSetup()),
    );
  }

  // ── PRE-TRIP SETUP UI ─────────────────────────────────────────────────────
  Widget _buildPreTripSetup() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle("1. Your Assigned Schedule"),
          const SizedBox(height: 10),
          StreamBuilder<QuerySnapshot>(
            stream: _assignedBusesStream,
            builder: (context, snap) {
              if (!snap.hasData) return const CircularProgressIndicator();
              final idleBuses = snap.data!.docs.where((doc) {
                return (doc.data() as Map<String, dynamic>)['tripStatus'] ==
                    'idle';
              }).toList();

              if (idleBuses.isEmpty) {
                return _emptyCard("You have no shifts assigned to you today.");
              }

              return Column(
                children: idleBuses.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  bool isSelected = selectedBusId == doc.id;
                  return GestureDetector(
                    onTap: () => setState(() {
                      selectedBusId = doc.id;
                      selectedBusData = data;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color:
                                isSelected ? accentBlue : Colors.grey.shade200,
                            width: isSelected ? 2.5 : 1),
                        boxShadow: [
                          if (isSelected)
                            BoxShadow(
                                color: accentBlue.withOpacity(0.15),
                                blurRadius: 12,
                                offset: const Offset(0, 4))
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(children: [
                                  Icon(Icons.directions_bus_rounded,
                                      color:
                                          isSelected ? accentBlue : Colors.grey,
                                      size: 20),
                                  const SizedBox(width: 8),
                                  Text(data['vehicleNumber'] ?? 'Unknown Bus',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                ]),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: Text(
                                      "${data['shiftStart'] ?? '--'} – ${data['shiftEnd'] ?? '--'}",
                                      style: TextStyle(
                                          color: Colors.blue.shade700,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12)),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            Row(children: [
                              const Icon(Icons.trip_origin,
                                  size: 14, color: Colors.green),
                              const SizedBox(width: 6),
                              Text(data['startPoint']?['name'] ?? 'Unknown',
                                  style: const TextStyle(color: Colors.grey)),
                            ]),
                            const SizedBox(height: 4),
                            Row(children: [
                              const Icon(Icons.location_on,
                                  size: 14, color: Colors.red),
                              const SizedBox(width: 6),
                              Text(data['endPoint']?['name'] ?? 'Unknown',
                                  style: const TextStyle(color: Colors.grey)),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 20),
          _sectionTitle("2. Assign Conductor"),
          const SizedBox(height: 10),
          StreamBuilder<QuerySnapshot>(
            stream: _conductorsStream,
            builder: (context, snap) {
              if (!snap.hasData) return const CircularProgressIndicator();
              if (snap.data!.docs.isEmpty) {
                return _emptyCard("No conductors available.", isError: true);
              }
              return DropdownButtonFormField<String>(
                decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                    prefixIcon: const Icon(Icons.person_rounded)),
                hint: const Text("Select a Conductor"),
                value: selectedConductorId,
                items: snap.data!.docs.map((doc) {
                  final d = doc.data() as Map<String, dynamic>;
                  return DropdownMenuItem(
                    value: doc.id,
                    child: Text(d['name'] ?? d['fullName'] ?? 'Unknown',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  );
                }).toList(),
                onChanged: (val) => setState(() {
                  selectedConductorId = val;
                  if (val != null) {
                    final cData = snap.data!.docs
                        .firstWhere((d) => d.id == val)
                        .data() as Map<String, dynamic>;
                    selectedConductorName =
                        cData['name'] ?? cData['fullName'] ?? 'Unknown';
                  }
                }),
              );
            },
          ),
          const SizedBox(height: 20),
          _sectionTitle("3. Safety Checklist"),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200)),
            child: Column(
              children: safetyChecklist.keys.map((key) {
                bool checked = safetyChecklist[key]!;
                return CheckboxListTile(
                  activeColor: accentBlue,
                  title: Text(key,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color:
                              checked ? Colors.black : Colors.grey.shade700)),
                  secondary: Icon(
                      checked
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: checked ? Colors.green : Colors.grey),
                  value: checked,
                  onChanged: (val) =>
                      setState(() => safetyChecklist[key] = val ?? false),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 30),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            child: ElevatedButton.icon(
              icon: const Icon(Icons.navigation_rounded, color: Colors.white),
              label: const Text("START TRIP",
                  style: TextStyle(
                      fontSize: 16,
                      color: Colors.white,
                      fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _isChecklistComplete() ? accentBlue : Colors.grey,
                  minimumSize: const Size(double.infinity, 58),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  elevation: _isChecklistComplete() ? 4 : 0),
              onPressed: _isChecklistComplete() ? _startTrip : null,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ── ACTIVE TRIP UI ────────────────────────────────────────────────────────
  Widget _buildActiveTripUI() {
    List stops = selectedBusData?['stops'] ?? [];
    int nextIndex = stops.indexWhere((s) => s['isReached'] == false);

    String nextStopName = nextIndex != -1
        ? stops[nextIndex]['name']
        : (selectedBusData?['endPoint']?['name'] ?? 'Final Destination');

    int totalPoints = stops.length + 1;
    int pointsReached = nextIndex != -1 ? nextIndex : totalPoints;
    double progress = totalPoints > 0 ? pointsReached / totalPoints : 0;

    final double speedKmh = _currentSpeedMps * 3.6;
    final bool isStopped = _currentSpeedMps < EtaEngine.kMovingThresholdMps;

    // Format ETA
    String etaLabel;
    if (_etaMinutes < 1) {
      etaLabel = "${_etaSeconds}s";
    } else if (_etaMinutes >= 60) {
      final hrs = _etaMinutes ~/ 60;
      final mins = _etaMinutes % 60;
      etaLabel = "${hrs}h ${mins}m";
    } else {
      etaLabel = "${_etaMinutes} min";
    }

    String distLabel;
    if (_distanceToNextMeters >= 1000) {
      distLabel = "${(_distanceToNextMeters / 1000).toStringAsFixed(1)} km";
    } else {
      distLabel = "${_distanceToNextMeters.toStringAsFixed(0)} m";
    }

    return Stack(
      children: [
        // MAP
        mapbox.MapWidget(
          key: const ValueKey("ActiveMap"),
          onMapCreated: (map) => mapboxMap = map,
          onStyleLoadedListener: (style) {
            mapboxMap?.location.updateSettings(
              mapbox.LocationComponentSettings(
                enabled: true,
                pulsingEnabled: true,
                puckBearingEnabled: true,
                puckBearing: mapbox.PuckBearing.HEADING,
              ),
            );
            _drawMarkers();
            if (!_isRouteLineDrawn) _drawRoadRoute();
          },
        ),

        // SPEED BADGE
        Positioned(
          top: 16,
          left: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 3))
                ]),
            child: Column(
              children: [
                Text(speedKmh.toStringAsFixed(0),
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: isStopped ? Colors.grey : accentBlue)),
                Text("km/h",
                    style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),

        // STATUS BADGE
        Positioned(
          top: 16,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                  color: isStopped
                      ? Colors.orange.shade600
                      : Colors.green.shade600,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.2), blurRadius: 8)
                  ]),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                      isStopped
                          ? Icons.pause_circle_filled_rounded
                          : Icons.navigation_rounded,
                      color: Colors.white,
                      size: 14),
                  const SizedBox(width: 6),
                  Text(
                    isStopped ? "STOPPED" : "IN MOTION",
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),

        // SOS
        Positioned(
          left: 16,
          bottom: 270,
          child: FloatingActionButton.extended(
            heroTag: "sos_btn",
            backgroundColor: Colors.red.shade700,
            elevation: 6,
            icon: const Icon(Icons.warning_amber_rounded, color: Colors.white),
            label: const Text("SOS",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: _showEmergencyDialog,
          ),
        ),

        // RECENTER
        Positioned(
          right: 16,
          bottom: 270,
          child: FloatingActionButton(
            heroTag: "recenter_btn",
            backgroundColor: Colors.white,
            elevation: 6,
            onPressed: _recenterCamera,
            child:
                const Icon(Icons.my_location_rounded, color: Color(0xFF1967D2)),
          ),
        ),

        // BOTTOM PANEL
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
            decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 24,
                      offset: const Offset(0, -6))
                ],
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28))),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4)),
                ),

                // Next stop + ETA
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(Icons.location_on_rounded,
                                size: 12, color: Colors.grey.shade500),
                            const SizedBox(width: 4),
                            Text("NEXT STOP",
                                style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.1)),
                          ]),
                          const SizedBox(height: 4),
                          Text(nextStopName,
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  height: 1.2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                          color: isStopped
                              ? Colors.orange.shade50
                              : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: isStopped
                                  ? Colors.orange.shade200
                                  : Colors.blue.shade200)),
                      child: Column(
                        children: [
                          Text(etaLabel,
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                  color: isStopped
                                      ? Colors.orange.shade700
                                      : Colors.blue.shade700)),
                          Text(distLabel,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade500,
                                  fontSize: 11)),
                          if (isStopped)
                            Text("ETA growing",
                                style: TextStyle(
                                    fontSize: 9,
                                    color: Colors.orange.shade400,
                                    fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Progress bar
                Row(
                  children: [
                    Text("$pointsReached / $totalPoints stops",
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade500)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: Colors.grey.shade200,
                          valueColor: AlwaysStoppedAnimation<Color>(accentBlue),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text("${(progress * 100).toStringAsFixed(0)}%",
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: accentBlue)),
                  ],
                ),

                const SizedBox(height: 20),

                // End trip
                OutlinedButton.icon(
                  icon: const Icon(Icons.stop_circle_outlined,
                      color: Colors.red, size: 18),
                  label: const Text("END TRIP EARLY",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: BorderSide(color: Colors.red.shade200, width: 1.5),
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                      title: const Text("End Trip Early?"),
                      content: const Text(
                          "Are you sure you want to end this trip before reaching the final destination?"),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text("Cancel")),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _endTrip();
                          },
                          child: const Text("End Trip",
                              style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── HELPERS ───────────────────────────────────────────────────────────────
  Widget _sectionTitle(String title) => Text(title,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold));

  Widget _emptyCard(String msg, {bool isError = false}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: isError ? Colors.red.shade100 : Colors.grey.shade200)),
        child: Text(msg,
            style: TextStyle(color: isError ? Colors.red : Colors.grey)),
      );
}
