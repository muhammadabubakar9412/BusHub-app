import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminCancellationsScreen extends StatefulWidget {
  const AdminCancellationsScreen({super.key});

  @override
  State<AdminCancellationsScreen> createState() =>
      _AdminCancellationsScreenState();
}

class _AdminCancellationsScreenState extends State<AdminCancellationsScreen> {
  final Color brandRed = const Color(0xFFD90429);

  // --- LOGIC: APPROVE CANCELLATION ---
  Future<void> _approveCancellation(
      String bookingId, String busId, List<int> seatsToFree) async {
    try {
      // 1. Mark ticket as cancelled
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({
        'status': 'cancelled',
      });

      // 2. Free up the seats on the bus
      DocumentSnapshot busDoc =
          await FirebaseFirestore.instance.collection('buses').doc(busId).get();
      if (busDoc.exists) {
        Map<String, dynamic> currentLayout =
            Map.from((busDoc.data() as Map)['seatLayout'] ?? {});

        // Remove the booked seats from the layout map
        for (int seat in seatsToFree) {
          currentLayout.remove(seat.toString());
        }

        await FirebaseFirestore.instance.collection('buses').doc(busId).update({
          'seatLayout': currentLayout,
        });
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Ticket cancelled & seats freed!"),
          backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  // --- LOGIC: REJECT CANCELLATION ---
  Future<void> _rejectCancellation(String bookingId) async {
    try {
      // Revert status back to active
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({
        'status': 'active',
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Cancellation rejected. Ticket is active again."),
          backgroundColor: Colors.orange));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Pending Cancellations",
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                fontSize: 20)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('bookings')
            .where('status', isEqualTo: 'cancellation_pending')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: brandRed));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline_rounded,
                      size: 80, color: Colors.green.shade200),
                  const SizedBox(height: 16),
                  Text("All caught up!",
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade600)),
                  const SizedBox(height: 8),
                  Text("No pending cancellation requests.",
                      style: TextStyle(color: Colors.grey.shade500)),
                ],
              ),
            );
          }

          var docs = snapshot.data!.docs;

          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (context, index) {
              var data = docs[index].data() as Map<String, dynamic>;
              String bookingId = data['bookingId'] ?? docs[index].id;
              String busId = data['busId'] ?? "";
              String route = data['route'] ?? "Unknown Route";
              String userName = data['userName'] ?? "Unknown User";
              List<int> seats = List<int>.from(data['seats'] ?? []);
              double amount =
                  double.tryParse(data['totalAmount'].toString()) ?? 0.0;

              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.orange.shade200, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 15,
                        offset: const Offset(0, 5))
                  ],
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 50,
                            width: 50,
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.warning_amber_rounded,
                                color: Colors.orange.shade700, size: 28),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(route,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16)),
                                const SizedBox(height: 4),
                                Text("User: $userName",
                                    style: TextStyle(
                                        color: Colors.grey.shade700,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13)),
                                Text("Seats: ${seats.join(', ')}",
                                    style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13)),
                                const SizedBox(height: 6),
                                Text(
                                    "Refund Amount: PKR ${amount.toStringAsFixed(0)}",
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: brandRed)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    Divider(height: 1, color: Colors.grey.shade200),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _rejectCancellation(bookingId),
                            borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(20)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: const Center(
                                child: Text("REJECT",
                                    style: TextStyle(
                                        color: Colors.grey,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        letterSpacing: 1)),
                              ),
                            ),
                          ),
                        ),
                        Container(
                            width: 1, height: 45, color: Colors.grey.shade200),
                        Expanded(
                          child: InkWell(
                            onTap: () =>
                                _approveCancellation(bookingId, busId, seats),
                            borderRadius: const BorderRadius.only(
                                bottomRight: Radius.circular(20)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: const BorderRadius.only(
                                      bottomRight: Radius.circular(20))),
                              child: Center(
                                child: Text("APPROVE & REFUND",
                                    style: TextStyle(
                                        color: Colors.green.shade700,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        letterSpacing: 1)),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
