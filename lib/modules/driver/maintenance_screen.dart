import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  final Color accentBlue = const Color(0xFF567EBB);

  final _descController = TextEditingController();
  String selectedIssue = "Engine";

  void _submitReport() async {
    if (_descController.text.isNotEmpty) {
      await FirebaseFirestore.instance.collection('maintenance').add({
        'issueType': selectedIssue,
        'description': _descController.text.trim(),
        'date': FieldValue.serverTimestamp(),
        'status': 'Pending',
        'reportedBy': 'Driver', // Add Auth UID here in real app
      });
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Maintenance Request Sent!")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
          title: const Text("Maintenance"),
          backgroundColor: accentBlue,
          foregroundColor: Colors.white),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('maintenance')
            .orderBy('date', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());

          if (snapshot.data!.docs.isEmpty) {
            return Center(
                child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.build, size: 60, color: Colors.grey.shade300),
                const Text("No maintenance logs"),
              ],
            ));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (ctx, index) {
              var data = snapshot.data!.docs[index];
              return Card(
                elevation: 2,
                margin: const EdgeInsets.only(bottom: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.orange.withOpacity(0.1),
                    child:
                        const Icon(Icons.warning_amber, color: Colors.orange),
                  ),
                  title: Text(data['issueType'],
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(data['description']),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        color: data['status'] == 'Resolved'
                            ? Colors.green.withOpacity(0.1)
                            : Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(data['status'],
                        style: TextStyle(
                            color: data['status'] == 'Resolved'
                                ? Colors.green
                                : Colors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentBlue,
        onPressed: () => _showAddDialog(),
        icon: const Icon(Icons.add, color: Colors.white),
        label:
            const Text("Report Issue", style: TextStyle(color: Colors.white)),
      ),
    );
  }

  void _showAddDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Report Issue"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: selectedIssue,
              items: ["Engine", "Brakes", "Tyres", "AC/Interior", "Other"]
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (val) => setState(() => selectedIssue = val!),
              decoration: const InputDecoration(labelText: "Issue Category"),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descController,
              decoration: const InputDecoration(
                  labelText: "Description", border: OutlineInputBorder()),
              maxLines: 3,
            )
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: accentBlue, foregroundColor: Colors.white),
              onPressed: _submitReport,
              child: const Text("Submit")),
        ],
      ),
    );
  }
}
