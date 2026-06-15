import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;

const Color kAdminMain = Color(0xFFD90429);
const String MAPBOX_ACCESS_TOKEN =
    'pk.eyJ1IjoiYWJ1YmFrYXItNTgxIiwiYSI6ImNtb2tkNzg5ajAxajcycHBoZ2c0MmU1YWkifQ.hC9xw3Sqc6mWhnRXpped1A';

class BusFleetTab extends StatefulWidget {
  const BusFleetTab({super.key});

  @override
  State<BusFleetTab> createState() => _BusFleetTabState();
}

class _BusFleetTabState extends State<BusFleetTab> {
  bool isManageView = false;

  mapbox.MapboxMap? _mapController;
  mapbox.CircleAnnotationManager? _circleManager;
  mapbox.PolylineAnnotationManager? _polylineManager;

  String? editingBusId;
  mapbox.Position? startPoint;
  String? startPointName;
  mapbox.Position? endPoint;
  String? endPointName;
  double endPointFare = 0.0;
  List<Map<String, dynamic>> manualStops = [];

  final TextEditingController _vehicleCtrl = TextEditingController();
  String? selectedDriverId;
  String? selectedDriverName;
  TimeOfDay? shiftStart;
  TimeOfDay? shiftEnd;

  // Helper to parse time strings back to TimeOfDay to prevent resetting to .now()
  TimeOfDay _parseTimeString(String? timeStr) {
    if (timeStr == null || timeStr.isEmpty || timeStr == "--") {
      return TimeOfDay.now();
    }
    try {
      final parts = timeStr.split(RegExp(r'[:\s]'));
      if (parts.length >= 2) {
        int h = int.parse(parts[0]);
        int m = int.parse(parts[1]);
        if (timeStr.toLowerCase().contains('pm') && h < 12) h += 12;
        if (timeStr.toLowerCase().contains('am') && h == 12) h = 0;
        return TimeOfDay(hour: h, minute: m);
      }
    } catch (e) {
      debugPrint("Time Parsing Error: $e");
    }
    return TimeOfDay.now();
  }

  Future<Iterable<Map<String, dynamic>>> _fetchSearchSuggestions(
      String query) async {
    if (query.isEmpty) return const Iterable<Map<String, dynamic>>.empty();
    const String karachiBbox = '66.7000,24.7000,67.4000,25.1000';
    final url = Uri.parse(
        'https://api.mapbox.com/geocoding/v5/mapbox.places/$query.json?access_token=$MAPBOX_ACCESS_TOKEN&autocomplete=true&limit=5&country=pk&bbox=$karachiBbox');

    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final features = data['features'] as List;
        return features
            .map((f) => {
                  'title': f['text'],
                  'subtitle': f['place_name'],
                  'lng': f['center'][0],
                  'lat': f['center'][1],
                })
            .toList();
      }
    } catch (e) {
      debugPrint("Geocoding Error: $e");
    }
    return const Iterable<Map<String, dynamic>>.empty();
  }

  Future<void> _fetchAndDrawActualRoute() async {
    if (startPoint == null) return;
    List<mapbox.Position> waypoints = [startPoint!];
    for (var stop in manualStops) {
      waypoints.add(mapbox.Position(stop['lng'], stop['lat']));
    }
    if (endPoint != null) waypoints.add(endPoint!);

    if (waypoints.length < 2) return;

    String coordinatesString =
        waypoints.map((p) => '${p.lng},${p.lat}').join(';');
    final url = Uri.parse(
        'https://api.mapbox.com/directions/v5/mapbox/driving/$coordinatesString?geometries=geojson&access_token=$MAPBOX_ACCESS_TOKEN');

    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['routes'] != null && data['routes'].isNotEmpty) {
          final geometry = data['routes'][0]['geometry']['coordinates'] as List;
          List<mapbox.Position> routeLine = geometry
              .map((coord) => mapbox.Position(coord[0], coord[1]))
              .toList();

          _polylineManager ??= await _mapController?.annotations
              .createPolylineAnnotationManager();
          await _polylineManager?.deleteAll();
          await _polylineManager?.create(mapbox.PolylineAnnotationOptions(
            geometry: mapbox.LineString(coordinates: routeLine),
            lineColor: Colors.blue.value,
            lineWidth: 5.0,
            lineJoin: mapbox.LineJoin.ROUND,
          ));
        }
      }
    } catch (e) {
      debugPrint("Directions API Error: $e");
    }
  }

  Future<void> _addCircleMarker(mapbox.Position pos, Color color,
      {bool updateRoute = true}) async {
    _circleManager ??=
        await _mapController?.annotations.createCircleAnnotationManager();
    await _circleManager?.create(mapbox.CircleAnnotationOptions(
      geometry: mapbox.Point(coordinates: pos),
      circleColor: color.value,
      circleRadius: 8.0,
      circleStrokeWidth: 2.0,
      circleStrokeColor: Colors.white.value,
    ));
    if (updateRoute) _fetchAndDrawActualRoute();
  }

  Future<void> _handleMapLongPress(Offset localPosition) async {
    if (_mapController == null) return;
    var point = await _mapController!.coordinateForPixel(
        mapbox.ScreenCoordinate(x: localPosition.dx, y: localPosition.dy));
    _processLocationSelection(point.coordinates);
  }

  void _processLocationSelection(mapbox.Position pos, {String? prefilledName}) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Assign Location Type",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.my_location, color: Colors.green),
                title: const Text("Set as Start Point"),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    startPoint = pos;
                    startPointName = prefilledName ?? "Start Point";
                  });
                  _addCircleMarker(pos, Colors.green);
                  _moveCamera(pos);
                  _showToast("Start point assigned");
                },
              ),
              ListTile(
                leading: const Icon(Icons.location_on, color: Colors.red),
                title: const Text("Set as End Point"),
                onTap: () {
                  Navigator.pop(ctx);
                  _promptEndPoint(pos, defaultName: prefilledName);
                },
              ),
              ListTile(
                leading: const Icon(Icons.add_circle, color: Colors.blue),
                title: const Text("Add as Intermediate Stop"),
                onTap: () {
                  Navigator.pop(ctx);
                  _promptStopName(pos, defaultName: prefilledName);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _moveCamera(mapbox.Position pos) {
    _mapController?.flyTo(
        mapbox.CameraOptions(
            center: mapbox.Point(coordinates: pos), zoom: 14.0),
        mapbox.MapAnimationOptions(duration: 1000));
  }

  void _promptEndPoint(mapbox.Position pos, {String? defaultName}) {
    String previousPointName = manualStops.isEmpty
        ? (startPointName ?? "Start Point")
        : manualStops.last['name'];
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        String name = defaultName ?? "";
        String price = "";
        return AlertDialog(
          title: const Text("Set End Point"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  onChanged: (v) => name = v,
                  decoration: InputDecoration(
                      labelText: "End Point Name",
                      hintText: defaultName,
                      prefixIcon: const Icon(Icons.location_on))),
              const SizedBox(height: 10),
              TextField(
                  onChanged: (v) => price = v,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: "Fare from $previousPointName (Rs)",
                      prefixIcon: const Icon(Icons.payments))),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Cancel")),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                if (name.isNotEmpty && price.isNotEmpty) {
                  setState(() {
                    endPoint = pos;
                    endPointName = name;
                    endPointFare = double.tryParse(price) ?? 0.0;
                  });
                  _addCircleMarker(pos, Colors.red);
                  _moveCamera(pos);
                  _showToast("End point assigned");
                  Navigator.pop(ctx);
                } else {
                  _showToast("Please enter both name and fare");
                }
              },
              child:
                  const Text("Confirm", style: TextStyle(color: Colors.white)),
            )
          ],
        );
      },
    );
  }

  void _promptStopName(mapbox.Position pos, {String? defaultName}) {
    String previousPointName = manualStops.isEmpty
        ? (startPointName ?? "Start Point")
        : manualStops.last['name'];
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        String name = defaultName ?? "";
        String price = "";
        return AlertDialog(
          title: const Text("New Bus Stop"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  onChanged: (v) => name = v,
                  decoration: InputDecoration(
                      labelText: "Stop Name",
                      hintText: defaultName,
                      prefixIcon: const Icon(Icons.directions_bus))),
              const SizedBox(height: 10),
              TextField(
                  onChanged: (v) => price = v,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: "Fare from $previousPointName (Rs)",
                      prefixIcon: const Icon(Icons.payments))),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Cancel")),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
              onPressed: () {
                if (name.isNotEmpty && price.isNotEmpty) {
                  setState(() => manualStops.add({
                        'name': name,
                        'segmentFare': double.tryParse(price) ?? 0.0,
                        'lat': pos.lat,
                        'lng': pos.lng,
                        'isReached': false
                      }));
                  _addCircleMarker(pos, Colors.blue);
                  Navigator.pop(ctx);
                } else {
                  _showToast("Please enter both name and fare");
                }
              },
              child:
                  const Text("Confirm", style: TextStyle(color: Colors.white)),
            )
          ],
        );
      },
    );
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 100, left: 20, right: 20)));
  }

  Future<void> _selectTime(BuildContext context, bool isStart) async {
    final TimeOfDay? picked =
        await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (picked != null) {
      setState(() {
        if (isStart) {
          shiftStart = picked;
        } else {
          shiftEnd = picked;
        }
      });
    }
  }

  Future<void> _zoomIn() async {
    if (_mapController != null) {
      final state = await _mapController!.getCameraState();
      _mapController!.setCamera(mapbox.CameraOptions(zoom: (state.zoom) + 1.0));
    }
  }

  Future<void> _zoomOut() async {
    if (_mapController != null) {
      final state = await _mapController!.getCameraState();
      _mapController!.setCamera(mapbox.CameraOptions(zoom: (state.zoom) - 1.0));
    }
  }

  Future<void> _loadRouteForEditing(DocumentSnapshot doc) async {
    final data = doc.data() as Map<String, dynamic>;

    setState(() {
      editingBusId = doc.id;
      _vehicleCtrl.text = data['vehicleNumber']?.toString() ?? '';
      selectedDriverId = data['driverId'];
      selectedDriverName = data['driverName'];

      if (data['startPoint'] != null) {
        startPoint = mapbox.Position(
            data['startPoint']['lng'], data['startPoint']['lat']);
        startPointName = data['startPoint']['name'];
      }
      if (data['endPoint'] != null) {
        endPoint =
            mapbox.Position(data['endPoint']['lng'], data['endPoint']['lat']);
        endPointName = data['endPoint']['name'];
        endPointFare = (data['endPoint']['segmentFare'] ?? 0.0).toDouble();
      }
      manualStops = List<Map<String, dynamic>>.from(data['stops'] ?? []);
      isManageView = false;
    });

    _showToast("Loading route for editing...");
    await _circleManager?.deleteAll();
    await _polylineManager?.deleteAll();

    if (startPoint != null) {
      await _addCircleMarker(startPoint!, Colors.green, updateRoute: false);
    }
    for (var stop in manualStops) {
      await _addCircleMarker(
          mapbox.Position(stop['lng'], stop['lat']), Colors.blue,
          updateRoute: false);
    }
    if (endPoint != null) {
      await _addCircleMarker(endPoint!, Colors.red, updateRoute: false);
    }

    _fetchAndDrawActualRoute();
    if (startPoint != null) _moveCamera(startPoint!);
  }

  Future<void> _seedDefaultBuses() async {
    _showToast("Seeding Peoples Bus Service Routes...");
    final firestore = FirebaseFirestore.instance;
    double baseLat = 24.8607;
    double baseLng = 67.0011;

    List<Map<String, dynamic>> routesToSeed = [
      {
        'num': '1',
        'vehicle': 'KHI-001',
        'stops': [
          'Khokrapar',
          'Saudabd',
          'RCD Ground',
          'Kalaboard',
          'Malir Halt',
          'Colony Gate',
          'Nata Khan Bridge',
          'Drigh Road Station',
          'PAF Base Faisal',
          'Laal Kothi',
          'Karsaz',
          'Nursery',
          'FTC',
          'Regent Plaza',
          'Metropole',
          'Fawwara Chowk',
          'Arts Council',
          'Shaheen Complex',
          'I.I.Chundrigar',
          'Tower',
          'Fisheries',
          'Dockyard'
        ]
      },
      {
        'num': '2',
        'vehicle': 'KHI-002',
        'stops': [
          'Power House',
          'UP Mor',
          'Nagan Chowrangi',
          'Shafiq Morr',
          'Sohrab Goth',
          'Gulshan Chowrangi',
          'NIPA',
          'Johar Morr',
          'COD',
          'Drigh Road Station',
          'Colony Gate',
          'Shah Faisal Colony',
          'Singer Chowrangi',
          'Khaddi Stop',
          'Indus Hospital'
        ]
      },
      {
        'num': '3',
        'vehicle': 'KHI-003',
        'stops': [
          'Power House',
          'UP More',
          'Nagan Chowrangi',
          'Sakhi Hasan',
          '5 Star Chowrangi',
          'KDA Chowrangi',
          'Board Office',
          'Nazimabad Eid Gah Ground',
          'Liaquatabad 10 Number',
          'Essa Nagri',
          'Civic Centre',
          'National stadium',
          'Karsaz',
          'Nursery',
          'FTC',
          'Korangi Road',
          'KPT Interchange upto Shan Chowrangi',
          'Nasir Jump'
        ]
      },
      {
        'num': '4',
        'vehicle': 'KHI-004',
        'stops': [
          'Power House',
          'UP Mor',
          'Nagan Chowrangi',
          'Shafiq Mor',
          'Sohrab Goth',
          'Water Pump',
          'Ayesha Manzil',
          'Karimabad',
          'Liaqautabad 10',
          'Laloo Khait',
          'Teen Hati',
          'Jehangir Road',
          'Numaish',
          'Mobile Market',
          'Urdu Bazar',
          'Civil Hospital',
          'City Court',
          'Light House',
          'Bolton Market',
          'Tower',
          'Keamari'
        ]
      },
      {
        'num': '8',
        'vehicle': 'KHI-008',
        'stops': [
          'Yousuf Goth',
          'Naval Colony',
          'Baldia',
          'Sher Shah',
          'Gulbai',
          'Agra Taj Colony',
          'Daryabad',
          'Jinnah Brige',
          'Tower'
        ]
      },
      {
        'num': '9',
        'vehicle': 'KHI-009',
        'stops': [
          'Gulshan e Hadeed',
          'Salah Uddin Ayubi Road',
          'Allah Wali Chowrangi',
          'National Highway 5',
          'Steel Mill More',
          'Port Bin Qasim More',
          'Razzakabad',
          'Abdullah Goth',
          'Chowkundi More',
          'Fast University',
          'Bhains Colony More',
          'Manzil Pump',
          'Quaidabad',
          'Murghi Khana',
          'Prince Aly Boys School',
          'Nadra Center Malir',
          'Malir Session Court',
          'Malir 15',
          'Kalaboard',
          'Malir Halt',
          'Colony Gate',
          'Nata Khan Bridge',
          'Drigh Road Station',
          'PAF Base Faisal',
          'Laal Kothi',
          'Karsaz',
          'Nursery',
          'FTC',
          'Regent Plaza',
          'Metropole',
          'Fawwara Chowk',
          'Arts Council',
          'Shaheen Complex',
          'I.I.Chundrigar',
          'Tower'
        ]
      },
      {
        'num': '10',
        'vehicle': 'KHI-010',
        'stops': [
          'Numaish Chowrangi',
          'Mobile Market',
          'Metropole',
          'Frere Hall',
          'Teen Talwar',
          'Do TalwarAbdullah Shah Ghazi',
          'Dolmen Mall',
          'Clock Tower DHA',
          '26 Street',
          'Masjid-e-Ayesha',
          'Rahat Park',
          'KPT Inter change',
          'Korangi Crossing',
          'CBM University',
          'Parco',
          'Ibrahim Hyderi'
        ]
      }
    ];

    for (int r = 0; r < routesToSeed.length; r++) {
      var route = routesToSeed[r];
      List<String> allStops = route['stops'];
      double rLat = baseLat + (r * 0.005);
      double rLng = baseLng + (r * 0.005);

      List<Map<String, dynamic>> intermediateStops = [];
      for (int i = 1; i < allStops.length - 1; i++) {
        intermediateStops.add({
          'name': allStops[i],
          'segmentFare': 20.0,
          'lat': rLat + (i * 0.001),
          'lng': rLng + (i * 0.001),
          'isReached': false
        });
      }

      await firestore.collection('buses').add({
        'vehicleNumber': route['vehicle'],
        'driverId': 'mock_driver_${route['num']}',
        'driverName': 'Unassigned (Route ${route['num']})',
        'shiftStart': '08:00 AM',
        'shiftEnd': '06:00 PM',
        'startPoint': {'name': allStops.first, 'lat': rLat, 'lng': rLng},
        'endPoint': {
          'name': allStops.last,
          'lat': rLat + ((allStops.length - 1) * 0.001),
          'lng': rLng + ((allStops.length - 1) * 0.001),
          'segmentFare': 50.0
        },
        'stops': intermediateStops,
        'currentLocation': {'lat': rLat, 'lng': rLng},
        'tripStatus': 'idle',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    _showToast("Seeded 7 Official Routes Successfully!");
  }

  void _showSaveSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              left: 25,
              right: 25,
              top: 25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                  child: Text(
                      editingBusId != null
                          ? "Update Route Details"
                          : "Assign Route Details",
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold))),
              const SizedBox(height: 20),
              TextField(
                  controller: _vehicleCtrl,
                  decoration: const InputDecoration(
                      labelText: "Vehicle Number",
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.directions_bus))),
              const SizedBox(height: 15),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .where('role', isEqualTo: 'Driver')
                    .snapshots(),
                builder: (context, snapshot) {
                  // FIX: Added fixed height container to prevent BottomSheet from blinking/jumping during data fetch
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 60,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  List<DropdownMenuItem<String>> dropdownItems = [];
                  if (snapshot.hasData) {
                    dropdownItems = snapshot.data!.docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>? ?? {};
                      return DropdownMenuItem<String>(
                          value: doc.id,
                          child: Text(data['name']?.toString() ?? 'Unknown'));
                    }).toList();
                  }

                  bool driverExists = dropdownItems
                      .any((item) => item.value == selectedDriverId);
                  if (!driverExists && selectedDriverId != null) {
                    dropdownItems.add(DropdownMenuItem(
                        value: selectedDriverId,
                        child: Text(
                            selectedDriverName ?? 'Unknown / Unassigned')));
                  }
                  if (dropdownItems.isEmpty) {
                    dropdownItems.add(const DropdownMenuItem(
                        value: null, child: Text('No drivers available')));
                  }

                  return DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                        labelText: "Select Driver",
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person)),
                    value: selectedDriverId,
                    items: dropdownItems,
                    onChanged: (val) {
                      setModalState(() {
                        selectedDriverId = val;
                        if (val != null && snapshot.hasData) {
                          try {
                            final selectedDoc = snapshot.data!.docs
                                .firstWhere((d) => d.id == val);
                            selectedDriverName = (selectedDoc.data()
                                    as Map<String, dynamic>)['name']
                                ?.toString();
                          } catch (e) {}
                        }
                      });
                    },
                  );
                },
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                      child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time),
                          label:
                              Text(shiftStart?.format(context) ?? "Start Time"),
                          onPressed: () async {
                            await _selectTime(context, true);
                            setModalState(() {});
                          })),
                  const SizedBox(width: 10),
                  Expanded(
                      child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time_filled),
                          label: Text(shiftEnd?.format(context) ?? "End Time"),
                          onPressed: () async {
                            await _selectTime(context, false);
                            setModalState(() {});
                          })),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: kAdminMain,
                    minimumSize: const Size(double.infinity, 50)),
                onPressed: () async {
                  if (_vehicleCtrl.text.isNotEmpty &&
                      selectedDriverId != null) {
                    Map<String, dynamic> routeData = {
                      'vehicleNumber': _vehicleCtrl.text.trim(),
                      'driverId': selectedDriverId,
                      'driverName': selectedDriverName,
                      'shiftStart': shiftStart?.format(context) ?? "--",
                      'shiftEnd': shiftEnd?.format(context) ?? "--",
                      'startPoint': {
                        'name': startPointName ?? 'Start',
                        'lat': startPoint!.lat,
                        'lng': startPoint!.lng
                      },
                      'endPoint': {
                        'name': endPointName ?? 'End',
                        'lat': endPoint!.lat,
                        'lng': endPoint!.lng,
                        'segmentFare': endPointFare
                      },
                      'stops': manualStops,
                      'tripStatus': 'idle',
                    };

                    if (editingBusId != null) {
                      await FirebaseFirestore.instance
                          .collection('buses')
                          .doc(editingBusId)
                          .update(routeData);
                      _showToast("Route Re-Routed & Updated (Set to Idle)!");
                    } else {
                      routeData['currentLocation'] = {
                        'lat': startPoint!.lat,
                        'lng': startPoint!.lng
                      };
                      routeData['createdAt'] = FieldValue.serverTimestamp();
                      await FirebaseFirestore.instance
                          .collection('buses')
                          .add(routeData);
                      _showToast("New Scheduled Route Deployed!");
                    }

                    if (ctx.mounted) Navigator.pop(ctx);
                    setState(() {
                      startPoint = null;
                      startPointName = null;
                      endPoint = null;
                      endPointName = null;
                      endPointFare = 0.0;
                      manualStops.clear();
                      _circleManager?.deleteAll();
                      _polylineManager?.deleteAll();
                      _vehicleCtrl.clear();
                      selectedDriverId = null;
                      selectedDriverName = null;
                      shiftStart = null;
                      shiftEnd = null;
                      editingBusId = null;
                      isManageView = true;
                    });
                  } else {
                    _showToast("Please fill all details and select a driver.");
                  }
                },
                child: Text(
                    editingBusId != null
                        ? "Update & Push Route"
                        : "Confirm Assignment",
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
              const SizedBox(height: 30),
            ],
          ),
        );
      }),
    );
  }

  // ==========================================
  // QUICK EDIT SHEET (VEHICLE & FARES)
  // ==========================================
  void _showQuickEditSheet(String docId, Map<String, dynamic> data) {
    TextEditingController vCtrl =
        TextEditingController(text: data['vehicleNumber']?.toString() ?? '');
    List<Map<String, dynamic>> tempStops =
        List<Map<String, dynamic>>.from(data['stops'] ?? []);
    Map<String, dynamic> tempEndPoint =
        Map<String, dynamic>.from(data['endPoint'] ?? {});
    double endFare = (tempEndPoint['segmentFare'] ?? 0.0).toDouble();

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        builder: (ctx) => StatefulBuilder(builder: (context, setModalState) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                  left: 20,
                  right: 20,
                  top: 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.85),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text("Quick Edit: Vehicle & Fares",
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 15),
                      TextField(
                        controller: vCtrl,
                        decoration: const InputDecoration(
                            labelText: "Vehicle Number",
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.directions_bus)),
                      ),
                      const SizedBox(height: 15),
                      const Align(
                          alignment: Alignment.centerLeft,
                          child: Text("Stop Fares (Rs)",
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.blue))),
                      const Divider(),

                      // Scrollable List of Stops
                      Expanded(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            ...List.generate(tempStops.length, (index) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                        flex: 2,
                                        child: Text(tempStops[index]['name'],
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w500))),
                                    Expanded(
                                      flex: 1,
                                      child: TextFormField(
                                        initialValue: tempStops[index]
                                                ['segmentFare']
                                            .toString(),
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            isDense: true,
                                            border: OutlineInputBorder(),
                                            prefixText: "Rs "),
                                        onChanged: (val) {
                                          tempStops[index]['segmentFare'] =
                                              double.tryParse(val) ?? 0.0;
                                        },
                                      ),
                                    )
                                  ],
                                ),
                              );
                            }),

                            // Final End Point Fare
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: 10, top: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                      flex: 2,
                                      child: Text(
                                          "END: ${tempEndPoint['name']}",
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Colors.red))),
                                  Expanded(
                                    flex: 1,
                                    child: TextFormField(
                                      initialValue: endFare.toString(),
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          isDense: true,
                                          border: OutlineInputBorder(),
                                          prefixText: "Rs "),
                                      onChanged: (val) {
                                        endFare = double.tryParse(val) ?? 0.0;
                                      },
                                    ),
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(height: 15),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: kAdminMain,
                            minimumSize: const Size(double.infinity, 50)),
                        onPressed: () async {
                          tempEndPoint['segmentFare'] = endFare;
                          await FirebaseFirestore.instance
                              .collection('buses')
                              .doc(docId)
                              .update({
                            'vehicleNumber': vCtrl.text.trim(),
                            'stops': tempStops,
                            'endPoint': tempEndPoint,
                          });
                          _showToast("Vehicle & Fares Updated!");
                          Navigator.pop(ctx);
                        },
                        child: const Text("Save Changes",
                            style:
                                TextStyle(color: Colors.white, fontSize: 16)),
                      ),
                      const SizedBox(height: 15),
                    ],
                  ),
                ),
              );
            }));
  }

  void _showManageDriverSheet(String docId, Map<String, dynamic> currentData) {
    String? tempDriverId = currentData['driverId'];
    String? tempDriverName = currentData['driverName'];

    // FIX: Parse existing saved time values from database instead of defaulting to .now()
    TimeOfDay tStart = _parseTimeString(currentData['shiftStart']?.toString());
    TimeOfDay tEnd = _parseTimeString(currentData['shiftEnd']?.toString());

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        builder: (ctx) => StatefulBuilder(builder: (context, setModalState) {
              return Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom,
                    left: 25,
                    right: 25,
                    top: 25),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text("Manage Driver & Shift",
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 20),
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('users')
                          .where('role', isEqualTo: 'Driver')
                          .snapshots(),
                      builder: (context, snapshot) {
                        // FIX: Ensure placeholder sizing to prevent layout jumping (lag blink) when fetching data
                        if (!snapshot.hasData) {
                          return const SizedBox(
                            height: 60,
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }

                        List<DropdownMenuItem<String>> dropdownItems = [];
                        if (snapshot.hasData) {
                          dropdownItems = snapshot.data!.docs.map((doc) {
                            final data =
                                doc.data() as Map<String, dynamic>? ?? {};
                            return DropdownMenuItem<String>(
                                value: doc.id,
                                child: Text(
                                    data['name']?.toString() ?? 'Unknown'));
                          }).toList();
                        }
                        bool driverExists = dropdownItems
                            .any((item) => item.value == tempDriverId);
                        if (!driverExists && tempDriverId != null) {
                          dropdownItems.add(DropdownMenuItem(
                              value: tempDriverId,
                              child: Text(
                                  tempDriverName ?? 'Unknown / Unassigned')));
                        }
                        return DropdownButtonFormField<String>(
                          decoration: const InputDecoration(
                              labelText: "Change Driver",
                              border: OutlineInputBorder()),
                          value: tempDriverId,
                          items: dropdownItems,
                          onChanged: (val) {
                            setModalState(() {
                              tempDriverId = val;
                              if (val != null && snapshot.hasData) {
                                try {
                                  final doc = snapshot.data!.docs
                                      .firstWhere((d) => d.id == val);
                                  tempDriverName = (doc.data()
                                      as Map<String, dynamic>)['name'];
                                } catch (e) {}
                              }
                            });
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 15),
                    Row(
                      children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                      context: context, initialTime: tStart);
                                  if (picked != null) {
                                    setModalState(() => tStart = picked);
                                  }
                                },
                                child:
                                    Text("Start: ${tStart.format(context)}"))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                      context: context, initialTime: tEnd);
                                  if (picked != null) {
                                    setModalState(() => tEnd = picked);
                                  }
                                },
                                child: Text("End: ${tEnd.format(context)}"))),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue.shade800,
                          minimumSize: const Size(double.infinity, 50)),
                      onPressed: () async {
                        await FirebaseFirestore.instance
                            .collection('buses')
                            .doc(docId)
                            .update({
                          'driverId': tempDriverId,
                          'driverName': tempDriverName,
                          'shiftStart': tStart.format(context),
                          'shiftEnd': tEnd.format(context),
                          'tripStatus': 'idle',
                        });
                        _showToast("Driver & Shift Updated!");
                        Navigator.pop(ctx);
                      },
                      child: const Text("Save Changes",
                          style: TextStyle(color: Colors.white)),
                    ),
                    const SizedBox(height: 25),
                  ],
                ),
              );
            }));
  }

  Widget _buildManageView() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('buses')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text("No routes deployed yet."));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(15),
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            final doc = snapshot.data!.docs[index];
            final data = doc.data() as Map<String, dynamic>? ?? {};

            String vehicleNum = data['vehicleNumber']?.toString() ?? "Unknown";
            String driverName = data['driverName']?.toString() ?? "Unassigned";
            String shift = "${data['shiftStart']} - ${data['shiftEnd']}";
            String tripStatus = data['tripStatus']?.toString() ?? "unknown";
            String spName = (data['startPoint'] as Map?)?['name']?.toString() ??
                "Unknown Start";
            String epName = (data['endPoint'] as Map?)?['name']?.toString() ??
                "Unknown End";

            return Card(
              margin: const EdgeInsets.only(bottom: 15),
              elevation: 3,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)),
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Vehicle: $vehicleNum",
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                              color: tripStatus == 'active'
                                  ? Colors.green
                                  : (tripStatus == 'idle'
                                      ? Colors.orange
                                      : Colors.grey),
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(tripStatus.toUpperCase(),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                        )
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text("Driver: $driverName  |  Shift: $shift",
                        style: const TextStyle(color: Colors.grey)),
                    const Divider(),
                    Row(children: [
                      const Icon(Icons.route, size: 18, color: Colors.blue),
                      const SizedBox(width: 5),
                      Expanded(child: Text("$spName ➔ $epName"))
                    ]),
                    const SizedBox(height: 10),

                    // BUTTON WRAP TO PREVENT OVERFLOW
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 4.0,
                      alignment: WrapAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                            onPressed: () =>
                                _showManageDriverSheet(doc.id, data),
                            icon:
                                const Icon(Icons.person, color: Colors.orange),
                            label: const Text("Shift",
                                style: TextStyle(color: Colors.orange))),
                        TextButton.icon(
                            onPressed: () => _showQuickEditSheet(doc.id, data),
                            icon:
                                const Icon(Icons.edit_note, color: Colors.teal),
                            label: const Text("Fares/Bus",
                                style: TextStyle(color: Colors.teal))),
                        TextButton.icon(
                            onPressed: () => _loadRouteForEditing(doc),
                            icon:
                                const Icon(Icons.alt_route, color: Colors.blue),
                            label: const Text("Re-route",
                                style: TextStyle(color: Colors.blue))),
                        IconButton(
                            onPressed: () {
                              FirebaseFirestore.instance
                                  .collection('buses')
                                  .doc(doc.id)
                                  .delete();
                              _showToast("Route Deleted");
                            },
                            icon: const Icon(Icons.delete, color: Colors.red)),
                      ],
                    )
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
            isManageView
                ? "Manage Fleet"
                : (editingBusId != null ? "Re-routing Bus" : "Create Route"),
            style: const TextStyle(fontSize: 16, color: Colors.white)),
        backgroundColor:
            editingBusId != null ? Colors.blue.shade800 : kAdminMain,
        centerTitle: true,
        leading: IconButton(
            icon: Icon(isManageView ? Icons.map : Icons.list_alt,
                color: Colors.white),
            onPressed: () => setState(() => isManageView = !isManageView)),
        actions: [
          if (isManageView)
            IconButton(
                tooltip: "Auto-Seed Karachi Routes",
                icon: const Icon(Icons.directions_bus_filled,
                    color: Colors.amber),
                onPressed: _seedDefaultBuses),
          if (!isManageView)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: () {
                _circleManager?.deleteAll();
                _polylineManager?.deleteAll();
                setState(() {
                  startPoint = null;
                  endPoint = null;
                  manualStops.clear();
                  editingBusId = null;
                });
              },
            )
        ],
      ),
      body: IndexedStack(
        index: isManageView ? 1 : 0,
        children: [
          Stack(
            children: [
              GestureDetector(
                onLongPressStart: (details) =>
                    _handleMapLongPress(details.localPosition),
                child: mapbox.MapWidget(
                    key: const ValueKey("AdminFleetMap"),
                    onMapCreated: (controller) => _mapController = controller,
                    cameraOptions: mapbox.CameraOptions(
                        center: mapbox.Point(
                            coordinates: mapbox.Position(67.0011, 24.8607)),
                        zoom: 12.0)),
              ),
              Positioned(
                right: 15,
                bottom: 100,
                child: Column(children: [
                  FloatingActionButton(
                      heroTag: "zoomIn",
                      mini: true,
                      backgroundColor: Colors.white,
                      onPressed: _zoomIn,
                      child: const Icon(Icons.add, color: Colors.black)),
                  const SizedBox(height: 8),
                  FloatingActionButton(
                      heroTag: "zoomOut",
                      mini: true,
                      backgroundColor: Colors.white,
                      onPressed: _zoomOut,
                      child: const Icon(Icons.remove, color: Colors.black)),
                ]),
              ),
              Positioned(
                top: 20,
                left: 15,
                right: 15,
                child: Card(
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Autocomplete<Map<String, dynamic>>(
                      displayStringForOption: (opt) => opt['title'],
                      optionsBuilder: (val) async =>
                          await _fetchSearchSuggestions(val.text),
                      onSelected: (sel) => _processLocationSelection(
                          mapbox.Position(sel['lng'], sel['lat']),
                          prefilledName: sel['title']),
                      fieldViewBuilder: (ctx, ctrl, focus, onEdit) => TextField(
                          controller: ctrl,
                          focusNode: focus,
                          decoration: InputDecoration(
                              hintText: "Search or Long-Press Map...",
                              border: InputBorder.none,
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => ctrl.clear()))),
                      optionsViewBuilder: (ctx, onSel, opts) => Align(
                          alignment: Alignment.topLeft,
                          child: Material(
                              elevation: 8,
                              child: ListView(
                                  padding: EdgeInsets.zero,
                                  shrinkWrap: true,
                                  children: opts
                                      .map((opt) => ListTile(
                                          title: Text(opt['title']),
                                          subtitle: Text(opt['subtitle']),
                                          onTap: () => onSel(opt)))
                                      .toList()))),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: (startPoint != null && endPoint != null)
                          ? (editingBusId != null
                              ? Colors.blue.shade800
                              : kAdminMain)
                          : Colors.grey,
                      minimumSize: const Size(double.infinity, 55),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15))),
                  onPressed: (startPoint != null && endPoint != null)
                      ? _showSaveSheet
                      : null,
                  child: Text(
                      editingBusId != null
                          ? "APPLY RE-ROUTE"
                          : "ASSIGN & DEPLOY",
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
                ),
              )
            ],
          ),
          _buildManageView(),
        ],
      ),
    );
  }
}
