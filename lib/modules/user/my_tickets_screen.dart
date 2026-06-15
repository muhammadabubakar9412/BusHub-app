import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'ticket_screen.dart';

class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> {
  final User? user = FirebaseAuth.instance.currentUser;

  // --- BusHub Identity Colors ---
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);
  final Color bgLight = const Color(0xFFF8F9FA);

  Future<void> _requestCancellation(String bookingId) async {
    bool confirm = await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text("Cancel Ticket?",
                style:
                    TextStyle(fontWeight: FontWeight.bold, color: primaryNavy)),
            content: const Text(
                "Your cancellation request will be sent to the admin for approval. Your refund will be processed shortly."),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text("Keep Ticket",
                      style: TextStyle(color: Colors.grey.shade600))),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                    backgroundColor:
                        Colors.red.shade600, // Destructive action stays red
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: const Text("Yes, Cancel",
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    try {
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({
        'status': 'cancellation_pending',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Cancellation request sent to Admin."),
          backgroundColor: Colors.orange));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (user == null) {
      return Scaffold(
          backgroundColor: bgLight,
          body: const Center(child: Text("Please log in to view tickets.")));
    }

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        title: Text("My Tickets",
            style: TextStyle(
                color: primaryNavy, fontWeight: FontWeight.w800, fontSize: 20)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: primaryNavy),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('bookings')
            .where('userId', isEqualTo: user!.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryNavy));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: accentBlue.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.receipt_long_rounded,
                        size: 60, color: accentBlue),
                  ),
                  const SizedBox(height: 20),
                  Text("No tickets found",
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: primaryNavy)),
                  const SizedBox(height: 8),
                  Text("Your booked journeys will appear here.",
                      style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
            );
          }

          var docs = snapshot.data!.docs.toList();

          docs.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            Timestamp? t1 = dataA['timestamp'] as Timestamp?;
            Timestamp? t2 = dataB['timestamp'] as Timestamp?;
            if (t1 == null) return -1;
            if (t2 == null) return 1;
            return t2.compareTo(t1);
          });

          return ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(20),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (context, index) {
              return _buildTicketCard(docs[index]);
            },
          );
        },
      ),
    );
  }

  Widget _buildTicketCard(DocumentSnapshot doc) {
    var data = doc.data() as Map<String, dynamic>;

    List<int> seats = (data['seats'] as List?)
            ?.map((e) => int.tryParse(e.toString()) ?? 0)
            .toList() ??
        [];
    List<String> types =
        (data['passengerTypes'] as List?)?.map((e) => e.toString()).toList() ??
            [];

    String rawRoute = data['route'] ?? "Unknown Route";
    String busName = data['busName'] ?? data['vehicleNumber'] ?? "Bus";
    String status = data['status'] ?? "active";
    String bookingId = data['bookingId'] ?? doc.id;
    double amount = double.tryParse(data['totalAmount'].toString()) ?? 0.0;

    Timestamp? ts = data['timestamp'] as Timestamp?;
    if (status == 'active' && ts != null) {
      if (DateTime.now().difference(ts.toDate()).inMinutes >= 45) {
        status = 'expired';
      }
    }

    String boardingPoint = rawRoute;
    String dropoffPoint = "";
    if (rawRoute.contains(" ➔ ")) {
      var parts = rawRoute.split(" ➔ ");
      boardingPoint = parts[0];
      dropoffPoint = parts[1];
    }

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (status == 'cancellation_pending') {
      statusColor = Colors.orange.shade600;
      statusText = "Pending";
      statusIcon = Icons.hourglass_empty_rounded;
    } else if (status == 'cancelled') {
      statusColor = Colors.red.shade600;
      statusText = "Cancelled";
      statusIcon = Icons.cancel_rounded;
    } else if (status == 'used' || status == 'scanned') {
      statusColor = Colors.teal.shade600;
      statusText = "Verified";
      statusIcon = Icons.verified_user_rounded;
    } else if (status == 'expired') {
      statusColor = Colors.grey.shade500;
      statusText = "Expired";
      statusIcon = Icons.history_rounded;
    } else {
      // Changed Active color to Brand Navy for better UI consistency
      statusColor = primaryNavy;
      statusText = "Active";
      statusIcon = Icons.check_circle_rounded;
    }

    return GestureDetector(
      onTap: () {
        if (status == 'active') {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => TicketScreen(
                        bookingId: bookingId,
                        route: rawRoute,
                        busNumber: busName,
                        seats: seats,
                        types: types,
                        amount: amount,
                        timestamp: data['timestamp'] != null
                            ? (data['timestamp'] as Timestamp).toDate()
                            : DateTime.now(),
                      )));
        } else if (status == 'expired') {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content:
                  Text("This ticket has expired after the 45-minute window.")));
        } else if (status == 'used' || status == 'scanned') {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content:
                  Text("This ticket has already been used and verified.")));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Cannot view cancelled or pending tickets.")));
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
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
                    height: 55,
                    width: 55,
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.directions_bus_rounded,
                        color: statusColor, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.trip_origin,
                                size: 14, color: accentBlue),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text(boardingPoint,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: primaryNavy),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                            if (dropoffPoint.isNotEmpty) ...[
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(Icons.arrow_forward_rounded,
                                      color: Colors.grey.shade400, size: 14)),
                              Icon(Icons.location_on,
                                  size: 14, color: primaryNavy),
                              const SizedBox(width: 6),
                              Expanded(
                                  child: Text(dropoffPoint,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                          color: primaryNavy),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)),
                            ]
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text("Seats: ${seats.join(', ')}",
                            style: TextStyle(
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w600,
                                fontSize: 13)),
                        const SizedBox(height: 4),
                        Text("PKR ${amount.toStringAsFixed(0)}",
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: primaryNavy)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 14),
                        const SizedBox(width: 4),
                        Text(statusText,
                            style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  )
                ],
              ),
            ),
            if (status == 'active') ...[
              Divider(height: 1, color: Colors.grey.shade100),
              InkWell(
                onTap: () => _requestCancellation(bookingId),
                borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20)),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(20),
                          bottomRight: Radius.circular(20))),
                  child: Center(
                    child: Text("Request Cancellation",
                        style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w800,
                            fontSize: 13)),
                  ),
                ),
              )
            ]
          ],
        ),
      ),
    );
  }
}
