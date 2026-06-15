import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

class TicketScreen extends StatefulWidget {
  final String bookingId;
  final String route;
  final String busNumber;
  final List<int> seats;
  final List<String> types;
  final double amount;
  final DateTime timestamp;

  const TicketScreen({
    super.key,
    required this.bookingId,
    required this.route,
    required this.busNumber,
    required this.seats,
    required this.types,
    required this.amount,
    required this.timestamp,
  });

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);
  final Color bgLight = const Color(0xFFF8F9FA);

  /// Format: GO-BUS|bookingId|busNumber|seats|PAID
  /// Example: GO-BUS|abc123|KHI-998|5,6|PAID
  String _buildQrData() {
    final seatsStr = widget.seats.join(',');
    return 'GO-BUS|${widget.bookingId}|${widget.busNumber}|$seatsStr|PAID';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showCancellationPopUp();
    });
  }

  void _showCancellationPopUp() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: primaryNavy),
              const SizedBox(width: 10),
              const Expanded(child: Text("Cancellation Policy")),
            ],
          ),
          content: const Text(
            "You can cancel your ticket within 45 minutes of booking to receive a refund.",
            style: TextStyle(fontSize: 16, color: Colors.black87),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryNavy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("I Understand"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    String boardingPoint = widget.route;
    String dropoffPoint = "Destination";
    if (widget.route.contains(" ➔ ")) {
      var parts = widget.route.split(" ➔ ");
      boardingPoint = parts[0];
      dropoffPoint = parts[1];
    }

    final String qrData = _buildQrData();

    return Scaffold(
      backgroundColor: primaryNavy,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text("Bus Hub Ticket",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 20,
                      offset: const Offset(0, 10))
                ]),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── HEADER ──────────────────────────────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: accentBlue,
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(20))),
                  child: Column(
                    children: [
                      const Text("VEHICLE NUMBER",
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              letterSpacing: 1.5,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      Text(widget.busNumber.toUpperCase(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),

                // ── ROUTE INFO ───────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.all(25),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text("BOARDING",
                                    style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                                Text(boardingPoint,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            child: Icon(Icons.arrow_forward_rounded,
                                color: Colors.grey.shade400, size: 28),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text("DROP-OFF",
                                    style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold)),
                                Text(dropoffPoint,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16),
                                    textAlign: TextAlign.right,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 25),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildInfoBlock(
                              "DATE",
                              DateFormat('dd MMM yyyy')
                                  .format(widget.timestamp)),
                          _buildInfoBlock("TIME",
                              DateFormat('hh:mm a').format(widget.timestamp),
                              alignRight: true),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── TEAR NOTCH ───────────────────────────────────────
                Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child:
                          Divider(color: Colors.grey.shade300, thickness: 1.5),
                    ),
                    Positioned(
                        left: -10,
                        top: -10,
                        child: Container(
                            height: 20,
                            width: 20,
                            decoration: BoxDecoration(
                                color: accentBlue, shape: BoxShape.circle))),
                    Positioned(
                        right: -10,
                        top: -10,
                        child: Container(
                            height: 20,
                            width: 20,
                            decoration: BoxDecoration(
                                color: accentBlue, shape: BoxShape.circle))),
                  ],
                ),

                // ── PASSENGER DETAILS ────────────────────────────────
                Padding(
                  padding: const EdgeInsets.all(25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("PASSENGER DETAILS",
                          style: TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2)),
                      const SizedBox(height: 15),
                      ...List.generate(widget.seats.length, (index) {
                        String seatType = widget.types.length > index
                            ? widget.types[index]
                            : "Passenger";
                        IconData typeIcon = Icons.person;
                        Color typeColor = Colors.blueGrey;

                        if (seatType.toLowerCase().contains("female")) {
                          typeIcon = Icons.woman;
                          typeColor = Colors.pink.shade400;
                        } else if (seatType.toLowerCase().contains("male")) {
                          typeIcon = Icons.man;
                          typeColor = Colors.blue.shade600;
                        } else if (seatType.toLowerCase().contains("senior")) {
                          typeIcon = Icons.elderly;
                          typeColor = Colors.orange.shade600;
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: typeColor.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8)),
                                child:
                                    Icon(typeIcon, color: typeColor, size: 20),
                              ),
                              const SizedBox(width: 15),
                              Text("Seat ${widget.seats[index]}",
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16)),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                    border:
                                        Border.all(color: Colors.grey.shade300),
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text(seatType,
                                    style: TextStyle(
                                        color: Colors.grey.shade700,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12)),
                              )
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 15),
                      const Divider(),
                      const SizedBox(height: 15),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text("TOTAL AMOUNT",
                                  style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold)),
                              Text("PKR ${widget.amount.toStringAsFixed(0)}",
                                  style: TextStyle(
                                      color: primaryNavy,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 20)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text("TICKET ID",
                                  style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold)),
                              Text(
                                  widget.bookingId
                                      .substring(0, 8)
                                      .toUpperCase(),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14)),
                            ],
                          )
                        ],
                      ),
                    ],
                  ),
                ),

                // ── QR CODE FOOTER ───────────────────────────────────
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                  decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(20))),
                  child: Column(
                    children: [
                      QrImageView(
                        data: qrData,
                        version: QrVersions.auto,
                        size: 180,
                        backgroundColor: Colors.white,
                        errorCorrectionLevel: QrErrorCorrectLevel.M,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.bookingId.substring(0, 8).toUpperCase(),
                        style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2),
                      ),
                      const SizedBox(height: 4),
                      const Text("Show to Conductor",
                          style: TextStyle(
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                              fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoBlock(String title, String value,
      {bool alignRight = false}) {
    return Column(
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      ],
    );
  }
}
