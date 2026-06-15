import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class RequestsTab extends StatelessWidget {
  const RequestsTab({super.key});

  final Color primaryNavy = const Color(0xFF2B4C7E);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            labelColor: primaryNavy,
            unselectedLabelColor: Colors.grey,
            indicatorColor: primaryNavy,
            indicatorWeight: 3,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold),
            tabs: const [Tab(text: "Pending"), Tab(text: "History")],
          ),
          const Expanded(
            child: TabBarView(
              children: [
                _RequestList(status: 'pending'),
                // Showing approved requests as history
                _RequestList(status: 'approved', isHistory: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestList extends StatelessWidget {
  final String status;
  final bool isHistory;

  const _RequestList({required this.status, this.isHistory = false});

  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('status', isEqualTo: status)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(child: CircularProgressIndicator(color: primaryNavy));
        }
        if (snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Text(
              "No requests found",
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            var doc = snapshot.data!.docs[index];
            var data = doc.data() as Map<String, dynamic>;

            // Extracting variables safely
            String name = data['name'] ?? "Unknown";
            String role = data['role'] ?? "Unknown";
            String email = data['email'] ?? "No Email";
            String phone = data['phone'] ?? "N/A";
            String cnic = data['cnic'] ?? "N/A";
            String license = data['licenseNumber'] ?? "N/A";
            String vehicle = data['vehicleNumber'] ?? "N/A";
            String experience = data['experience'] ?? "N/A";

            return Card(
              elevation: 2,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)),
              child: ExpansionTile(
                leading: CircleAvatar(
                  backgroundColor: isHistory
                      ? Colors.green.shade100
                      : Colors.orange.shade100,
                  child: Icon(
                    isHistory ? Icons.check_circle : Icons.pending_actions,
                    color: isHistory
                        ? Colors.green.shade700
                        : Colors.orange.shade700,
                  ),
                ),
                title: Text(
                  name,
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: primaryNavy),
                ),
                subtitle: Text(
                  "$role • $email",
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    width: double.infinity,
                    color: Colors.grey.shade50,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Details",
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Colors.black87)),
                        const Divider(),

                        // Basic Details (Shown for everyone)
                        _buildInfoRow("Phone Number", phone),

                        // Conditional Details for Drivers & Conductors
                        if (role != 'User') _buildInfoRow("CNIC", cnic),

                        if (role == 'Driver') ...[
                          _buildInfoRow("License Number", license),
                          _buildInfoRow("Vehicle Number", vehicle),
                          _buildInfoRow("Experience", "$experience Years"),
                        ],

                        const SizedBox(height: 10),

                        // Action Buttons (Only show if NOT in history)
                        if (!isHistory) ...[
                          const Divider(),
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      _updateStatus(doc.id, 'declined');
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content:
                                                  Text("Request Declined")));
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: const BorderSide(color: Colors.red),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10)),
                                    ),
                                    child: const Text("Decline"),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () {
                                      _updateStatus(doc.id, 'approved');
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content:
                                                  Text("Request Approved")));
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10)),
                                    ),
                                    child: const Text("Approve"),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ]
                      ],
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

  // Helper method to display a label and value neatly
  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const Text(":  ", style: TextStyle(color: Colors.grey)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.black87,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to update Firestore status
  void _updateStatus(String docId, String status) {
    FirebaseFirestore.instance
        .collection('users')
        .doc(docId)
        .update({'status': status});
  }
}
