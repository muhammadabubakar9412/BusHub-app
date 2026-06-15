import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart'; // Add intl to pubspec.yaml for date formatting

const Color kAdminMain = Color(0xFFD90429);

class MaintenanceTab extends StatelessWidget {
  const MaintenanceTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('maintenance')
            .orderBy('date', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: kAdminMain));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.build_circle_outlined, size: 80, color: Colors.grey.shade300),
                  const SizedBox(height: 10),
                  Text("No Maintenance Reports", style: TextStyle(color: Colors.grey.shade500)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(top: 10, bottom: 80, left: 20, right: 20),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              var doc = snapshot.data!.docs[index];
              Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
              
              bool isResolved = data['status'] == 'Resolved';
              String issueType = data['issueType'] ?? 'General';
              
              // Format Timestamp
              String dateStr = "Just now";
              if (data['date'] != null) {
                Timestamp t = data['date'];
                dateStr = DateFormat('MMM d, y • h:mm a').format(t.toDate());
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.08),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    )
                  ],
                  border: Border(
                    left: BorderSide(
                      color: isResolved ? Colors.green : kAdminMain, 
                      width: 5
                    )
                  )
                ),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isResolved ? Colors.green.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _getIconForIssue(issueType), 
                      color: isResolved ? Colors.green : Colors.orange
                    ),
                  ),
                  title: Text(
                    issueType,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 5),
                      Text(dateStr, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isResolved ? Colors.green.withOpacity(0.1) : kAdminMain.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4)
                        ),
                        child: Text(
                          data['status'] ?? 'Pending',
                          style: TextStyle(
                            fontSize: 10, 
                            fontWeight: FontWeight.bold, 
                            color: isResolved ? Colors.green : kAdminMain
                          ),
                        ),
                      )
                    ],
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(),
                          const Text("Description:", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                          const SizedBox(height: 5),
                          Text(data['description'] ?? "No details provided.", style: const TextStyle(color: Colors.black87)),
                          const SizedBox(height: 20),
                          
                          // ACTION BUTTONS
                          if (!isResolved)
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  FirebaseFirestore.instance
                                      .collection('maintenance')
                                      .doc(doc.id)
                                      .update({'status': 'Resolved'});
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
                                ),
                                icon: const Icon(Icons.check),
                                label: const Text("Mark as Resolved"),
                              ),
                            )
                          else
                            const Center(child: Text("Issue Closed", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)))
                        ],
                      ),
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

  IconData _getIconForIssue(String type) {
    switch (type) {
      case 'Engine': return Icons.engineering;
      case 'Brakes': return Icons.do_not_disturb_on;
      case 'Tyres': return Icons.tire_repair;
      case 'AC/Interior': return Icons.ac_unit;
      default: return Icons.build;
    }
  }
}