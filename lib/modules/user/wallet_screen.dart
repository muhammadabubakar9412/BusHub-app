import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final Color brandRed = const Color(0xFFD90429);
  final Color darkCard = const Color(0xFF1E1E1E);
  final User? currentUser = FirebaseAuth.instance.currentUser;

  // --- SECURE FIRESTORE TRANSACTION ---
  Future<void> _processTopUp(int amount, String method) async {
    if (currentUser == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFFD90429)),
              const SizedBox(height: 20),
              Text("Processing via $method...",
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text("Securely contacting gateway.",
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
      ),
    );

    // Simulate Payment Gateway Network Delay
    await Future.delayed(const Duration(seconds: 3));

    final userRef =
        FirebaseFirestore.instance.collection('users').doc(currentUser!.uid);
    final txRef = userRef.collection('transactions').doc();

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final userSnapshot = await transaction.get(userRef);

        int currentBalance = 0;
        if (userSnapshot.exists &&
            userSnapshot.data()!.containsKey('walletBalance')) {
          currentBalance =
              (userSnapshot.data()!['walletBalance'] as num).toInt();
        }

        int newBalance = currentBalance + amount;

        transaction.set(
            userRef, {'walletBalance': newBalance}, SetOptions(merge: true));

        transaction.set(txRef, {
          'amount': amount,
          'type': 'credit',
          'title': 'Top-Up ($method)',
          'status': 'completed',
          'timestamp': FieldValue.serverTimestamp(),
        });
      });

      if (mounted) Navigator.pop(context); // Close loading

      if (mounted) {
        _showSuccessSheet(amount);
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text("Transaction Failed: $e"),
              backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  void _showSuccessSheet(int amount) {
    showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        builder: (context) {
          return Container(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: Colors.green.shade50, shape: BoxShape.circle),
                  child: Icon(Icons.check_circle,
                      color: Colors.green.shade600, size: 60),
                ),
                const SizedBox(height: 20),
                const Text("Payment Successful!",
                    style:
                        TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                Text("PKR $amount has been added.",
                    style: TextStyle(color: Colors.grey.shade600)),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Done",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                )
              ],
            ),
          );
        });
  }

  // --- PROFESSIONAL TOP-UP BOTTOM SHEET (WITH CARD ENTRY) ---
  void _showTopUpDialog() {
    int selectedAmount = 1000;
    bool isEnteringNewCard = false;

    // Form Controllers
    final formKey = GlobalKey<FormState>();
    final TextEditingController cardNoController = TextEditingController();
    final TextEditingController expiryController = TextEditingController();
    final TextEditingController cvvController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true, // Allows sheet to push up with keyboard
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) {
        return StatefulBuilder(
            builder: (BuildContext context, StateSetter setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom:
                  MediaQuery.of(context).viewInsets.bottom, // Keyboard padding
              left: 24, right: 24, top: 24,
            ),
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                        child: Container(
                            width: 40,
                            height: 5,
                            decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(10)))),
                    const SizedBox(height: 20),
                    const Text("Add Money",
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 20),

                    // --- 1. AMOUNT SELECTION ---
                    const Text("Select Amount",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [500, 1000, 2000, 5000].map((amount) {
                        bool isSelected = selectedAmount == amount;
                        return GestureDetector(
                          onTap: () =>
                              setModalState(() => selectedAmount = amount),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              color:
                                  isSelected ? brandRed : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                  color: isSelected
                                      ? brandRed
                                      : Colors.grey.shade300),
                            ),
                            child: Text("PKR $amount",
                                style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.black87,
                                    fontWeight: FontWeight.bold)),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 25),

                    // --- 2. PAYMENT METHOD ---
                    const Text("Payment Method",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.grey)),
                    const SizedBox(height: 10),

                    // Toggle between Saved Card and New Card
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setModalState(() => isEnteringNewCard = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                  color: !isEnteringNewCard
                                      ? Colors.blue.shade50
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: !isEnteringNewCard
                                          ? Colors.blue
                                          : Colors.grey.shade300)),
                              child: Center(
                                  child: Text("Saved Card",
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: !isEnteringNewCard
                                              ? Colors.blue.shade700
                                              : Colors.grey))),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setModalState(() => isEnteringNewCard = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                  color: isEnteringNewCard
                                      ? Colors.blue.shade50
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: isEnteringNewCard
                                          ? Colors.blue
                                          : Colors.grey.shade300)),
                              child: Center(
                                  child: Text("New Card",
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: isEnteringNewCard
                                              ? Colors.blue.shade700
                                              : Colors.grey))),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),

                    // --- 3. DYNAMIC PAYMENT UI ---
                    if (!isEnteringNewCard) ...[
                      // Simulated Saved Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(15)),
                        child: Row(
                          children: [
                            Icon(Icons.credit_card,
                                color: Colors.blue.shade700),
                            const SizedBox(width: 15),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text("Mastercard",
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  Text("**** **** **** 4021",
                                      style: TextStyle(
                                          fontSize: 12, color: Colors.grey)),
                                ],
                              ),
                            ),
                            const Icon(Icons.check_circle, color: Colors.green),
                          ],
                        ),
                      ),
                    ] else ...[
                      // New Card Entry Form
                      TextFormField(
                        controller: cardNoController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(16),
                          _CardNumberFormatter(), // Custom formatter below
                        ],
                        decoration: InputDecoration(
                          labelText: "Card Number",
                          hintText: "XXXX XXXX XXXX XXXX",
                          prefixIcon: const Icon(Icons.credit_card),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none),
                        ),
                        validator: (val) => (val == null || val.length < 19)
                            ? "Enter complete card number"
                            : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: expiryController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                                _CardExpiryFormatter(), // Custom formatter below
                              ],
                              decoration: InputDecoration(
                                labelText: "Expiry",
                                hintText: "MM/YY",
                                filled: true,
                                fillColor: Colors.grey.shade50,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(15),
                                    borderSide: BorderSide.none),
                              ),
                              validator: (val) =>
                                  (val == null || val.length < 5)
                                      ? "Invalid date"
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: cvvController,
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(3),
                              ],
                              decoration: InputDecoration(
                                labelText: "CVV",
                                hintText: "123",
                                filled: true,
                                fillColor: Colors.grey.shade50,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(15),
                                    borderSide: BorderSide.none),
                              ),
                              validator: (val) =>
                                  (val == null || val.length < 3)
                                      ? "Invalid CVV"
                                      : null,
                            ),
                          ),
                        ],
                      )
                    ],

                    const SizedBox(height: 30),

                    // --- 4. CONFIRM BUTTON ---
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brandRed,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15)),
                          elevation: 0,
                        ),
                        onPressed: () {
                          if (isEnteringNewCard) {
                            if (formKey.currentState!.validate()) {
                              Navigator.pop(context);
                              // In a real app, you'd tokenize the card via Stripe API here.
                              _processTopUp(selectedAmount,
                                  "New Card ending in ${cardNoController.text.substring(cardNoController.text.length - 4)}");
                            }
                          } else {
                            Navigator.pop(context);
                            _processTopUp(selectedAmount, "Saved Card **4021");
                          }
                        },
                        child: Text("Pay PKR $selectedAmount",
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }

  String _formatDate(Timestamp? timestamp) {
    if (timestamp == null) return "Processing...";
    DateTime date = timestamp.toDate();
    List<String> months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec"
    ];
    return "${date.day} ${months[date.month - 1]}, ${date.hour > 12 ? date.hour - 12 : date.hour}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}";
  }

  String _formatCurrency(int amount) {
    RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return amount.toString().replaceAllMapped(reg, (Match m) => '${m[1]},');
  }

  @override
  Widget build(BuildContext context) {
    if (currentUser == null) {
      return const Scaffold(
          body: Center(child: Text("Please log in to view your wallet.")));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text("Wallet",
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- PREMIUM WALLET CARD ---
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(currentUser!.uid)
                    .snapshots(),
                builder: (context, snapshot) {
                  int balance = 0;
                  if (snapshot.hasData && snapshot.data!.exists) {
                    var data =
                        snapshot.data!.data() as Map<String, dynamic>? ?? {};
                    balance = (data['walletBalance'] ?? 0 as num).toInt();
                  }

                  return Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                        color: darkCard,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 20,
                              offset: const Offset(0, 10)),
                        ],
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFF2C2C2C),
                            darkCard,
                            Colors.black
                          ],
                        )),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text("Available Balance",
                                style: TextStyle(
                                    color: Colors.white60,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500)),
                            Icon(Icons.contactless_outlined,
                                color: Colors.white.withOpacity(0.5)),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // FIX: Changed Row to Wrap to prevent overflow on very large numbers
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            const Text("PKR ",
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    height: 2)),
                            Text(_formatCurrency(balance),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 40,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -1)),
                          ],
                        ),

                        const SizedBox(height: 30),

                        // FIX: Wrapped bottom section to prevent overflow on small screens
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Expanded ensures the left text doesn't push the button off-screen
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text("ACCOUNT",
                                      style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: 10,
                                          letterSpacing: 1.5)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                              color: Colors.greenAccent,
                                              shape: BoxShape.circle)),
                                      const SizedBox(width: 6),
                                      // Flexible + ellipsis prevents text overflow
                                      const Flexible(
                                          child: Text("Active",
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  overflow:
                                                      TextOverflow.ellipsis))),
                                    ],
                                  )
                                ],
                              ),
                            ),

                            GestureDetector(
                              onTap: _showTopUpDialog,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                decoration: BoxDecoration(
                                    color: brandRed,
                                    borderRadius: BorderRadius.circular(30)),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add,
                                        color: Colors.white, size: 18),
                                    SizedBox(width: 4),
                                    Text("Top Up",
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14)),
                                  ],
                                ),
                              ),
                            )
                          ],
                        )
                      ],
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 25),

            // --- TRANSACTION HISTORY HEADER ---
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Recent Activity",
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  Text("View All",
                      style: TextStyle(
                          color: brandRed,
                          fontWeight: FontWeight.bold,
                          fontSize: 14)),
                ],
              ),
            ),
            const SizedBox(height: 15),

            // --- LIVE TRANSACTIONS LIST ---
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(currentUser!.uid)
                  .collection('transactions')
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                      padding: EdgeInsets.all(50),
                      child: Center(child: CircularProgressIndicator()));
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40.0),
                      child: Column(
                        children: [
                          Icon(Icons.receipt_long,
                              size: 50, color: Colors.grey.shade300),
                          const SizedBox(height: 10),
                          Text("No transactions yet.",
                              style: TextStyle(
                                  color: Colors.grey.shade500,
                                  fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  );
                }

                var transactions = snapshot.data!.docs;

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: transactions.length,
                  itemBuilder: (context, index) {
                    var txDoc = transactions[index];
                    var txData = txDoc.data() as Map<String, dynamic>;

                    bool isCredit = txData['type'] == 'credit';
                    String amountPrefix = isCredit ? "+" : "-";
                    Color amountColor =
                        isCredit ? Colors.green.shade700 : Colors.black87;
                    IconData txIcon =
                        isCredit ? Icons.account_balance : Icons.directions_bus;
                    Color iconBgColor =
                        isCredit ? Colors.green.shade50 : Colors.blue.shade50;
                    Color iconColor =
                        isCredit ? Colors.green.shade600 : Colors.blue.shade700;

                    String shortTxId =
                        "#TXN-${txDoc.id.substring(0, 6).toUpperCase()}";

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.02),
                              blurRadius: 10,
                              offset: const Offset(0, 4))
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                                color: iconBgColor, shape: BoxShape.circle),
                            child: Icon(txIcon, color: iconColor, size: 22),
                          ),
                          const SizedBox(width: 16),

                          // FIX: Expanded prevents title and date from pushing amounts off-screen
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(txData['title'] ?? "Transaction",
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: Colors.black87),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis), // FIX
                                const SizedBox(height: 4),
                                Text(
                                    "${_formatDate(txData['timestamp'] as Timestamp?)} • $shortTxId",
                                    style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 11),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis), // FIX
                              ],
                            ),
                          ),

                          const SizedBox(width: 10),

                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                  "$amountPrefix${_formatCurrency((txData['amount'] as num).toInt())}",
                                  style: TextStyle(
                                      color: amountColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15)),
                              const SizedBox(height: 4),
                              Text(
                                  txData['status'] == 'completed'
                                      ? 'Completed'
                                      : 'Processed',
                                  style: TextStyle(
                                      color: Colors.green.shade600,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// TEXT INPUT FORMATTERS FOR PROFESSIONAL UX
// ==========================================

// Formats card number: 1234 5678 1234 5678
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text;
    if (newValue.selection.baseOffset == 0) return newValue;

    var buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      buffer.write(text[i]);
      var nonZeroIndex = i + 1;
      if (nonZeroIndex % 4 == 0 && nonZeroIndex != text.length) {
        buffer.write(' ');
      }
    }
    var string = buffer.toString();
    return newValue.copyWith(
        text: string,
        selection: TextSelection.collapsed(offset: string.length));
  }
}

// Formats Expiry Date: MM/YY
class _CardExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text;
    if (newValue.selection.baseOffset == 0) return newValue;

    var buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      buffer.write(text[i]);
      var nonZeroIndex = i + 1;
      if (nonZeroIndex == 2 && nonZeroIndex != text.length) {
        buffer.write('/');
      }
    }
    var string = buffer.toString();
    return newValue.copyWith(
        text: string,
        selection: TextSelection.collapsed(offset: string.length));
  }
}
