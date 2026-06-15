import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UsersTab extends StatelessWidget {
  const UsersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            labelColor: Color(0xFF2C5364),
            indicatorColor: Color(0xFF2C5364),
            tabs: [
              Tab(text: "Drivers"),
              Tab(text: "Conductors"),
              Tab(text: "Users")
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _AllUserList(role: 'Driver'),
                _AllUserList(role: 'Conductor'),
                _AllUserList(role: 'User'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AllUserList extends StatelessWidget {
  final String role;
  const _AllUserList({required this.role});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: role)
          .snapshots(),
      builder: (context, snapshot) {
        // 1. ADDED: Error Check. If Firebase blocks it, you will see the exact error instead of infinite spinning.
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text("Error: ${snapshot.error}",
                  style: const TextStyle(color: Colors.red)),
            ),
          );
        }

        // 2. FIXED: Safe Loading Check.
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: Color(0xFF2C5364)));
        }

        // 3. FIXED: Empty Data Check.
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text("No users found in this category."));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            var doc = snapshot.data!.docs[index];

            // 4. FIXED: Safe Map Casting to prevent hidden null crashes
            var data = doc.data() as Map<String, dynamic>? ?? {};

            // 5. FIXED: Safe variable extraction with fallback values
            String name = data['name']?.toString().trim() ?? 'Unknown';
            String email = data['email']?.toString().trim() ?? 'No Email';

            // 6. FIXED: Safe avatar initial extraction.
            // If the name is empty, it uses '?' instead of crashing on [0]
            String initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

            return Card(
              elevation: 2,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFF2C5364),
                  child: Text(initial,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                title: Text(name,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(email),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  tooltip: 'Delete User',
                  onPressed: () {
                    // Optional: You could add an AlertDialog here to confirm deletion
                    FirebaseFirestore.instance
                        .collection('users')
                        .doc(doc.id)
                        .delete();
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}
