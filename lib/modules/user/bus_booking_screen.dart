import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'payment_screen.dart'; // Ensure this path is correct

class BusBookingScreen extends StatefulWidget {
  final String busId;
  final Map<String, dynamic> busData;

  const BusBookingScreen({
    super.key,
    required this.busId,
    required this.busData,
  });

  @override
  State<BusBookingScreen> createState() => _BusBookingScreenState();
}

class _BusBookingScreenState extends State<BusBookingScreen> {
  final Map<int, String> _selectedSeats = {};
  final Color brandRed = const Color(0xFFD90429);
  final Color brandDark = const Color(0xFF8D0801);

  // Zone colors
  final Color femaleZoneColor = Colors.pink.shade100;
  final Color seniorZoneColor = Colors.orange.shade100;
  final Color generalZoneColor = Colors.blue.shade50;

  int _selectedPaymentIndex = -1;

  // --- ROUTE & FARE STATE ---
  List<Map<String, dynamic>> routeNodes = [];
  String? selectedBoarding;
  String? selectedDropoff;
  double calculatedSeatPrice = 0.0;

  // Safe extractors
  String get busName => widget.busData['vehicleNumber']?.toString() ?? "Bus";
  int get totalSeats =>
      int.tryParse(widget.busData['totalSeats']?.toString() ?? "40") ?? 40;
  Map<String, dynamic> get seatLayout => widget.busData['seatLayout'] ?? {};

  @override
  void initState() {
    super.initState();
    _initializeRouteNodes();
  }

  // ==========================================
  // ROUTE & FARE LOGIC
  // ==========================================
  void _initializeRouteNodes() {
    var start = widget.busData['startPoint'];
    var end = widget.busData['endPoint'];
    List stops = widget.busData['stops'] ?? [];

    // 1. Add Start Point (Fare is 0 to start here)
    if (start != null) {
      routeNodes.add({
        'name': start['name'] ?? 'Start',
        'fare': 0.0,
      });
    }

    // 2. Add Intermediate Stops
    for (var s in stops) {
      routeNodes.add({
        'name': s['name'] ?? 'Stop',
        'fare': double.tryParse(s['segmentFare']?.toString() ?? '0') ?? 0.0,
      });
    }

    // 3. Add End Point
    if (end != null) {
      routeNodes.add({
        'name': end['name'] ?? 'End',
        'fare': double.tryParse(end['segmentFare']?.toString() ?? '0') ?? 0.0,
      });
    }

    // Set Defaults
    if (routeNodes.length >= 2) {
      selectedBoarding = routeNodes.first['name'];
      selectedDropoff = routeNodes.last['name'];
    }

    _calculateFare();
  }

  void _calculateFare() {
    int startIndex =
        routeNodes.indexWhere((n) => n['name'] == selectedBoarding);
    int endIndex = routeNodes.indexWhere((n) => n['name'] == selectedDropoff);

    double totalFare = 0.0;

    if (startIndex != -1 && endIndex != -1 && endIndex > startIndex) {
      // Sum up the fare of all segments between Boarding and Drop-off
      for (int i = startIndex + 1; i <= endIndex; i++) {
        totalFare += (routeNodes[i]['fare'] as num).toDouble();
      }
    }

    // Fallback: If no segment fares were set by admin, fallback to base price
    if (totalFare <= 0) {
      totalFare =
          double.tryParse(widget.busData['price']?.toString() ?? '0') ?? 0.0;
    }

    setState(() {
      calculatedSeatPrice = totalFare;
    });
  }

  List<String> _getValidDropoffOptions() {
    int startIndex =
        routeNodes.indexWhere((n) => n['name'] == selectedBoarding);
    if (startIndex == -1) return [];
    // Drop-off can only be a station AFTER the boarding point
    return routeNodes
        .sublist(startIndex + 1)
        .map((n) => n['name'] as String)
        .toList();
  }

  // ==========================================
  // PAYMENT LOGIC
  // ==========================================
  void _showPaymentDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Select Payment Method",
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Colors.black87)),
                  const SizedBox(height: 20),
                  _buildSelectableOption(0, Icons.credit_card,
                      "Credit / Debit Card", setModalState),
                  _buildSelectableOption(1, Icons.account_balance_wallet,
                      "EasyPaisa / JazzCash", setModalState),
                  _buildSelectableOption(
                      2, Icons.money, "Pay at Counter", setModalState),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _selectedPaymentIndex != -1
                            ? brandRed
                            : Colors.grey,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15)),
                        elevation: _selectedPaymentIndex != -1 ? 5 : 0,
                        shadowColor: brandRed.withOpacity(0.4),
                      ),
                      onPressed: _selectedPaymentIndex != -1
                          ? () {
                              Navigator.pop(ctx);
                              _goToPaymentScreen();
                            }
                          : null,
                      child: const Text("PROCEED TO PAY",
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              letterSpacing: 1)),
                    ),
                  )
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _goToPaymentScreen() {
    String method = "Credit Card";
    if (_selectedPaymentIndex == 1) method = "EasyPaisa / JazzCash";
    if (_selectedPaymentIndex == 2) method = "Cash at Counter";

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentScreen(
          method: method,
          amount: _selectedSeats.length * calculatedSeatPrice,
          busId: widget.busId,
          busName: busName,
          route: "$selectedBoarding ➔ $selectedDropoff",
          currentBusLayout: seatLayout,
          selectedSeats: _selectedSeats,
        ),
      ),
    );
  }

  Widget _buildSelectableOption(
      int index, IconData icon, String text, StateSetter setModalState) {
    bool isSelected = _selectedPaymentIndex == index;
    return GestureDetector(
      onTap: () {
        setModalState(() {
          _selectedPaymentIndex = index;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? brandRed.withOpacity(0.05) : Colors.white,
          border: Border.all(
              color: isSelected ? brandRed : Colors.grey.shade200,
              width: isSelected ? 2 : 1),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: isSelected
                      ? brandRed.withOpacity(0.1)
                      : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(icon,
                  color: isSelected ? brandRed : Colors.grey.shade600),
            ),
            const SizedBox(width: 15),
            Text(text,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isSelected ? brandRed : Colors.black87)),
            const Spacer(),
            Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: isSelected ? brandRed : Colors.grey.shade400)
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SEAT LOGIC
  // ==========================================
  void _onSeatTap(int seatNum, String defaultPassengerType) {
    if (seatLayout.containsKey(seatNum.toString())) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("This seat is already occupied!"),
        backgroundColor: Colors.black87,
        duration: Duration(milliseconds: 800),
      ));
      return;
    }

    if (_selectedSeats.containsKey(seatNum)) {
      setState(() => _selectedSeats.remove(seatNum));
    } else {
      _showPassengerTypeDialog(seatNum, defaultPassengerType);
    }
  }

  void _showPassengerTypeDialog(int index, String recommendedType) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(24),
          height: 300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Seat $index Passenger",
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w900)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8)),
                    child: Text("Zone: $recommendedType",
                        style: TextStyle(
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  )
                ],
              ),
              const SizedBox(height: 10),
              Text("Please select the passenger type for this seat.",
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
              const SizedBox(height: 25),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _buildTypeChip(ctx, index, "Male", Colors.blue),
                  _buildTypeChip(ctx, index, "Female", Colors.pink),
                  _buildTypeChip(ctx, index, "Senior", Colors.orange),
                  _buildTypeChip(ctx, index, "Child", Colors.green),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTypeChip(
      BuildContext ctx, int index, String label, Color color) {
    return InkWell(
      onTap: () {
        setState(() => _selectedSeats[index] = label);
        Navigator.pop(ctx);
      },
      child: Chip(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        avatar: CircleAvatar(
            backgroundColor: Colors.white,
            child: Icon(Icons.person, size: 16, color: color)),
        label: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
        backgroundColor: color,
        elevation: 2,
        shadowColor: color.withOpacity(0.4),
      ),
    );
  }

  String _getZoneType(int seatIndex) {
    double percent = seatIndex / totalSeats;
    if (percent <= 0.30) return "Female";
    if (percent <= 0.45) return "Senior";
    return "General";
  }

  Color _getSeatColor(int seatNum, String zoneType) {
    if (_selectedSeats.containsKey(seatNum)) return Colors.green.shade500;

    if (seatLayout.containsKey(seatNum.toString())) {
      String? bookedType = seatLayout[seatNum.toString()];
      if (bookedType == 'Male') return Colors.blue.shade700;
      if (bookedType == 'Female') return Colors.pink.shade700;
      if (bookedType == 'Senior') return Colors.orange.shade700;
      if (bookedType == 'Child') return Colors.green.shade700;
      return Colors.grey.shade800;
    }

    if (zoneType == "Female") return femaleZoneColor;
    if (zoneType == "Senior") return seniorZoneColor;
    return generalZoneColor;
  }

  Widget _buildSeat(int seatNum, String zoneType) {
    Color seatColor = _getSeatColor(seatNum, zoneType);
    bool isBooked = seatLayout.containsKey(seatNum.toString());
    bool isSelected = _selectedSeats.containsKey(seatNum);

    return GestureDetector(
      onTap: () =>
          _onSeatTap(seatNum, zoneType == "General" ? "Male" : zoneType),
      child: Container(
        width: 50,
        height: 55,
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: seatColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(12),
            topRight: Radius.circular(12),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(6),
          ),
          border: Border.all(
              color: isBooked ? Colors.transparent : Colors.black12,
              width: 1.5),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                      color: Colors.green.withOpacity(0.5),
                      blurRadius: 8,
                      offset: const Offset(0, 4))
                ]
              : [],
        ),
        child: Column(
          children: [
            Container(
              height: 10,
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color:
                      isBooked || isSelected ? Colors.white30 : Colors.black12,
                  borderRadius: BorderRadius.circular(10)),
            ),
            Expanded(
              child: Center(
                child: isBooked
                    ? const Icon(Icons.person, color: Colors.white, size: 20)
                    : Text("$seatNum",
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: isSelected ? Colors.white : Colors.black87)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // UI BUILD
  // ==========================================
  @override
  Widget build(BuildContext context) {
    int totalRows = (totalSeats / 4).ceil();
    List<String> validDropoffs = _getValidDropoffOptions();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text("Select Route & Seats",
            style:
                TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        centerTitle: true,
      ),
      body: Column(
        children: [
          // --- HEADER: BUS & ROUTE SELECTOR ---
          Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Colors.white, boxShadow: [
              BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 5))
            ]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(busName,
                        style: TextStyle(
                            color: brandRed,
                            fontWeight: FontWeight.w900,
                            fontSize: 20)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 8),
                      decoration: BoxDecoration(
                          color: brandRed.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(15)),
                      child: Column(
                        children: [
                          Text("Per Seat",
                              style: TextStyle(
                                  color: brandRed,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                          Text("PKR ${calculatedSeatPrice.toStringAsFixed(0)}",
                              style: TextStyle(
                                  color: brandRed,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900)),
                        ],
                      ),
                    )
                  ],
                ),
                const SizedBox(height: 15),

                // STOP SELECTION DROPDOWNS
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200)),
                  child: Column(
                    children: [
                      // Boarding Dropdown
                      Row(
                        children: [
                          Icon(Icons.trip_origin,
                              color: Colors.green.shade600, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: selectedBoarding,
                                icon: const Icon(Icons.keyboard_arrow_down,
                                    color: Colors.grey),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.black87,
                                    fontSize: 15),
                                // Boarding can be any stop EXCEPT the very last one
                                items: routeNodes
                                    .sublist(0, routeNodes.length - 1)
                                    .map((node) {
                                  return DropdownMenuItem<String>(
                                    value: node['name'],
                                    child: Text(node['name']),
                                  );
                                }).toList(),
                                onChanged: (value) {
                                  setState(() {
                                    selectedBoarding = value;
                                    // Reset dropoff if it's now invalid
                                    if (!_getValidDropoffOptions()
                                        .contains(selectedDropoff)) {
                                      selectedDropoff = routeNodes.last['name'];
                                    }
                                    _calculateFare();
                                  });
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 15, thickness: 1),
                      // Drop-off Dropdown
                      Row(
                        children: [
                          Icon(Icons.location_on, color: brandRed, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: selectedDropoff,
                                icon: const Icon(Icons.keyboard_arrow_down,
                                    color: Colors.grey),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.black87,
                                    fontSize: 15),
                                items: validDropoffs.map((name) {
                                  return DropdownMenuItem<String>(
                                    value: name,
                                    child: Text(name),
                                  );
                                }).toList(),
                                onChanged: (value) {
                                  setState(() {
                                    selectedDropoff = value;
                                    _calculateFare();
                                  });
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // --- LEGEND ---
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                _legendItem(femaleZoneColor, "Female Zone"),
                _legendItem(seniorZoneColor, "Senior Zone"),
                _legendItem(generalZoneColor, "General Zone"),
                _legendItem(Colors.green.shade400, "Selected",
                    isBordered: false),
                _legendItem(Colors.grey.shade800, "Booked", isBordered: false),
              ],
            ),
          ),

          // --- BUS FLOOR PLAN ---
          Expanded(
            child: Center(
              child: Container(
                width: 320,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(color: Colors.grey.shade300, width: 4),
                    boxShadow: const [
                      BoxShadow(
                          color: Colors.black12,
                          blurRadius: 20,
                          offset: Offset(0, 10))
                    ]),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                        vertical: 25, horizontal: 15),
                    children: [
                      // Driver Area
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SizedBox(
                              width: 50,
                              child: Icon(Icons.meeting_room,
                                  color: Colors.grey, size: 30)),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                color: Colors.grey.shade800,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.sports_motorsports,
                                color: Colors.white, size: 24),
                          ),
                        ],
                      ),
                      const Divider(thickness: 2, height: 40),

                      // Generate Rows
                      for (int i = 0; i < totalRows; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 15),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if ((i * 4) + 1 <= totalSeats)
                                _buildSeat(
                                    (i * 4) + 1, _getZoneType((i * 4) + 1)),
                              if ((i * 4) + 2 <= totalSeats)
                                _buildSeat(
                                    (i * 4) + 2, _getZoneType((i * 4) + 2)),
                              const SizedBox(width: 40), // Aisle
                              if ((i * 4) + 3 <= totalSeats)
                                _buildSeat(
                                    (i * 4) + 3, _getZoneType((i * 4) + 3)),
                              if ((i * 4) + 4 <= totalSeats)
                                _buildSeat(
                                    (i * 4) + 4, _getZoneType((i * 4) + 4)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),

      // --- CHECKOUT BAR ---
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(color: Colors.white, boxShadow: [
          BoxShadow(
              blurRadius: 20, color: Colors.black12, offset: Offset(0, -5))
        ]),
        child: SafeArea(
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Total Amount",
                      style: TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                  Text(
                      "PKR ${(_selectedSeats.length * calculatedSeatPrice).toStringAsFixed(0)}",
                      style: TextStyle(
                          fontSize: 22,
                          color: brandRed,
                          fontWeight: FontWeight.w900)),
                ],
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: _selectedSeats.isEmpty ? null : _showPaymentDialog,
                style: ElevatedButton.styleFrom(
                    backgroundColor: brandRed,
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 35, vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15)),
                    elevation: _selectedSeats.isEmpty ? 0 : 5,
                    shadowColor: brandRed.withOpacity(0.4)),
                child: Row(
                  children: [
                    const Text("Checkout",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                          color: Colors.white24, shape: BoxShape.circle),
                      child: Text("${_selectedSeats.length}",
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                    )
                  ],
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendItem(Color color, String label, {bool isBordered = true}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: isBordered ? Border.all(color: Colors.black12) : null),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black87)),
      ],
    );
  }
}
