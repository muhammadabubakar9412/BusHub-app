import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Adjust these imports to match your actual file paths
import 'active_trip_screen.dart';
import 'maintenance_screen.dart';
import 'safety_check_screen.dart';
import 'package:gobus/modules/auth/login_screen.dart';

class DriverHomeTab extends StatefulWidget {
  const DriverHomeTab({super.key});

  @override
  State<DriverHomeTab> createState() => _DriverHomeTabState();
}

class _DriverHomeTabState extends State<DriverHomeTab> {
  final User? user = FirebaseAuth.instance.currentUser;
  final Color primaryNavy = const Color(0xFF2B4C7E);
  final Color accentBlue = const Color(0xFF567EBB);

  String _driverName = "Driver";
  String _driverInitial = "D";
  bool _isDutyActive = false;

  @override
  void initState() {
    super.initState();
    _loadDriverData();
  }

  Future<void> _loadDriverData() async {
    if (user != null) {
      try {
        var doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .get();
        if (doc.exists && mounted) {
          setState(() {
            _driverName =
                doc.data()?['name'] ?? doc.data()?['fullName'] ?? "Driver";
            _driverInitial =
                _driverName.isNotEmpty ? _driverName[0].toUpperCase() : "D";
            _isDutyActive = doc.data()?['isDutyActive'] ?? false;
          });
        }
      } catch (e) {
        debugPrint("Error loading driver data: $e");
      }
    }
  }

  Future<void> _toggleDutyStatus(bool value) async {
    setState(() => _isDutyActive = value);
    if (user != null) {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .update({
        'isDutyActive': value,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value
              ? "You are now ACTIVE and visible for dispatch."
              : "You are now IDLE."),
          backgroundColor: value ? Colors.green.shade700 : Colors.grey.shade800,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  Stream<List<Map<String, dynamic>>> _getAssignedShifts() {
    if (user == null) return Stream.value([]);

    return FirebaseFirestore.instance
        .collection('buses')
        .where('driverId', isEqualTo: user!.uid)
        .snapshots()
        .map((snapshot) {
      var activeDocs = snapshot.docs.where((doc) {
        var data = doc.data();
        return data['tripStatus'] == 'idle' || data['tripStatus'] == 'active';
      }).toList();
      return activeDocs.map((doc) {
        var data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _getAssignedShifts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                  child: Text("Error loading data: ${snapshot.error}",
                      style: const TextStyle(color: Colors.red)));
            }

            List<Map<String, dynamic>> assignedShifts = snapshot.data ?? [];
            Map<String, dynamic>? currentShift =
                assignedShifts.isNotEmpty ? assignedShifts.first : null;

            return Stack(
              children: [
                // Background Gradient
                Container(
                  height: 320,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accentBlue, primaryNavy],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(50),
                      bottomRight: Radius.circular(50),
                    ),
                  ),
                ),
                Positioned(
                    top: -50,
                    right: -50,
                    child: CircleAvatar(
                        radius: 100,
                        backgroundColor: Colors.white.withOpacity(0.05))),
                Positioned(
                    top: 100,
                    left: -30,
                    child: CircleAvatar(
                        radius: 60,
                        backgroundColor: Colors.white.withOpacity(0.05))),

                SafeArea(
                  child: CustomScrollView(
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 10),

                              // Top Bar (FIXED OVERFLOW)
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 24,
                                          backgroundColor: Colors.white,
                                          child: Text(_driverInitial,
                                              style: TextStyle(
                                                  color: primaryNavy,
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.bold)),
                                        ),
                                        const SizedBox(width: 15),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text("Welcome back,",
                                                  style: TextStyle(
                                                      color: Colors.white
                                                          .withOpacity(0.8),
                                                      fontSize: 13)),
                                              Text(_driverName,
                                                  style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 22,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      letterSpacing: 0.5),
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () async {
                                      await FirebaseAuth.instance.signOut();
                                      if (context.mounted) {
                                        Navigator.pushReplacement(
                                            context,
                                            MaterialPageRoute(
                                                builder: (_) =>
                                                    const LoginScreen()));
                                      }
                                    },
                                    icon: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.2),
                                          shape: BoxShape.circle),
                                      child: const Icon(Icons.logout,
                                          color: Colors.white, size: 20),
                                    ),
                                  )
                                ],
                              ),

                              const SizedBox(height: 30),

                              // Duty Status Toggle (FIXED OVERFLOW)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 15),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: Colors.white.withOpacity(0.2)),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text("Duty Status",
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold)),
                                          const SizedBox(height: 4),
                                          Text(
                                            _isDutyActive
                                                ? "You are ready for dispatch"
                                                : "You are currently off-duty",
                                            style: TextStyle(
                                                color: Colors.white
                                                    .withOpacity(0.7),
                                                fontSize: 12),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(_isDutyActive ? "ACTIVE" : "IDLE",
                                            style: TextStyle(
                                                color: _isDutyActive
                                                    ? Colors.greenAccent
                                                    : Colors.white70,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14)),
                                        const SizedBox(width: 10),
                                        CupertinoSwitch(
                                          value: _isDutyActive,
                                          activeColor:
                                              Colors.greenAccent.shade700,
                                          trackColor:
                                              Colors.white.withOpacity(0.3),
                                          onChanged: _toggleDutyStatus,
                                        ),
                                      ],
                                    )
                                  ],
                                ),
                              ),

                              const SizedBox(height: 25),

                              if (currentShift != null)
                                _buildUpcomingShiftBanner(currentShift)
                              else
                                _buildNoShiftBanner(),

                              const SizedBox(height: 30),
                              const Text("Quick Actions",
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                      letterSpacing: 0.5)),
                              const SizedBox(height: 15),
                            ],
                          ),
                        ),
                      ),

                      // Grid Menu
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 15,
                            mainAxisSpacing: 15,
                            childAspectRatio: 1.05,
                          ),
                          delegate: SliverChildListDelegate([
                            _buildMenuCard(
                                "Start Trip",
                                "Begin assigned route",
                                Icons.play_arrow_rounded,
                                currentShift != null
                                    ? primaryNavy
                                    : Colors.grey,
                                currentShift != null
                                    ? Colors.red.shade50
                                    : Colors.grey.shade100, () {
                              if (currentShift != null) {
                                Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const ActiveTripScreen()));
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            "No bus assigned to you currently.")));
                              }
                            }),
                            _buildMenuCard(
                                "My Schedule",
                                "View shift details",
                                Icons.calendar_month_rounded,
                                Colors.blue.shade700,
                                Colors.blue.shade50,
                                () => _showScheduleBottomSheet(assignedShifts)),
                            _buildMenuCard(
                                "Safety Check",
                                "Pre-trip clearance",
                                Icons.verified_user_rounded,
                                Colors.green.shade700,
                                Colors.green.shade50,
                                () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const SafetyCheckScreen()))),
                            _buildMenuCard(
                                "Maintenance",
                                "Report issues",
                                Icons.build_circle_rounded,
                                Colors.orange.shade700,
                                Colors.orange.shade50,
                                () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const MaintenanceScreen()))),
                          ]),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 40)),
                    ],
                  ),
                )
              ],
            );
          }),
    );
  }

  // --- WIDGET: UPCOMING SHIFT BANNER (FIXED OVERFLOW) ---
  Widget _buildUpcomingShiftBanner(Map<String, dynamic> shift) {
    String vehicle = shift['vehicleNumber'] ?? "Unknown Bus";
    String shiftS = shift['shiftStart'] ?? "--:--";
    String shiftE = shift['shiftEnd'] ?? "--:--";
    String startP = shift['startPoint']?['name'] ?? "Start";
    String endP = shift['endPoint']?['name'] ?? "End";
    bool isActive = shift['tripStatus'] == 'active';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 30,
                offset: const Offset(0, 15))
          ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                      color: isActive
                          ? Colors.green.withOpacity(0.15)
                          : Colors.orange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(isActive ? Icons.sensors : Icons.schedule,
                          color: isActive
                              ? Colors.green.shade700
                              : Colors.orange.shade700,
                          size: 16),
                      const SizedBox(width: 6),
                      Flexible(
                          child: Text(
                              isActive ? "TRIP ACTIVE" : "UPCOMING SHIFT",
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: isActive
                                      ? Colors.green.shade700
                                      : Colors.orange.shade700,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  letterSpacing: 0.5))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10)),
                child: Text("$shiftS - $shiftE",
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade800,
                        fontSize: 12)),
              )
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                      color: primaryNavy.withOpacity(0.1),
                      shape: BoxShape.circle),
                  child: Icon(Icons.directions_bus_rounded,
                      color: primaryNavy, size: 30)),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Bus $vehicle",
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.black87),
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Text("$startP ➔ $endP",
                        style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                            fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildNoShiftBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(25),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 30,
                offset: const Offset(0, 15))
          ]),
      child: Row(
        children: [
          Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                  color: Colors.green.shade50, shape: BoxShape.circle),
              child: Icon(Icons.check_circle_rounded,
                  color: Colors.green.shade400, size: 35)),
          const SizedBox(width: 18),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text("You're all caught up!",
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Colors.black87)),
                SizedBox(height: 6),
                Text(
                    "No buses are currently assigned to you. Wait for admin instructions.",
                    style: TextStyle(
                        color: Colors.grey, fontSize: 13, height: 1.4)),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildMenuCard(String title, String subtitle, IconData icon,
      Color iconColor, Color bgColor, VoidCallback onTap) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(25),
      elevation: 4,
      shadowColor: Colors.black.withOpacity(0.15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(25),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: Colors.grey.shade100, width: 1.5)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: bgColor, borderRadius: BorderRadius.circular(15)),
                  child: Icon(icon, color: iconColor, size: 28)),
              const Spacer(),
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Colors.black87),
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 11,
                      fontWeight: FontWeight.w500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  void _showScheduleBottomSheet(List<Map<String, dynamic>> shifts) {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return Container(
            height: MediaQuery.of(context).size.height * 0.7,
            decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                    child: Container(
                        margin: const EdgeInsets.only(top: 15, bottom: 20),
                        width: 60,
                        height: 6,
                        decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10)))),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.0),
                    child: Text("My Assigned Shifts",
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Colors.black87))),
                const SizedBox(height: 20),
                Expanded(
                  child: shifts.isEmpty
                      ? Center(
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                              Icon(Icons.event_busy,
                                  size: 60, color: Colors.grey.shade300),
                              const SizedBox(height: 15),
                              Text("No shifts scheduled.",
                                  style: TextStyle(
                                      color: Colors.grey.shade500,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500))
                            ]))
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: shifts.length,
                          itemBuilder: (context, index) {
                            final shift = shifts[index];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 18),
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                  border:
                                      Border.all(color: Colors.grey.shade200),
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white,
                                  boxShadow: [
                                    BoxShadow(
                                        color: Colors.black.withOpacity(0.03),
                                        blurRadius: 10,
                                        offset: const Offset(0, 5))
                                  ]),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                          child: Row(children: [
                                        Icon(Icons.directions_bus,
                                            color: primaryNavy, size: 20),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: Text(
                                                "Bus ${shift['vehicleNumber'] ?? 'N/A'}",
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 18,
                                                    color: Colors.black87),
                                                overflow:
                                                    TextOverflow.ellipsis))
                                      ])),
                                      const SizedBox(width: 10),
                                      Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                              color: Colors.grey.shade100,
                                              borderRadius:
                                                  BorderRadius.circular(8)),
                                          child: Text(
                                              "${shift['shiftStart']} - ${shift['shiftEnd']}",
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.grey.shade700,
                                                  fontSize: 12))),
                                    ],
                                  ),
                                  const Divider(
                                      height: 30, color: Color(0xFFEEEEEE)),
                                  Row(children: [
                                    Icon(Icons.trip_origin,
                                        color: Colors.green.shade600, size: 16),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(
                                            "${shift['startPoint']?['name'] ?? 'Unknown'}",
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w500),
                                            overflow: TextOverflow.ellipsis))
                                  ]),
                                  const Padding(
                                      padding: EdgeInsets.only(left: 7.0),
                                      child: SizedBox(
                                          height: 15,
                                          child: VerticalDivider(
                                              color: Colors.grey,
                                              thickness: 1.5))),
                                  Row(children: [
                                    Icon(Icons.location_on,
                                        color: primaryNavy, size: 16),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(
                                            "${shift['endPoint']?['name'] ?? 'Unknown'}",
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w500),
                                            overflow: TextOverflow.ellipsis))
                                  ]),
                                  const SizedBox(height: 15),
                                  Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                          color: shift['tripStatus'] == 'active'
                                              ? Colors.green.shade50
                                              : Colors.orange.shade50,
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      child: Text(
                                          "Status: ${shift['tripStatus'].toString().toUpperCase()}",
                                          style: TextStyle(
                                              color: shift['tripStatus'] ==
                                                      'active'
                                                  ? Colors.green.shade700
                                                  : Colors.orange.shade700,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11))),
                                ],
                              ),
                            );
                          },
                        ),
                )
              ],
            ),
          );
        });
  }
}
