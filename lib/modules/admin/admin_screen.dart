import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

// --- IMPORTANT: Import your Login Screen here ---
import 'package:gobus/modules/auth/login_screen.dart';

// Import Tabs
import 'tabs/analytics_tab.dart';
import 'tabs/fleet_tab.dart';
import 'tabs/feedback_tab.dart';
import 'tabs/requests_tab.dart';
import 'tabs/users_tab.dart';
import 'tabs/maintenance_tab.dart';
import 'tabs/admin_cancellations_screen.dart';

const Color kAdminDark = Color(0xFF2B4C7E);
const Color kAdminMain = Color(0xFF567EBB);

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _currentIndex = 0;

  Stream<QuerySnapshot>? _unresolvedSosStream;
  Stream<QuerySnapshot>? _allEmergenciesStream;

  // Local Notifications Plugin
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  final List<Map<String, dynamic>> _tabs = [
    {
      "screen": const AnalyticsTab(),
      "title": "Dashboard",
      "subtitle": "Overview & Statistics",
      "icon": Icons.dashboard_outlined,
      "activeIcon": Icons.dashboard,
      "label": "Dash"
    },
    {
      "screen": const BusFleetTab(),
      "title": "Fleet Manager",
      "subtitle": "Manage Buses & Routes",
      "icon": Icons.directions_bus_outlined,
      "activeIcon": Icons.directions_bus,
      "label": "Fleet"
    },
    {
      "screen": const MaintenanceTab(),
      "title": "Maintenance",
      "subtitle": "Vehicle Health Reports",
      "icon": Icons.build_circle_outlined,
      "activeIcon": Icons.build_circle,
      "label": "Service"
    },
    {
      "screen": const FeedbackTab(),
      "title": "User Feedback",
      "subtitle": "Support & Replies",
      "icon": Icons.chat_bubble_outline,
      "activeIcon": Icons.chat_bubble,
      "label": "Support"
    },
    {
      "screen": const RequestsTab(),
      "title": "Approvals",
      "subtitle": "Pending Registrations",
      "icon": Icons.verified_user_outlined,
      "activeIcon": Icons.verified_user,
      "label": "Approvals"
    },
    {
      "screen": const UsersTab(),
      "title": "User Database",
      "subtitle": "View & Manage Users",
      "icon": Icons.group_outlined,
      "activeIcon": Icons.group,
      "label": "Users"
    },
    {
      "screen": const AdminCancellationsScreen(),
      "title": "Cancellations",
      "subtitle": "Manage Refunds & Seats",
      "icon": Icons.money_off_csred_outlined,
      "activeIcon": Icons.money_off_csred,
      "label": "Refunds"
    }
  ];

  @override
  void initState() {
    super.initState();
    _initializeNotifications();

    _allEmergenciesStream =
        FirebaseFirestore.instance.collection('emergencies').snapshots();

    _unresolvedSosStream = FirebaseFirestore.instance
        .collection('emergencies')
        .where('status', isEqualTo: 'unresolved')
        .snapshots();

    _unresolvedSosStream!.listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          var data = change.doc.data() as Map<String, dynamic>?;
          if (data != null) {
            String busNo = data['vehicleNumber'] ?? 'Unknown Bus';
            String type = data['type'] ?? 'Emergency';
            _showSystemNotification(
                "🚨 SOS: $busNo", "Reported: $type. Open app to resolve.");
          }
        }
      }
    });
  }

  Future<void> _initializeNotifications() async {
    await Permission.notification.request();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    // FIXED: Using Named Parameters and the exact correct parameter name 'settings'
    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
    );
  }

  Future<void> _showSystemNotification(String title, String body) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'admin_sos_channel',
      'Admin SOS Alerts',
      importance: Importance.max,
      priority: Priority.high,
      color: kAdminMain,
      enableVibration: true,
      playSound: true,
    );
    const NotificationDetails platformDetails =
        NotificationDetails(android: androidDetails);

    // FIXED: Using Named Parameters correctly
    await flutterLocalNotificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: title,
      body: body,
      notificationDetails: platformDetails,
    );
  }

  Future<void> _handleLogout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  void _showReplyDialog(String docId, String vehicleNumber) {
    TextEditingController replyController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.reply_rounded, color: kAdminMain),
            const SizedBox(width: 10),
            Text("Reply to $vehicleNumber"),
          ],
        ),
        content: TextField(
          controller: replyController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: "E.g., Working on it, sending new bus...",
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kAdminMain,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (replyController.text.trim().isEmpty) return;
              Navigator.pop(context);

              await FirebaseFirestore.instance
                  .collection('emergencies')
                  .doc(docId)
                  .update({
                'status': 'resolved',
                'adminReply': replyController.text.trim(),
                'resolvedAt': FieldValue.serverTimestamp(),
              });

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text("Reply sent and marked as resolved."),
                    backgroundColor: Colors.green));
              }
            },
            child: const Text("Send Reply"),
          )
        ],
      ),
    );
  }

  void _openSOSModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: const BoxDecoration(
          color: Color(0xFFF8F9FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 20),
              width: 50,
              height: 5,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10)),
            ),
            const Text("Emergency Alerts",
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: kAdminDark)),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                  stream: _allEmergenciesStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(
                          child: CircularProgressIndicator(color: kAdminMain));
                    }

                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.shield_rounded,
                                size: 80, color: Colors.grey.shade300),
                            const SizedBox(height: 16),
                            Text("No Emergencies Reported",
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey.shade500)),
                          ],
                        ),
                      );
                    }

                    var docs = snapshot.data!.docs.toList();

                    docs.sort((a, b) {
                      var dataA = a.data() as Map<String, dynamic>;
                      var dataB = b.data() as Map<String, dynamic>;
                      Timestamp? t1 = dataA['timestamp'] as Timestamp?;
                      Timestamp? t2 = dataB['timestamp'] as Timestamp?;
                      if (t1 == null) return 1;
                      if (t2 == null) return -1;
                      return t2.compareTo(t1);
                    });

                    return ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 15),
                      itemBuilder: (context, index) {
                        var data = docs[index].data() as Map<String, dynamic>;
                        String docId = docs[index].id;

                        String status = data['status'] ?? 'unresolved';
                        bool isResolved = status == 'resolved';

                        String vehicleNo =
                            data['vehicleNumber'] ?? 'Unknown Bus';
                        String type = data['type'] ?? 'Emergency';
                        String details =
                            data['details'] ?? 'No extra details provided.';
                        String adminReply = data['adminReply'] ?? '';

                        Timestamp? ts = data['timestamp'] as Timestamp?;
                        String timeString = ts != null
                            ? DateFormat('dd MMM, hh:mm a').format(ts.toDate())
                            : 'Just now';

                        return Card(
                          elevation: isResolved ? 1 : 4,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                              side: BorderSide(
                                  color: isResolved
                                      ? Colors.grey.shade300
                                      : const Color.fromARGB(
                                          255, 121, 155, 203),
                                  width: 2)),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: isResolved
                                            ? Colors.green.shade50
                                            : Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        isResolved
                                            ? "RESOLVED"
                                            : "ACTION REQUIRED",
                                        style: TextStyle(
                                          color: isResolved
                                              ? Colors.green.shade700
                                              : const Color.fromARGB(
                                                  255, 95, 115, 211),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    Text(timeString,
                                        style: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Icon(Icons.warning_amber_rounded,
                                        color: isResolved
                                            ? Colors.grey
                                            : Colors.red),
                                    const SizedBox(width: 8),
                                    Text(type,
                                        style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text("Bus: $vehicleNo",
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blueGrey)),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8.0),
                                  child: Divider(),
                                ),
                                Text(details,
                                    style: const TextStyle(fontSize: 14)),
                                if (adminReply.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                        color: Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color: Colors.grey.shade300)),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text("Your Reply:",
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.grey)),
                                        const SizedBox(height: 4),
                                        Text(adminReply,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  )
                                ],
                                if (!isResolved) ...[
                                  const SizedBox(height: 15),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: kAdminMain,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10))),
                                      icon: const Icon(Icons.reply),
                                      label: const Text("Reply & Resolve",
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      onPressed: () =>
                                          _showReplyDialog(docId, vehicleNo),
                                    ),
                                  )
                                ]
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  }),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = _tabs[_currentIndex];

    return Scaffold(
      backgroundColor: kAdminDark,
      body: Stack(
        children: [
          Container(
            height: MediaQuery.of(context).size.height * 0.4,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [kAdminMain, kAdminDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentTab["title"],
                              style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              currentTab["subtitle"],
                              style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withOpacity(0.7),
                                  letterSpacing: 0.5),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          StreamBuilder<QuerySnapshot>(
                            stream: _unresolvedSosStream,
                            builder: (context, snapshot) {
                              int unreadCount = snapshot.hasData
                                  ? snapshot.data!.docs.length
                                  : 0;
                              return GestureDetector(
                                onTap: _openSOSModal,
                                child: Container(
                                  margin: const EdgeInsets.only(right: 10),
                                  decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color:
                                              Colors.white.withOpacity(0.2))),
                                  child: Stack(
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.all(10.0),
                                        child: Icon(Icons.notifications_rounded,
                                            color: Colors.white, size: 24),
                                      ),
                                      if (unreadCount > 0)
                                        Positioned(
                                          right: 6,
                                          top: 6,
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                                color: Colors.orangeAccent,
                                                shape: BoxShape.circle),
                                            child: Text(
                                              unreadCount > 9
                                                  ? '9+'
                                                  : unreadCount.toString(),
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        )
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          Container(
                            decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.2))),
                            child: IconButton(
                              icon: const Icon(Icons.logout_rounded,
                                  color: Colors.white, size: 24),
                              tooltip: "Logout",
                              onPressed: _handleLogout,
                            ),
                          ),
                        ],
                      )
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F7FA),
                      borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(35),
                          topRight: Radius.circular(35)),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 20,
                            offset: const Offset(0, -5))
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(35),
                          topRight: Radius.circular(35)),
                      child: IndexedStack(
                        index: _currentIndex,
                        children: _tabs
                            .map((tab) => tab["screen"] as Widget)
                            .toList(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: Colors.white, boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, -5))
        ]),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          selectedItemColor: kAdminMain,
          unselectedItemColor: Colors.grey.shade400,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 0,
          selectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
          unselectedLabelStyle: const TextStyle(fontSize: 10),
          onTap: (index) => setState(() => _currentIndex = index),
          items: _tabs
              .map((tab) => BottomNavigationBarItem(
                    icon: Icon(tab["icon"]),
                    activeIcon: Icon(tab["activeIcon"]),
                    label: tab["label"],
                  ))
              .toList(),
        ),
      ),
    );
  }
}
