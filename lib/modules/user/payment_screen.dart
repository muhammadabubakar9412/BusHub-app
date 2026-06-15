import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:math';
import 'ticket_screen.dart';

class PaymentScreen extends StatefulWidget {
  final String method;
  final double amount;
  final String busId;
  final String busName;
  final String route;
  final Map<String, dynamic> currentBusLayout;
  final Map<int, String> selectedSeats;

  const PaymentScreen({
    super.key,
    required this.method,
    required this.amount,
    required this.busId,
    required this.busName,
    required this.route,
    required this.currentBusLayout,
    required this.selectedSeats,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _field1Controller = TextEditingController();
  final TextEditingController _field2Controller = TextEditingController();

  bool _loading = false;
  double? _walletBalance;
  String _selectedMethod = "Card";

  // --- BusHub Identity Colors ---
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);

  @override
  void initState() {
    super.initState();
    if (widget.method.toLowerCase().contains('wallet')) {
      _selectedMethod = "Wallet";
    }
    _fetchWalletBalance();
  }

  Future<void> _fetchWalletBalance() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        DocumentSnapshot userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        if (userDoc.exists && userDoc.data() != null) {
          setState(() {
            _walletBalance =
                (userDoc.data() as Map<String, dynamic>)['walletBalance']
                        ?.toDouble() ??
                    0.0;
          });
        }
      } catch (e) {
        debugPrint("Error: $e");
      }
    }
  }

  Future<void> _processPayment() async {
    bool isWallet = _selectedMethod == "Wallet";

    if (!isWallet && !_formKey.currentState!.validate()) return;

    if (isWallet) {
      if (_walletBalance == null || _walletBalance! < widget.amount) {
        _showErrorSnackbar("Insufficient balance or still loading.");
        return;
      }
    }

    setState(() => _loading = true);

    try {
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("User not logged in");

      String bookingId = "BK-${Random().nextInt(999999)}";
      WriteBatch batch = FirebaseFirestore.instance.batch();

      if (isWallet) {
        DocumentReference userRef =
            FirebaseFirestore.instance.collection('users').doc(user.uid);
        batch.set(
            userRef,
            {'walletBalance': FieldValue.increment(-widget.amount)},
            SetOptions(merge: true));

        DocumentReference txRef =
            userRef.collection('transactions').doc(bookingId);
        batch.set(txRef, {
          'amount': widget.amount,
          'type': 'debit',
          'title': 'Bus Ticket - ${widget.busName}',
          'status': 'completed',
          'timestamp': FieldValue.serverTimestamp(),
        });
      }

      Map<String, dynamic> newSeats = Map.from(widget.currentBusLayout);
      widget.selectedSeats
          .forEach((seatNum, type) => newSeats[seatNum.toString()] = type);

      DocumentReference busRef =
          FirebaseFirestore.instance.collection('buses').doc(widget.busId);
      batch.update(busRef, {'seatLayout': newSeats});

      DocumentReference bookingRef =
          FirebaseFirestore.instance.collection('bookings').doc(bookingId);
      batch.set(bookingRef, {
        'bookingId': bookingId,
        'userId': user.uid,
        'busId': widget.busId,
        'busName': widget.busName,
        'route': widget.route,
        'seats': widget.selectedSeats.keys.toList(),
        'totalAmount': widget.amount,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'paymentMethod': _selectedMethod,
      });

      await batch.commit();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => TicketScreen(
            bookingId: bookingId,
            route: widget.route,
            busNumber: widget.busName,
            seats: widget.selectedSeats.keys.toList(),
            types: widget.selectedSeats.values.toList(),
            amount: widget.amount,
            timestamp: DateTime.now(),
          ),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      _showErrorSnackbar("Payment Error: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showErrorSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: primaryNavy,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    bool isWallet = _selectedMethod == "Wallet";

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Payment",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: primaryNavy,
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // --- HEADER AMOUNT CARD ---
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 40),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [primaryNavy, accentBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(30),
                    bottomRight: Radius.circular(30)),
              ),
              child: Column(
                children: [
                  Text("Payable Amount",
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.8), fontSize: 14)),
                  const SizedBox(height: 8),
                  Text("Rs. ${widget.amount.toStringAsFixed(0)}",
                      style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -1)),
                  const SizedBox(height: 12),
                  Chip(
                    label: Text(widget.busName,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                    backgroundColor: Colors.white.withOpacity(0.2),
                  )
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Payment Method",
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 15),

                  // Toggle Switch
                  Container(
                    decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(15)),
                    child: Row(
                      children: [
                        _buildToggleBtn(
                            "Card", !isWallet, Icons.credit_card_rounded),
                        _buildToggleBtn("Wallet", isWallet,
                            Icons.account_balance_wallet_rounded),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: isWallet ? _buildWalletSection() : _buildCardForm(),
                  ),

                  const SizedBox(height: 40),

                  _loading
                      ? Center(
                          child: CircularProgressIndicator(color: primaryNavy))
                      : SizedBox(
                          width: double.infinity,
                          height: 55,
                          child: ElevatedButton(
                            onPressed: _processPayment,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryNavy,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15)),
                              elevation: 4,
                            ),
                            child: const Text("PROCEED TO PAY",
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1)),
                          ),
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleBtn(String label, bool active, IconData icon) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedMethod = label),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? primaryNavy : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: active ? Colors.white : Colors.grey),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color: active ? Colors.white : Colors.grey,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardForm() {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          _buildCustomTextField(
              controller: _field1Controller,
              label: "Card Number",
              icon: Icons.credit_card),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                  child: _buildCustomTextField(
                      controller: _field2Controller,
                      label: "MM/YY",
                      icon: Icons.date_range)),
              const SizedBox(width: 15),
              Expanded(
                  child: _buildCustomTextField(
                      label: "CVV", icon: Icons.lock, isObscure: true)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWalletSection() {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200)),
      child: Column(
        children: [
          Text("Wallet Balance",
              style: TextStyle(
                  color: Colors.grey.shade500, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text("Rs. ${_walletBalance?.toStringAsFixed(0) ?? '...'}",
              style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: primaryNavy)),
          if (_walletBalance != null && _walletBalance! < widget.amount)
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: Text("Insufficient Funds",
                  style: TextStyle(
                      color: primaryNavy, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomTextField(
      {TextEditingController? controller,
      required String label,
      required IconData icon,
      bool isObscure = false}) {
    return TextFormField(
      controller: controller,
      obscureText: isObscure,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: accentBlue),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: primaryNavy)),
      ),
      validator: (v) => v!.isEmpty ? "Required" : null,
    );
  }
}
