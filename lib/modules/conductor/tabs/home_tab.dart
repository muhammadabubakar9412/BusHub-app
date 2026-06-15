import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ConductorHomeTab extends StatefulWidget {
  const ConductorHomeTab({super.key});

  @override
  State<ConductorHomeTab> createState() => _ConductorHomeTabState();
}

class _ConductorHomeTabState extends State<ConductorHomeTab> {
  final User? user = FirebaseAuth.instance.currentUser;
 final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);

  String conductorName = "";
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _getConductorName();
  }

  Future<void> _getConductorName() async {
    if (user != null) {
      try {
        var doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .get();
        if (mounted) {
          setState(() {
            conductorName = doc.data()?['name'] ?? "Unknown";
            isLoading = false;
          });
        }
      } catch (e) {
        if (mounted) setState(() => isLoading = false);
      }
    }
  }

  Future<String> _fetchDriverName(String driverId) async {
    if (driverId.isEmpty) return "Unassigned";
    try {
      var doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(driverId)
          .get();
      return doc.data()?['name'] ?? "Unknown Driver";
    } catch (e) {
      return "Unknown";
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Center(child: CircularProgressIndicator(color: primaryNavy));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text("Live Bus Dashboard",
            style:
                TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('buses')
            .where('conductorId', isEqualTo: user?.uid)
            .where('tripStatus', isEqualTo: 'active')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryNavy));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return _buildEmptyState();
          }

          var busDoc = snapshot.data!.docs.first;
          var data = busDoc.data() as Map<String, dynamic>;

          return Column(
            children: [
              _buildTripSummaryCard(data),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(top: 15),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(30)),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black12,
                          blurRadius: 10,
                          offset: Offset(0, -5))
                    ],
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      _buildLegend(),
                      const Divider(height: 30, indent: 30, endIndent: 30),

                      // Steering wheel to indicate front of the bus
                      Padding(
                        padding: const EdgeInsets.only(right: 40, bottom: 10),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Icon(Icons.sports_motorsports,
                              color: Colors.grey.shade400, size: 28),
                        ),
                      ),

                      Expanded(
                          child: _buildProfessionalSeatGrid(busDoc.id, data)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- UI COMPONENTS ---

  Widget _buildTripSummaryCard(Map<String, dynamic> data) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [accentBlue, primaryNavy],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: primaryNavy.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 5))
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Vehicle No.",
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.8), fontSize: 12)),
                  Text(data['vehicleNumber'] ?? 'N/A',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 24,
                          color: Colors.white)),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.greenAccent.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12)),
                child: const Text("● ON ROUTE",
                    style: TextStyle(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                const Icon(Icons.person, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                FutureBuilder<String>(
                  future: _fetchDriverName(data['driverId'] ?? ""),
                  builder: (ctx, snap) => Text(
                      "Driver: ${snap.data ?? 'Loading...'}",
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: Colors.white)),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfessionalSeatGrid(String busId, Map<String, dynamic> data) {
    int totalSeats = data['totalSeats'] ?? 32;
    Map<String, dynamic> layout = data['seatLayout'] ?? {};

    // Calculate total grid items (4 seats + 1 aisle per row)
    int totalRows = (totalSeats / 4).ceil();
    int gridItemCount = totalRows * 5;

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5, // 2 Seats, 1 Aisle, 2 Seats
        crossAxisSpacing: 8,
        mainAxisSpacing: 12,
        childAspectRatio: 0.85,
      ),
      itemCount: gridItemCount,
      itemBuilder: (ctx, index) {
        int row = index ~/ 5;
        int col = index % 5;

        // Render the transparent aisle in the middle column (index 2)
        if (col == 2) return const SizedBox.shrink();

        // Calculate actual seat number skipping the aisle
        int seatNum = (row * 4) + (col < 2 ? col + 1 : col);

        // Prevent drawing extra seats if the math overflows totalSeats
        if (seatNum > totalSeats) return const SizedBox.shrink();

        String seatKey = seatNum.toString();
        bool isBooked = layout.containsKey(seatKey);
        String type = isBooked ? layout[seatKey] : "Free";

        return GestureDetector(
          onTap: () => _showSeatActionDialog(busId, seatKey, isBooked, type),
          child: Container(
            decoration: BoxDecoration(
              color: isBooked ? _getSeatColor(type) : Colors.grey.shade100,
              borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  topRight: Radius.circular(10),
                  bottomLeft: Radius.circular(5),
                  bottomRight: Radius.circular(5)),
              border: Border.all(
                  color: isBooked ? Colors.transparent : Colors.grey.shade300,
                  width: 1.5),
              boxShadow: isBooked
                  ? [
                      BoxShadow(
                          color: _getSeatColor(type).withOpacity(0.4),
                          blurRadius: 4,
                          offset: const Offset(0, 2))
                    ]
                  : [],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Visual Headrest
                Container(
                  height: 6,
                  width: 20,
                  margin: const EdgeInsets.only(bottom: 5),
                  decoration: BoxDecoration(
                      color: isBooked ? Colors.white30 : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10)),
                ),
                Text(seatKey,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isBooked ? Colors.white : Colors.black87)),
                if (isBooked)
                  Text(type[0], // Shows 'O' for Online, 'M' for Male, etc.
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- SEAT ACTIONS (FREE / RESERVE) ---

  void _showSeatActionDialog(
      String busId, String seatKey, bool isBooked, String currentType) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Seat $seatKey",
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(
                isBooked
                    ? "Currently booked as: $currentType"
                    : "Seat is currently Free",
                style: TextStyle(color: Colors.grey.shade600)),
            const Divider(height: 30),
            if (isBooked) ...[
              // Action: Free Up Seat
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade50,
                      foregroundColor: Colors.red,
                      elevation: 0),
                  icon: const Icon(Icons.person_remove),
                  label: const Text("Free Up Seat",
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () {
                    _updateSeatStatus(busId, seatKey, null); // null = delete
                    Navigator.pop(ctx);
                  },
                ),
              )
            ] else ...[
              // Action: Reserve Seat manually by Conductor
              const Text("Reserve seat as:",
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 15),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  _buildReserveChip(ctx, busId, seatKey, "Male", Colors.blue),
                  _buildReserveChip(ctx, busId, seatKey, "Female", Colors.pink),
                  _buildReserveChip(
                      ctx, busId, seatKey, "Senior", Colors.orange),
                  _buildReserveChip(ctx, busId, seatKey, "Child", Colors.green),
                ],
              )
            ]
          ],
        ),
      ),
    );
  }

  Widget _buildReserveChip(BuildContext ctx, String busId, String seatKey,
      String type, Color color) {
    return InkWell(
      onTap: () {
        _updateSeatStatus(busId, seatKey, type);
        Navigator.pop(ctx);
      },
      child: Chip(
        backgroundColor: color,
        label: Text(type,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        avatar: const Icon(Icons.person, color: Colors.white, size: 16),
      ),
    );
  }

  Future<void> _updateSeatStatus(
      String busId, String seatKey, String? type) async {
    DocumentReference busRef =
        FirebaseFirestore.instance.collection('buses').doc(busId);
    if (type == null) {
      // Free the seat
      await busRef.update({
        'seatLayout.$seatKey': FieldValue.delete(),
        'bookedSeats': FieldValue.arrayRemove([int.parse(seatKey)])
      });
    } else {
      // Reserve the seat
      await busRef.update({
        'seatLayout.$seatKey': type,
        'bookedSeats': FieldValue.arrayUnion([int.parse(seatKey)])
      });
    }
  }

  // --- HELPERS ---

  Widget _buildLegend() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        _legendItem(Colors.grey.shade300, "Free", isBordered: true),
        _legendItem(Colors.purple, "Online"), // Added Online Legend
        _legendItem(Colors.blue, "Male"),
        _legendItem(Colors.pink, "Female"),
        _legendItem(Colors.orange, "Senior"),
        _legendItem(Colors.green, "Child"),
      ],
    );
  }

  Widget _legendItem(Color color, String label, {bool isBordered = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
              border: isBordered ? Border.all(color: Colors.grey) : null),
        ),
        const SizedBox(width: 5),
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black54)),
      ],
    );
  }

  Color _getSeatColor(String type) {
    switch (type) {
      case 'Online': // Added handling for Online scanner tickets
        return Colors.purple;
      case 'Male':
        return Colors.blue;
      case 'Female':
        return Colors.pink;
      case 'Child':
        return Colors.green;
      case 'Senior':
        return Colors.orange;
      default:
        return Colors.grey.shade800;
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.bus_alert, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 20),
          const Text("No Active Assignment",
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40, vertical: 10),
            child: Text(
                "You are idle. Wait for a driver to start a trip and assign you.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }
}
