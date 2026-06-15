import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:gobus/modules/auth/login_screen.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final User? user = FirebaseAuth.instance.currentUser;

  // --- BusHub Identity Colors ---
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);
  final Color bgLight = const Color(0xFFF8F9FA);
  final Color greyText = const Color(0xFF6C757D);

  // ==========================================
  // 1. EDIT PROFILE LOGIC
  // ==========================================
  void _showEditDialog(Map<String, dynamic> currentData) {
    final nameCtrl = TextEditingController(text: currentData['name'] ?? "");
    final phoneCtrl = TextEditingController(text: currentData['phone'] ?? "");

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Update Profile",
            style: TextStyle(fontWeight: FontWeight.bold, color: primaryNavy)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDialogTextField(nameCtrl, "Full Name", Icons.person_outline),
            const SizedBox(height: 15),
            _buildDialogTextField(
                phoneCtrl, "Phone Number", Icons.phone_android_outlined,
                isPhone: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                Text("Discard", style: TextStyle(color: Colors.grey.shade600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryNavy,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty) {
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user!.uid)
                    .update({
                  'name': nameCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                });
                if (!mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text("Profile successfully updated")));
              }
            },
            child: const Text("Save Changes"),
          )
        ],
      ),
    );
  }

  Widget _buildDialogTextField(
      TextEditingController ctrl, String label, IconData icon,
      {bool isPhone = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: accentBlue, size: 20),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accentBlue)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }

  // ==========================================
  // 2. LOGOUT LOGIC
  // ==========================================
  Future<void> _handleLogout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (user == null)
      return const Scaffold(body: Center(child: Text("No User Logged In")));

    return Scaffold(
      backgroundColor: bgLight,
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryNavy));
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text("Unable to load profile data."));
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;
          String name = data['name'] ?? "Guest User";
          String email = user?.email ?? "No Email Found";
          String phone = data['phone'] ?? "Not Provided";
          String role = data['role'] ?? "Passenger";
          String status =
              (data['status'] ?? "Pending").toString().toUpperCase();
          String? profileUrl = data['profilePic'];

          return SingleChildScrollView(
            child: Column(
              children: [
                // --- TOP DESIGNER HEADER ---
                Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    ClipPath(
                      clipper: HeaderClipper(),
                      child: Container(
                        height: 240,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [primaryNavy, accentBlue],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 60,
                      child: const Text(
                        "ACCOUNT PROFILE",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14.0, // Fixed: Direct value
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -50,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black12,
                                blurRadius: 15,
                                offset: Offset(0, 8))
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 60,
                          backgroundColor: Colors.grey.shade100,
                          backgroundImage:
                              profileUrl != null && profileUrl.isNotEmpty
                                  ? NetworkImage(profileUrl)
                                  : null,
                          child: profileUrl == null || profileUrl.isEmpty
                              ? Icon(Icons.person_rounded,
                                  size: 50, color: accentBlue.withOpacity(0.5))
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 60),

                // --- IDENTITY SECTION ---
                Text(
                  name,
                  style: TextStyle(
                      fontSize: 24.0,
                      fontWeight: FontWeight.bold,
                      color: primaryNavy),
                ),
                const SizedBox(height: 5),
                Text(
                  email,
                  style: TextStyle(
                      fontSize: 14.0,
                      color: greyText,
                      fontWeight: FontWeight.w500),
                ),

                const SizedBox(height: 20),

                ActionChip(
                  onPressed: () => _showEditDialog(data),
                  backgroundColor: accentBlue.withOpacity(0.1),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  label: Text(
                    "Edit Profile",
                    style: TextStyle(
                        color: primaryNavy,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.0),
                  ),
                  avatar: Icon(Icons.edit_note_rounded,
                      size: 16, color: primaryNavy),
                ),

                const SizedBox(height: 30),

                // --- INFORMATION CARDS ---
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: [
                      _buildModernTile(
                          Icons.phone_android_rounded, "Phone Number", phone),
                      _buildModernTile(
                          Icons.shield_outlined, "Verified Role", role),
                      _buildModernTile(
                        Icons.verified_user_rounded,
                        "Current Status",
                        status,
                        isStatus: true,
                        statusValue: status,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                // --- SIGN OUT ---
                TextButton.icon(
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout_rounded,
                      color: Colors.redAccent, size: 20),
                  label: const Text(
                    "Sign Out of BusHub",
                    style: TextStyle(
                        color: Colors.redAccent, fontWeight: FontWeight.bold),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 30, vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30)),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildModernTile(IconData icon, String title, String value,
      {bool isStatus = false, String? statusValue}) {
    Color valColor = primaryNavy;
    if (isStatus) {
      valColor = (statusValue == 'APPROVED' ||
              statusValue == 'ACTIVE' ||
              statusValue == 'USER')
          ? Colors.green.shade700
          : Colors.orange.shade700;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: bgLight, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: accentBlue, size: 22),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                      fontSize: 11.0,
                      color: greyText,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                      fontSize: 15.0,
                      fontWeight: FontWeight.w700,
                      color: valColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    var path = Path();
    path.lineTo(0, size.height - 40);
    path.quadraticBezierTo(
        size.width / 2, size.height, size.width, size.height - 40);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}
