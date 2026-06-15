import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DriverProfileTab extends StatefulWidget {
  const DriverProfileTab({super.key});

  @override
  State<DriverProfileTab> createState() => _DriverProfileTabState();
}

class _DriverProfileTabState extends State<DriverProfileTab> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);

  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();

  // --- EDIT PROFILE BOTTOM SHEET ---
  Future<void> _updateProfile(Map<String, dynamic> currentData) async {
    _phoneCtrl.text = currentData['phone'] ?? '';
    _addressCtrl.text = currentData['address'] ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent, // For floating card effect
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
                child: Container(
                    width: 50,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10)))),
            const Text("Edit Profile Info",
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.black87)),
            const SizedBox(height: 25),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: "Phone Number",
                prefixIcon: const Icon(Icons.phone),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _addressCtrl,
              decoration: InputDecoration(
                labelText: "Home Address",
                prefixIcon: const Icon(Icons.home),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            const SizedBox(height: 25),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: primaryNavy,
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15)),
                  elevation: 5,
                  shadowColor: primaryNavy.withOpacity(0.4)),
              onPressed: () async {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(currentUser!.uid)
                    .update({
                  'phone': _phoneCtrl.text.trim(),
                  'address': _addressCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text("Profile Updated successfully!")));
              },
              child: const Text("SAVE CHANGES",
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      letterSpacing: 1)),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text("Not logged in.")));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser!.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
                child: Text("Error: ${snapshot.error}",
                    style: const TextStyle(color: Colors.red)));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryNavy));
          }
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text("Profile data not found."));
          }

          var userData = snapshot.data!.data() as Map<String, dynamic>? ?? {};
          String name = userData['name'] ?? userData['fullName'] ?? "Driver";
          String initial = name.isNotEmpty ? name[0].toUpperCase() : "?";
          String email =
              userData['email'] ?? currentUser!.email ?? "No email provided";
          String phone = userData['phone'] ?? "Not provided";
          String role = userData['role']?.toString().toUpperCase() ?? "DRIVER";
          String address = userData['address'] ?? "Not provided";

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // --- FIXED SLIVER APP BAR ---
              SliverAppBar(
                expandedHeight: 280.0,
                floating: false,
                pinned: true, // Keeps the red bar at top when scrolled
                backgroundColor: primaryNavy,
                elevation: 0,
                // Title placed here so it doesn't scale and overlap the avatar
                title: const Text("",
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18)),
                centerTitle: true,
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.pin,
                  background: Container(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                      colors: [accentBlue, primaryNavy],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    )),
                    child: SafeArea(
                      // Crucial: Prevents drawing under the phone's battery/wifi status bar
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                              height:
                                  40), // Pushes Avatar down so it doesn't touch the "My Profile" title
                          Container(
                            padding:
                                const EdgeInsets.all(4), // White border effect
                            decoration: const BoxDecoration(
                                color: Colors.white24, shape: BoxShape.circle),
                            child: CircleAvatar(
                              radius: 50,
                              backgroundColor: Colors.white,
                              child: Text(initial,
                                  style: TextStyle(
                                      fontSize: 40,
                                      color: primaryNavy,
                                      fontWeight: FontWeight.w900)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(name,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5)),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 6),
                            decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.3))),
                            child: Text(role,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.2)),
                          )
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // --- PROFILE CONTENT ---
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            // Expanded prevents right-overflow on small screens
                            child: Text("Personal Information",
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.black87),
                                overflow: TextOverflow.ellipsis),
                          ),
                          TextButton.icon(
                              style: TextButton.styleFrom(
                                  backgroundColor: primaryNavy.withOpacity(0.1),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20))),
                              onPressed: () => _updateProfile(userData),
                              icon: Icon(Icons.edit,
                                  color: primaryNavy, size: 16),
                              label: Text("Edit",
                                  style: TextStyle(
                                      color: primaryNavy,
                                      fontWeight: FontWeight.bold)))
                        ],
                      ),
                      const SizedBox(height: 15),

                      // Info Cards
                      _buildInfoCard(
                          Icons.email_rounded, "Email Address", email),
                      _buildInfoCard(
                          Icons.phone_rounded, "Phone Number", phone),
                      _buildInfoCard(
                          Icons.home_rounded, "Home Address", address),
                      _buildInfoCard(Icons.badge_rounded, "Driver License ID",
                          userData['licenseNumber'] ?? "Pending Verification"),

                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              )
            ],
          );
        },
      ),
    );
  }

  // --- WIDGET: INFO CARD ---
  Widget _buildInfoCard(IconData icon, String title, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade100, width: 1.5),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 15,
                offset: const Offset(0, 5))
          ]),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: primaryNavy.withOpacity(0.1),
                borderRadius: BorderRadius.circular(15)),
            child: Icon(icon, color: primaryNavy, size: 24),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min, // Prevents vertical overflow
              children: [
                Text(title,
                    style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(value,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: Colors.black87),
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          )
        ],
      ),
    );
  }
}
