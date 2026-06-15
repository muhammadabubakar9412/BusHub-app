import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  // Controllers
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final phoneController = TextEditingController();
  final cnicController = TextEditingController();

  // Driver Specific
  final licenseController = TextEditingController();
  final vehicleController = TextEditingController();
  final experienceController = TextEditingController();

  // State
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool loading = false;
  String selectedRole = 'User';

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  // Brand Colors (Matching BusHub Logo)
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);
  final Color darkText = const Color(0xFF1A1C1E);
  final Color lightText = const Color(0xFF6C757D);

  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _animController, curve: Curves.easeOutCubic));

    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    phoneController.dispose();
    cnicController.dispose();
    licenseController.dispose();
    vehicleController.dispose();
    experienceController.dispose();
    super.dispose();
  }

  Future<void> register() async {
    if (nameController.text.isEmpty ||
        emailController.text.isEmpty ||
        passwordController.text.isEmpty) {
      _showSnackbar("Please fill in the basic fields");
      return;
    }

    if (passwordController.text != confirmPasswordController.text) {
      _showSnackbar("Passwords do not match");
      return;
    }

    setState(() => loading = true);

    try {
      UserCredential userCredential =
          await _auth.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      String status = (selectedRole == 'User') ? 'approved' : 'pending';

      Map<String, dynamic> userData = {
        'uid': userCredential.user!.uid,
        'name': nameController.text.trim(),
        'email': emailController.text.trim(),
        'phone': phoneController.text.trim(),
        'role': selectedRole,
        'status': status,
        'createdAt': FieldValue.serverTimestamp(),
      };

      if (selectedRole != 'User') {
        userData['cnic'] = cnicController.text.trim();
      }

      if (selectedRole == 'Driver') {
        userData['licenseNumber'] = licenseController.text.trim();
        userData['vehicleNumber'] = vehicleController.text.trim();
        userData['experience'] = experienceController.text.trim();
      }

      await _firestore
          .collection('users')
          .doc(userCredential.user!.uid)
          .set(userData);

      if (!mounted) return;

      String message = selectedRole == 'User'
          ? "Registration Successful!"
          : "Application Submitted for Approval.";

      _showSnackbar(message, isError: false);

      if (status == 'pending') {
        await _auth.signOut();
      }

      await Future.delayed(const Duration(seconds: 1));
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      _showSnackbar(e.message ?? "Registration Error");
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _showSnackbar(String msg, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? primaryNavy : Colors.green[700],
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            // --- UPDATED HEADER ---
            Stack(
              children: [
                ClipPath(
                  clipper: WaveClipper(),
                  child: Container(
                    height: 220,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [primaryNavy, accentBlue],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new,
                          color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 60,
                  left: 0,
                  right: 0,
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: Column(
                      children: [
                        const Text(
                          "Create Account",
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          "Join the BusHub network today",
                          style:
                              TextStyle(color: Colors.white.withOpacity(0.8)),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),

            // --- FORM SECTION ---
            SlideTransition(
              position: _slideAnim,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(25),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10))
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("I want to join as a...",
                              style: TextStyle(
                                  color: darkText,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16)),
                          const SizedBox(height: 15),
                          Row(
                            children: [
                              Expanded(
                                  child: _buildRoleCard("Passenger", "User",
                                      Icons.person_outline)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: _buildRoleCard("Driver", "Driver",
                                      Icons.directions_bus_filled_outlined)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: _buildRoleCard("Staff", "Conductor",
                                      Icons.badge_outlined)),
                            ],
                          ),
                          const SizedBox(height: 30),

                          _buildCustomField(
                              controller: nameController,
                              hint: "Full Name",
                              icon: Icons.person_outline_rounded),
                          const SizedBox(height: 15),
                          _buildCustomField(
                              controller: emailController,
                              hint: "Email Address",
                              icon: Icons.alternate_email_rounded),
                          const SizedBox(height: 15),
                          _buildCustomField(
                              controller: phoneController,
                              hint: "Phone Number",
                              icon: Icons.phone_android_rounded),
                          const SizedBox(height: 15),
                          _buildCustomField(
                            controller: passwordController,
                            hint: "Password",
                            icon: Icons.lock_open_rounded,
                            isPassword: true,
                            obscureState: _obscurePassword,
                            onToggle: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                          ),
                          const SizedBox(height: 15),
                          _buildCustomField(
                            controller: confirmPasswordController,
                            hint: "Confirm Password",
                            icon: Icons.lock_outline_rounded,
                            isPassword: true,
                            obscureState: _obscureConfirmPassword,
                            onToggle: () => setState(() =>
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword),
                          ),

                          // DYNAMIC SECTIONS
                          if (selectedRole != 'User') ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Divider(),
                            ),
                            Text("Verification Details",
                                style: TextStyle(
                                    color: primaryNavy,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: 15),
                            _buildCustomField(
                                controller: cnicController,
                                hint: "CNIC Number",
                                icon: Icons.contact_mail_outlined),
                            const SizedBox(height: 15),
                          ],

                          if (selectedRole == 'Driver') ...[
                            _buildCustomField(
                                controller: licenseController,
                                hint: "License Number",
                                icon: Icons.featured_play_list_outlined),
                            const SizedBox(height: 15),
                            _buildCustomField(
                                controller: vehicleController,
                                hint: "Vehicle Plate Number",
                                icon: Icons.numbers_rounded),
                            const SizedBox(height: 15),
                          ],

                          const SizedBox(height: 20),

                          loading
                              ? Center(
                                  child: CircularProgressIndicator(
                                      color: primaryNavy))
                              : SizedBox(
                                  width: double.infinity,
                                  height: 55,
                                  child: ElevatedButton(
                                    onPressed: register,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primaryNavy,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      elevation: 2,
                                    ),
                                    child: Text(
                                      selectedRole == 'User'
                                          ? "CREATE ACCOUNT"
                                          : "SUBMIT APPLICATION",
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.8),
                                    ),
                                  ),
                                ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text("Already a member? ",
                            style: TextStyle(color: lightText)),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Text("Log In",
                              style: TextStyle(
                                  color: primaryNavy,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleCard(String label, String roleValue, IconData icon) {
    bool isSelected = selectedRole == roleValue;
    return GestureDetector(
      onTap: () => setState(() => selectedRole = roleValue),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? primaryNavy : Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
              color: isSelected ? primaryNavy : Colors.grey.shade300,
              width: 1.5),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                      color: primaryNavy.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4))
                ]
              : [],
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? Colors.white : lightText, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : lightText,
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildCustomField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    bool obscureState = false,
    VoidCallback? onToggle,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: controller,
        obscureText: isPassword ? obscureState : false,
        style: TextStyle(color: darkText),
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: accentBlue, size: 20),
          suffixIcon: isPassword
              ? IconButton(
                  icon: Icon(
                      obscureState ? Icons.visibility_off : Icons.visibility,
                      color: lightText,
                      size: 18),
                  onPressed: onToggle,
                )
              : null,
          hintText: hint,
          hintStyle: TextStyle(color: lightText, fontSize: 14),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }
}

class WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    var path = Path();
    path.lineTo(0, size.height - 50);
    var firstControlPoint = Offset(size.width / 4, size.height);
    var firstEndPoint = Offset(size.width / 2, size.height - 30);
    path.quadraticBezierTo(firstControlPoint.dx, firstControlPoint.dy,
        firstEndPoint.dx, firstEndPoint.dy);
    var secondControlPoint = Offset(size.width * 0.75, size.height - 70);
    var secondEndPoint = Offset(size.width, size.height - 20);
    path.quadraticBezierTo(secondControlPoint.dx, secondControlPoint.dy,
        secondEndPoint.dx, secondEndPoint.dy);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}
