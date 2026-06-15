import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:geolocator/geolocator.dart' as geo;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  mapbox.MapboxMap? mapboxMap;
  mapbox.PointAnnotationManager? pointAnnotationManager;
  mapbox.PointAnnotation? selectedMarker;
  
  geo.Position? targetLocation;
  bool pointReached = false;

  @override
  void initState() {
    super.initState();
    // Global Access Token initialization
    mapbox.MapboxOptions.setAccessToken("pk.eyJ1IoiYWJ1YmFrYXItNTgxIiwiYSI6ImNtb2tkNzg5ajAxajcycHBoZ2c0MmU1YWkifQ.hC9xw3Sqc6mWhnRXpped1A");
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    geo.LocationPermission permission = await geo.Geolocator.checkPermission();
    if (permission == geo.LocationPermission.denied) {
      await geo.Geolocator.requestPermission();
    }
  }

  _onMapCreated(mapbox.MapboxMap controller) {
    mapboxMap = controller;
    
    // Enable User Location Puck
    mapboxMap?.location.updateSettings(mapbox.LocationComponentSettings(
      enabled: true,
      locationPuck: mapbox.LocationPuck(
        locationPuck2D: mapbox.DefaultLocationPuck2D(),
      ),
    ));

    // Initialize the marker manager
    mapboxMap?.annotations.createPointAnnotationManager().then((manager) {
      pointAnnotationManager = manager;
    });
  }

  // Handle the tap logic
  void _onMapTap(mapbox.MapContentGestureContext context) {
    final coords = context.point.coordinates;
    
    if (selectedMarker != null) {
      pointAnnotationManager?.delete(selectedMarker!);
    }

    pointAnnotationManager?.create(
      mapbox.PointAnnotationOptions(
        geometry: mapbox.Point(coordinates: coords),
        textField: "Bus Stop",
        textColor: Colors.blue.value,
        iconImage: "marker-15",
      ),
    ).then((marker) {
      setState(() {
        selectedMarker = marker;
        targetLocation = geo.Position(
          longitude: coords.lng.toDouble(), 
          latitude: coords.lat.toDouble(), 
          timestamp: DateTime.now(), 
          accuracy: 0, altitude: 0, heading: 0, speed: 0, 
          speedAccuracy: 0, altitudeAccuracy: 0, headingAccuracy: 0
        );
        pointReached = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BUS HUB'),
        backgroundColor: Colors.blueAccent,
        actions: [
          if (pointReached) 
            const Padding(
              padding: EdgeInsets.all(12.0),
              child: Icon(Icons.check_circle, color: Colors.greenAccent),
            )
        ],
      ),
      body: Stack(
        children: [
          // The MapWidget configuration
          mapbox.MapWidget(
            key: const ValueKey("mapWidget"),
            onMapCreated: _onMapCreated,
            // The onTapListener property is the most stable for v2.x 
            // if addInteraction is throwing errors in your specific environment
            onTapListener: (context) => _onMapTap(context),
            cameraOptions: mapbox.CameraOptions(
              center: mapbox.Point(coordinates: mapbox.Position(67.0011, 24.8607)),
              zoom: 12.0,
            ),
          ),
          
          if (targetLocation != null)
            StreamBuilder<geo.Position>(
              stream: geo.Geolocator.getPositionStream(),
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  double distance = geo.Geolocator.distanceBetween(
                    snapshot.data!.latitude, snapshot.data!.longitude, 
                    targetLocation!.latitude, targetLocation!.longitude
                  );

                  if (distance < 50 && !pointReached) {
                    Future.microtask(() => setState(() => pointReached = true));
                  }

                  return Positioned(
                    top: 20,
                    left: 20,
                    child: Chip(
                      label: Text("Distance: ${distance.toStringAsFixed(0)}m"),
                      backgroundColor: Colors.white,
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
        ],
      ),
    );
  }
}