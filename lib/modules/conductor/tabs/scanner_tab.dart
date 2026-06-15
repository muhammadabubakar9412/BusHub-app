import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ScannerTab extends StatefulWidget {
  const ScannerTab({super.key});

  @override
  State<ScannerTab> createState() => _ScannerTabState();
}

class _ScannerTabState extends State<ScannerTab> {
  bool isScanning = true;
  final Color brandRed = const Color(0xFFD90429);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Ticket Scanner"),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // ── CAMERA ────────────────────────────────────────────────────
          MobileScanner(
            onDetect: (capture) {
              if (!isScanning) return;
              for (final barcode in capture.barcodes) {
                if (barcode.rawValue != null) {
                  setState(() => isScanning = false);
                  _handleScan(barcode.rawValue!);
                  break;
                }
              }
            },
          ),

          // ── SCAN FRAME ─────────────────────────────────────────────────
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    border: Border.all(color: brandRed, width: 3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Stack(
                    children: [
                      _corner(top: 0, left: 0),
                      _corner(top: 0, right: 0, flipX: true),
                      _corner(bottom: 0, left: 0, flipY: true),
                      _corner(bottom: 0, right: 0, flipX: true, flipY: true),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    "Align QR Code within frame",
                    style: TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── CORNER DECORATOR ──────────────────────────────────────────────────
  Widget _corner({
    double? top,
    double? left,
    double? right,
    double? bottom,
    bool flipX = false,
    bool flipY = false,
  }) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: Transform.scale(
        scaleX: flipX ? -1 : 1,
        scaleY: flipY ? -1 : 1,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: brandRed, width: 4),
              left: BorderSide(color: brandRed, width: 4),
            ),
          ),
        ),
      ),
    );
  }

  // ── SCAN HANDLER ──────────────────────────────────────────────────────
  void _handleScan(String rawData) {
    final List<String> parts = rawData.split('|');
    final bool isValidFormat =
        parts.length >= 5 && parts[0] == 'GO-BUS' && parts[4] == 'PAID';

    if (!isValidFormat) {
      _showInvalidDialog("This QR code is not a valid Go Bus ticket.");
      return;
    }

    final String bookingId = parts[1];
    final String busNumber = parts[2];
    final String seatsStr = parts[3];

    // Fetch live Firestore status before showing anything
    FirebaseFirestore.instance
        .collection('bookings')
        .doc(bookingId)
        .get()
        .then((doc) {
      if (!doc.exists) {
        _showInvalidDialog("Booking not found in system.");
        return;
      }

      final data = doc.data()!;
      final String status = data['status'] ?? 'active';
      final String route = data['route'] ?? 'Unknown Route';
      final double amount =
          double.tryParse(data['totalAmount'].toString()) ?? 0.0;

      // Check timestamp-based expiry even if Firestore hasn't updated yet
      final Timestamp? ts = data['timestamp'] as Timestamp?;
      if (status == 'active' && ts != null) {
        if (DateTime.now().difference(ts.toDate()).inMinutes >= 45) {
          FirebaseFirestore.instance
              .collection('bookings')
              .doc(bookingId)
              .update({'status': 'expired'});
          _showInvalidDialog(
            "This ticket has expired (45-minute window passed).",
            icon: Icons.timer_off_rounded,
            color: Colors.grey,
          );
          return;
        }
      }

      if (status == 'scanned' || status == 'used') {
        _showInvalidDialog(
          "This ticket has already been scanned and used.",
          icon: Icons.replay_rounded,
          color: Colors.orange,
        );
        return;
      }

      if (status == 'expired') {
        _showInvalidDialog(
          "This ticket has expired (45-minute window passed).",
          icon: Icons.timer_off_rounded,
          color: Colors.grey,
        );
        return;
      }

      if (status == 'cancelled' || status == 'cancellation_pending') {
        _showInvalidDialog(
          "This ticket has been cancelled and cannot be used.",
          icon: Icons.cancel_rounded,
          color: Colors.red,
        );
        return;
      }

      _showValidDialog(
        bookingId: bookingId,
        busNumber: busNumber,
        seatsStr: seatsStr,
        route: route,
        amount: amount,
      );
    }).catchError((e) {
      _showInvalidDialog("Error fetching ticket: $e");
    });
  }

  // ── VALID TICKET DIALOG ───────────────────────────────────────────────
  void _showValidDialog({
    required String bookingId,
    required String busNumber,
    required String seatsStr,
    required String route,
    required double amount,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final screenHeight = MediaQuery.of(ctx).size.height;
        return Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            // Never taller than 80% of screen
            constraints: BoxConstraints(maxHeight: screenHeight * 0.80),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ─────────────────────────────────────────────
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  decoration: BoxDecoration(
                    color: Colors.green.shade600,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.check_circle_rounded,
                            color: Colors.white, size: 26),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        "Valid Ticket",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Scrollable content ──────────────────────────────────
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        _detailCard(
                            bookingId, busNumber, seatsStr, route, amount),
                      ],
                    ),
                  ),
                ),

                // ── Actions ─────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(20)),
                    border:
                        Border(top: BorderSide(color: Colors.grey.shade200)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey,
                            side: BorderSide(color: Colors.grey.shade300),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() => isScanning = true);
                          },
                          child: const Text("Cancel"),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.check_rounded,
                              color: Colors.white, size: 18),
                          label: const Text(
                            "Approve & Assign",
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _approveAndAssignSeat(
                                bookingId, busNumber, seatsStr);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Detail card used inside valid dialog
  Widget _detailCard(String bookingId, String busNumber, String seatsStr,
      String route, double amount) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.shade100),
      ),
      child: Column(
        children: [
          _infoTile(
            icon: Icons.confirmation_number_rounded,
            label: "Booking ID",
            value: bookingId.length >= 8
                ? bookingId.substring(0, 8).toUpperCase()
                : bookingId.toUpperCase(),
            iconColor: Colors.green.shade700,
          ),
          _divider(),
          _infoTile(
            icon: Icons.directions_bus_rounded,
            label: "Bus Number",
            value: busNumber,
            iconColor: Colors.blue.shade700,
          ),
          _divider(),
          _infoTile(
            icon: Icons.route_rounded,
            label: "Route",
            value: route,
            iconColor: Colors.purple.shade600,
            valueMaxLines: 2,
          ),
          _divider(),
          _infoTile(
            icon: Icons.chair_rounded,
            label: "Seats",
            value: seatsStr,
            iconColor: Colors.orange.shade700,
          ),
          _divider(),
          _infoTile(
            icon: Icons.payments_rounded,
            label: "Amount",
            value: "PKR ${amount.toStringAsFixed(0)}",
            iconColor: Colors.teal.shade700,
          ),
          _divider(),
          _infoTile(
            icon: Icons.verified_rounded,
            label: "Payment",
            value: "PAID (Online)",
            iconColor: Colors.green.shade700,
            valueColor: Colors.green.shade700,
          ),
        ],
      ),
    );
  }

  Widget _divider() => Divider(
      height: 1, color: Colors.green.shade100, indent: 16, endIndent: 16);

  // ── INVALID TICKET DIALOG ─────────────────────────────────────────────
  void _showInvalidDialog(
    String message, {
    IconData icon = Icons.error_rounded,
    Color color = Colors.red,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 40),
                ),
                const SizedBox(height: 16),
                Text(
                  "Invalid Ticket",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: color,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: const TextStyle(
                      fontSize: 14, color: Colors.black87, height: 1.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brandRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() => isScanning = true);
                    },
                    child: const Text("Scan Next",
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── APPROVE & ASSIGN ──────────────────────────────────────────────────
  Future<void> _approveAndAssignSeat(
      String bookingId, String busNumber, String seatsStr) async {
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Colors.green),
      ),
    );

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("Conductor is not logged in.");

      // 1. Re-check status (race condition guard)
      final bookingDoc = await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .get();

      if (!bookingDoc.exists) throw Exception("Booking not found.");

      final currentStatus = bookingDoc.data()?['status'] ?? '';
      if (currentStatus == 'scanned' || currentStatus == 'used') {
        throw Exception("Ticket was already scanned by another conductor.");
      }
      if (currentStatus == 'expired') {
        throw Exception("Ticket has expired.");
      }
      if (currentStatus == 'cancelled' ||
          currentStatus == 'cancellation_pending') {
        throw Exception("Ticket is cancelled.");
      }

      // Also check 45-min window again here
      final Timestamp? ts = bookingDoc.data()?['timestamp'] as Timestamp?;
      if (ts != null &&
          DateTime.now().difference(ts.toDate()).inMinutes >= 45) {
        await FirebaseFirestore.instance
            .collection('bookings')
            .doc(bookingId)
            .update({'status': 'expired'});
        throw Exception("Ticket expired before it could be approved.");
      }

      // 2. Find conductor's active bus
      final busQuery = await FirebaseFirestore.instance
          .collection('buses')
          .where('conductorId', isEqualTo: user.uid)
          .where('tripStatus', isEqualTo: 'active')
          .limit(1)
          .get();

      if (busQuery.docs.isEmpty) {
        throw Exception("No active bus assignment found for this conductor.");
      }

      final busDoc = busQuery.docs.first;

      // 3. Parse seat numbers
      final List<String> seatNumbers =
          seatsStr.split(',').map((e) => e.trim()).toList();
      final Map<String, dynamic> busUpdates = {};
      final List<int> seatsToInt = [];

      for (String seat in seatNumbers) {
        if (seat.isNotEmpty) {
          busUpdates['seatLayout.$seat'] = 'Online';
          final int? parsed = int.tryParse(seat);
          if (parsed != null) seatsToInt.add(parsed);
        }
      }

      if (seatsToInt.isNotEmpty) {
        busUpdates['bookedSeats'] = FieldValue.arrayUnion(seatsToInt);
      }

      // 4. Update bus seat layout
      await busDoc.reference.update(busUpdates);

      // 5. Mark booking as 'scanned' → shows as "Verified" to passenger
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({'status': 'scanned'});

      if (mounted) Navigator.pop(context); // dismiss loading

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "✓ Ticket Verified! Seats ${seatsStr} assigned.",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            margin: const EdgeInsets.all(12),
          ),
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context); // dismiss loading
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.toString().replaceAll('Exception: ', ''),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            margin: const EdgeInsets.all(12),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => isScanning = true);
    }
  }

  // ── INFO TILE ─────────────────────────────────────────────────────────
  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color iconColor,
    Color? valueColor,
    int valueMaxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: valueMaxLines > 1
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: valueColor ?? Colors.black87,
                  ),
                  maxLines: valueMaxLines,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
