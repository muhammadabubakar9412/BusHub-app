import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Brand Colors
const Color kAdminMain = Color(0xFFD90429);
const Color kAdminDark = Color(0xFF8D0801);

class FeedbackTab extends StatefulWidget {
  const FeedbackTab({super.key});

  @override
  State<FeedbackTab> createState() => _FeedbackTabState();
}

class _FeedbackTabState extends State<FeedbackTab> {
  final TextEditingController _replyController = TextEditingController();

  Future<void> _sendReply(String docId) async {
    if (_replyController.text.isEmpty) return;

    try {
      await FirebaseFirestore.instance
          .collection('feedback')
          .doc(docId)
          .update({
        'reply': _replyController.text.trim(),
        'status': 'closed',
        'replyTimestamp': FieldValue.serverTimestamp(),
      });

      _replyController.clear();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Reply Sent Successfully")));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Error sending reply: $e")));
    }
  }

  void _showReplyDialog(String docId, String message, String currentUserName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Compose Reply",
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                width: double.infinity,
                decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("To: $currentUserName",
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(message,
                        style: const TextStyle(fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _replyController,
                decoration: InputDecoration(
                  labelText: "Your Reply",
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: Colors.white,
                ),
                maxLines: 4,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text("Cancel", style: TextStyle(color: Colors.grey))),
          ElevatedButton.icon(
            onPressed: () => _sendReply(docId),
            style: ElevatedButton.styleFrom(
                backgroundColor: kAdminMain, foregroundColor: Colors.white),
            icon: const Icon(Icons.send, size: 18),
            label: const Text("Send"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('feedback')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: kAdminMain));
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox_outlined,
                      size: 80, color: Colors.grey.shade300),
                  const SizedBox(height: 10),
                  Text("No Feedback Messages",
                      style:
                          TextStyle(color: Colors.grey.shade500, fontSize: 16)),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: snapshot.data!.docs.length,
            separatorBuilder: (ctx, index) => const SizedBox(height: 15),
            itemBuilder: (context, index) {
              var doc = snapshot.data!.docs[index];
              Map<String, dynamic> data = doc.data() as Map<String, dynamic>;

              String userId = data['userId'] ?? "";
              String storedName = data['userName'] ?? ""; // Might be empty
              String subject = data['subject'] ?? "No Subject";
              String message = data['message'] ?? "";
              String? reply = data['reply'];
              bool isReplied = reply != null && reply.isNotEmpty;

              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.grey.withOpacity(0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4))
                  ],
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: kAdminMain.withOpacity(0.1),
                            child: const Icon(Icons.person, color: kAdminMain),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // --- SMART NAME DISPLAY ---
                                _UserNameLoader(
                                    userId: userId, storedName: storedName),

                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                      color: Colors.grey.shade100,
                                      borderRadius: BorderRadius.circular(4)),
                                  child: Text(subject,
                                      style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.black54)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isReplied
                                  ? Colors.green.withOpacity(0.1)
                                  : Colors.orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color:
                                      isReplied ? Colors.green : Colors.orange),
                            ),
                            child: Text(
                              isReplied ? "RESOLVED" : "PENDING",
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isReplied ? Colors.green : Colors.orange),
                            ),
                          )
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(message,
                              style: TextStyle(
                                  color: Colors.grey.shade800, height: 1.4)),
                          const SizedBox(height: 15),
                          if (isReplied)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: kAdminMain.withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: kAdminMain.withOpacity(0.1))),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(children: [
                                    Icon(Icons.support_agent,
                                        size: 16, color: kAdminMain),
                                    SizedBox(width: 5),
                                    Text("Admin Reply",
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: kAdminMain)),
                                  ]),
                                  const SizedBox(height: 5),
                                  Text(reply,
                                      style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            )
                          else
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  // Pass simple string, we don't need to resolve name again for dialog title immediately
                                  _showReplyDialog(
                                      doc.id,
                                      message,
                                      storedName.isNotEmpty
                                          ? storedName
                                          : "User");
                                },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: kAdminMain,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8)),
                                icon: const Icon(Icons.reply, size: 16),
                                label: const Text("Reply"),
                              ),
                            )
                        ],
                      ),
                    ),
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

// --- HELPER WIDGET: Fetches Name if Missing ---
class _UserNameLoader extends StatelessWidget {
  final String userId;
  final String storedName;

  const _UserNameLoader({required this.userId, required this.storedName});

  @override
  Widget build(BuildContext context) {
    // 1. If name exists in feedback doc, use it
    if (storedName.isNotEmpty && storedName != "Unknown") {
      return Text(
        storedName,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
      );
    }

    // 2. If name is missing, fetch from Users Collection
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Text("Loading...",
              style: TextStyle(fontSize: 12, color: Colors.grey));
        }

        String name = "Unknown User";
        if (snapshot.hasData && snapshot.data!.exists) {
          name = snapshot.data!.get('name') ?? "Unknown User";
        }

        return Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        );
      },
    );
  }
}
