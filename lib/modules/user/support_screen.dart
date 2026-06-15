import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController subjectController = TextEditingController();
  final TextEditingController messageController = TextEditingController();
  final Color primaryNavy = const Color(0xFF2B4C7E);

  bool loading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    subjectController.dispose();
    messageController.dispose();
    super.dispose();
  }

  // --- LOGIC: SEND FEEDBACK ---
  Future<void> _submitFeedback() async {
    if (subjectController.text.isEmpty || messageController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Please fill all fields"),
            backgroundColor: Colors.redAccent),
      );
      return;
    }

    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("You must be logged in to send a message.")),
      );
      return;
    }

    setState(() => loading = true);

    try {
      await FirebaseFirestore.instance.collection('feedback').add({
        'userId': user.uid,
        'userEmail': user.email ?? 'Unknown',
        'subject': subjectController.text.trim(),
        'message': messageController.text.trim(),
        'reply': null,
        'status': 'open',
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text("Message sent successfully!"),
        backgroundColor: Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
      ));

      subjectController.clear();
      messageController.clear();

      // Animate to History tab after sending
      _tabController.animateTo(1,
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Help & Support",
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
                fontSize: 22)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black),
        bottom: TabBar(
          controller: _tabController,
          labelColor: primaryNavy,
          unselectedLabelColor: Colors.grey.shade500,
          indicatorColor: primaryNavy,
          indicatorWeight: 3,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          tabs: const [
            Tab(text: "Contact Us"),
            Tab(text: "My Messages"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildContactForm(),
          _buildMessagesHistory(),
        ],
      ),
    );
  }

  // --- UI: TAB 1 - CONTACT FORM ---
  Widget _buildContactForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("How can we help you?",
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF2B2D42))),
          const SizedBox(height: 8),
          Text(
              "Send us a message and our support team will get back to you as soon as possible.",
              style: TextStyle(
                  fontSize: 14, color: Colors.grey.shade600, height: 1.5)),
          const SizedBox(height: 30),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 20,
                    offset: const Offset(0, 10))
              ],
            ),
            child: Column(
              children: [
                _buildInput(subjectController, "Subject", Icons.title_rounded),
                const SizedBox(height: 20),
                _buildInput(
                    messageController,
                    "Describe your issue in detail...",
                    Icons.chat_bubble_outline_rounded,
                    maxLines: 5),
                const SizedBox(height: 25),
                loading
                    ? Center(
                        child: CircularProgressIndicator(color: primaryNavy))
                    : SizedBox(
                        width: double.infinity,
                        height: 55,
                        child: ElevatedButton(
                          onPressed: _submitFeedback,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryNavy,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text("SEND MESSAGE",
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  letterSpacing: 1)),
                        ),
                      )
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- UI: TAB 2 - MESSAGE HISTORY ---
  Widget _buildMessagesHistory() {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Center(child: Text("Please log in to view messages."));
    }

    return StreamBuilder<QuerySnapshot>(
      // FIX: Removed .orderBy() from here to prevent the missing Firebase Index error.
      stream: FirebaseFirestore.instance
          .collection('feedback')
          .where('userId', isEqualTo: user.uid)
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
                Icon(Icons.inbox_rounded,
                    size: 80, color: Colors.grey.shade300),
                const SizedBox(height: 16),
                Text("No messages yet",
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade600)),
                const SizedBox(height: 8),
                Text("Your support history will appear here.",
                    style: TextStyle(color: Colors.grey.shade500)),
              ],
            ),
          );
        }

        // FIX: Sort documents locally. This bypasses the composite index requirement
        // and handles 'null' timestamps correctly when a message is first sent.
        List<DocumentSnapshot> docs = snapshot.data!.docs.toList();
        docs.sort((a, b) {
          var dataA = a.data() as Map<String, dynamic>;
          var dataB = b.data() as Map<String, dynamic>;
          Timestamp? timeA = dataA['timestamp'] as Timestamp?;
          Timestamp? timeB = dataB['timestamp'] as Timestamp?;

          if (timeA == null)
            return -1; // Keep newly sent pending items at the top
          if (timeB == null) return 1;
          return timeB.compareTo(timeA); // Sort Descending (Newest first)
        });

        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            var data = docs[index].data() as Map<String, dynamic>;
            bool hasReply = data['reply'] != null &&
                data['reply'].toString().trim().isNotEmpty;
            String subject = data['subject'] ?? "No Subject";
            String message = data['message'] ?? "";

            return Container(
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade100, width: 1.5),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 15,
                      offset: const Offset(0, 5))
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              shape: BoxShape.circle),
                          child: Icon(Icons.person_outline_rounded,
                              size: 20, color: Colors.blue.shade700),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(subject,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16)),
                              const SizedBox(height: 4),
                              Text(message,
                                  style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 14,
                                      height: 1.4)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                              color: hasReply
                                  ? Colors.green.shade50
                                  : Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(
                            hasReply ? "Answered" : "Pending",
                            style: TextStyle(
                                fontSize: 11,
                                color: hasReply
                                    ? Colors.green.shade700
                                    : Colors.orange.shade700,
                                fontWeight: FontWeight.bold),
                          ),
                        )
                      ],
                    ),

                    // Admin Reply Bubble
                    if (hasReply) ...[
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 15),
                          child: Divider(height: 1, thickness: 1)),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: const Color(0xFFF8F9FA),
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(0),
                              topRight: Radius.circular(16),
                              bottomLeft: Radius.circular(16),
                              bottomRight: Radius.circular(16),
                            ),
                            border: Border.all(color: Colors.grey.shade200)),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.support_agent_rounded,
                                size: 22, color: primaryNavy),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text("Support Team",
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: primaryNavy,
                                          fontSize: 13)),
                                  const SizedBox(height: 6),
                                  Text(data['reply'],
                                      style: const TextStyle(
                                          color: Colors.black87,
                                          fontSize: 14,
                                          height: 1.4)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    ]
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // --- REUSABLE CUSTOM TEXT FIELD ---
  Widget _buildInput(TextEditingController ctrl, String hint, IconData icon,
      {int maxLines = 1}) {
    return TextFormField(
      controller: ctrl,
      maxLines: maxLines,
      style: const TextStyle(fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.w400),
        prefixIcon: maxLines == 1
            ? Padding(
                padding: const EdgeInsets.only(left: 5, right: 5),
                child: Icon(icon, color: Colors.grey.shade500, size: 22))
            : null,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: primaryNavy, width: 2)),
        filled: true,
        fillColor: const Color(0xFFF8F9FA),
        contentPadding: const EdgeInsets.all(18),
      ),
    );
  }
}
