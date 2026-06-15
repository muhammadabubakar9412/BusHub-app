import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Brand Colors
const Color kAdminMain = Color(0xFFD90429);
const Color kAdminDark = Color(0xFF8D0801);

class AnalyticsTab extends StatelessWidget {
  const AnalyticsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: kAdminMain));
        }

        var docs = snapshot.data!.docs;

        // Stats
        int pending = docs.where((d) => d['status'] == 'pending').length;
        int active = docs.where((d) => d['status'] == 'approved').length;
        int drivers = docs.where((d) => d['role'] == 'Driver').length;
        int conductors = docs.where((d) => d['role'] == 'Conductor').length;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(
              20.0), // Slightly reduced padding for more space
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- HERO CARD (Total Users) ---
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kAdminMain, kAdminDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: kAdminMain.withOpacity(0.3),
                        blurRadius: 15,
                        offset: const Offset(0, 8))
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Total Registered",
                            style:
                                TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 5),
                        Text(
                          "${docs.length}",
                          style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: Colors.white),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          shape: BoxShape.circle),
                      child: const Icon(Icons.people_outline,
                          color: Colors.white, size: 32),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 25),
              const Text("Quick Stats",
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey)),
              const SizedBox(height: 15),

              // --- GRID STATS ---
              GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 15,
                mainAxisSpacing: 15,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                // FIXED: Ratio 1.0 makes cards square (taller than before), giving content room to breathe.
                childAspectRatio: 1.0,
                children: [
                  _buildStatCard("Pending", "$pending", Colors.orange,
                      Icons.timer_outlined),
                  _buildStatCard("Active Users", "$active", Colors.green,
                      Icons.verified_user_outlined),
                  _buildStatCard("Drivers", "$drivers", Colors.blue,
                      Icons.directions_bus_filled_outlined),
                  _buildStatCard("Conductors", "$conductors", Colors.purple,
                      Icons.confirmation_number_outlined),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatCard(
      String title, String count, Color color, IconData icon) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.grey.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          mainAxisAlignment:
              MainAxisAlignment.spaceBetween, // Distributes space evenly
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Icon
            Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 20),
              ),
            ),

            // Bottom Text
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count,
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: color),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}
