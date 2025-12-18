import 'package:flutter/material.dart';
import '../profile/profile_screen.dart';
import '../admin/admin_dashboard.dart';
import '../donors/donor_list_screen.dart';
import '../gamification/gamification_screen.dart';
import '../auth/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/firebase_service.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final _tabs = [ProfileScreen(), DonorListScreen(), const GamificationScreen()];
  bool _isSuperAdmin = false;

  @override
  void initState() {
    super.initState();
    _ensureDemoSuperAdmin();
    _determineRole();
  }

  Future<void> _ensureDemoSuperAdmin() async {
    // Seed a demo super-admin account if not already present (demo only)
    if (FirebaseService.initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('demo_users') ?? <String>[];
    final found = list.any((s) {
      try {
        final Map<String, dynamic> u = jsonDecode(s);
        return (u['email'] ?? '') == 'superadmin@bloodbridge.app';
      } catch (_) {
        return false;
      }
    });
    if (!found) {
      final superAdmin = {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'name': 'Super Admin',
        'email': 'superadmin@bloodbridge.app',
        'password': 'superadmin',
        'contact': '',
        'bloodGroup': '',
        'role': 'super_admin',
        'location': '',
        'photoData': '',
        'createdAt': DateTime.now().toIso8601String(),
        'approved': true,
      };
      list.insert(0, jsonEncode(superAdmin));
      await prefs.setStringList('demo_users', list);
    }
  }

  Future<void> _determineRole() async {
    if (FirebaseService.initialized) {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return setState(() => _isSuperAdmin = false);
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        final role = doc.data()?['role'] ?? '';
        setState(() => _isSuperAdmin = role == 'super_admin');
      } catch (_) {
        setState(() => _isSuperAdmin = false);
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString('demo_current_email');
      if (email == null) return setState(() => _isSuperAdmin = false);
      final list = prefs.getStringList('demo_users') ?? <String>[];
      for (final s in list) {
        try {
          final Map<String, dynamic> u = jsonDecode(s);
          if ((u['email'] ?? '') == email) {
            setState(() => _isSuperAdmin = (u['role'] ?? '') == 'super_admin');
            return;
          }
        } catch (_) {}
      }
      setState(() => _isSuperAdmin = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Blood Bridge')),
      drawer: Drawer(
        child: ListView(
          children: [
            DrawerHeader(decoration: BoxDecoration(color: Colors.red), child: Text('Blood Bridge', style: TextStyle(color: Colors.white))),
            ListTile(title: Text('Home'), leading: Icon(Icons.home), onTap: () => Navigator.of(context).pop()),
            if (_isSuperAdmin)
              ListTile(title: Text('Admin Dashboard'), leading: Icon(Icons.dashboard), onTap: () { Navigator.of(context).pop(); Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminDashboard())); }),
            ListTile(title: Text('Logout'), leading: Icon(Icons.exit_to_app), onTap: () async {
              Navigator.of(context).pop();
              // perform logout for Firebase or demo
              if (FirebaseService.initialized) {
                await FirebaseAuth.instance.signOut();
              }
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('demo_logged_in', false);
              await prefs.remove('demo_current_email');
              Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LoginScreen()));
            }),
          ],
        ),
      ),
      body: _tabs[_index],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (v) => setState(() => _index = v),
        items: [
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Donors'),
          BottomNavigationBarItem(icon: Icon(Icons.emoji_events), label: 'Gamify'),
        ],
      ),
    );
  }
}
