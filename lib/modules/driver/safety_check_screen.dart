import 'package:flutter/material.dart';

class SafetyCheckScreen extends StatefulWidget {
  const SafetyCheckScreen({super.key});

  @override
  State<SafetyCheckScreen> createState() => _SafetyCheckScreenState();
}

class _SafetyCheckScreenState extends State<SafetyCheckScreen> {
  final Color primaryNavy = const Color(0xFF2B4C7E);

  // Safety Checklist State
  bool brakesChecked = false;
  bool tyresChecked = false;
  bool fuelChecked = false;
  bool lightsChecked = false;
  bool acChecked = false;

  bool get isAllChecked =>
      brakesChecked &&
      tyresChecked &&
      fuelChecked &&
      lightsChecked &&
      acChecked;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Safety Clearance"),
        backgroundColor: primaryNavy,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Daily Safety Inspection",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text(
              "Please inspect the vehicle and verify the following items before starting the trip.",
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView(
                children: [
                  _buildCheckItem(
                      "Braking System",
                      "Check brake fluid & pedal responsiveness",
                      brakesChecked,
                      (v) => setState(() => brakesChecked = v!)),
                  _buildCheckItem(
                      "Tyre Pressure",
                      "Ensure all tyres are properly inflated",
                      tyresChecked,
                      (v) => setState(() => tyresChecked = v!)),
                  _buildCheckItem(
                      "Fuel & Fluids",
                      "Oil level, coolant, and fuel sufficiency",
                      fuelChecked,
                      (v) => setState(() => fuelChecked = v!)),
                  _buildCheckItem(
                      "Lights & Indicators",
                      "Headlights, brake lights, and turn signals",
                      lightsChecked,
                      (v) => setState(() => lightsChecked = v!)),
                  _buildCheckItem(
                      "AC & Interior",
                      "Cleanliness and temperature control",
                      acChecked,
                      (v) => setState(() => acChecked = v!)),
                ],
              ),
            ),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isAllChecked ? Colors.green : Colors.grey,
                  foregroundColor: Colors.white,
                ),
                onPressed: isAllChecked
                    ? () {
                        Navigator.pop(
                            context, true); // Return TRUE to active_trip_screen
                      }
                    : null,
                icon: const Icon(Icons.verified_user),
                label: const Text("Confirm & Proceed"),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildCheckItem(
      String title, String subtitle, bool value, Function(bool?) onChanged) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: CheckboxListTile(
        activeColor: Colors.green,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
