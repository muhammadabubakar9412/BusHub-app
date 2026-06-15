import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart'; // ADDED: Mapbox import
import 'firebase_options.dart';
import 'modules/auth/login_screen.dart';

void main() async {
  // 1. Ensure Flutter bindings are initialized first
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 3. ADDED: Set the Mapbox token GLOBALLY before the app runs
  // This is the crucial step to prevent the blank map / compass-only issue.
  String mapboxToken =
      "pk.eyJ1IjoiYWJ1YmFrYXItNTgxIiwiYSI6ImNtb2trcXNzZzA5cG8ycnMxaHZnbXhmY2cifQ.C_RoLXhX9Slrn6XGf4OYUg";
  MapboxOptions.setAccessToken(mapboxToken);

  // 4. Run the app
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Bus HUb', // App name
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const LoginScreen(), // Launches login screen directly
    );
  }
}
