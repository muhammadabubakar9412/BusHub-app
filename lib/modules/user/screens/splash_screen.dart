import 'package:flutter/material.dart';
import 'dart:async';
import 'home_screen.dart'; // Ensure this matches your actual file name

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Navigate to HomeScreen after 3 seconds
    Timer(const Duration(seconds: 3), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The background color will still show if your image has transparency
      backgroundColor: Colors.blue.shade700,
      body: SizedBox.expand(
        child: Image.asset(
          'assets/images/logo.png',
          // BoxFit.cover scales the image to fill the screen completely.
          // If you want to make it as big as possible WITHOUT cropping any edges,
          // change this to BoxFit.contain
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
