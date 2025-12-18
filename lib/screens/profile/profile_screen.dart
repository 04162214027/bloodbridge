import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:flutter/services.dart';
import '../../widgets/app_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  _ProfileScreenState createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<Map<String, dynamic>?> _loadProfile() async {
    // If Firebase is not initialized, try loading demo user from SharedPreferences.
    if (!FirebaseService.initialized) {
      final prefs = await SharedPreferences.getInstance();
      final currentEmail = prefs.getString('demo_current_email');
      final list = prefs.getStringList('demo_users') ?? <String>[];
      if (currentEmail == null) return null;
      try {
        for (final s in list) {
          final Map<String, dynamic> u = jsonDecode(s);
          if ((u['email'] ?? '') == currentEmail) return u;
        }
      } catch (e) {
        return null;
      }
      return null;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {'name': 'Unknown', 'email': user.email ?? ''};
      if (data['createdAt'] is Timestamp) {
        final ts = data['createdAt'] as Timestamp;
        data['createdAt'] = ts.toDate().toIso8601String();
      }
      return data;
    } catch (e) {
      return {'name': 'Unknown', 'email': user.email ?? ''};
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _loadProfile(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return Center(child: CircularProgressIndicator());
        final data = snap.data;
        if (data == null) return Center(child: Text('Not signed in'));

        // Build avatar from photoData if present (base64), otherwise default icon
        Widget avatar;
        try {
          final pd = data['photoData'] ?? '';
          if (pd is String && pd.isNotEmpty) {
            final bytes = base64Decode(pd);
            avatar = CircleAvatar(radius: 36, backgroundImage: MemoryImage(bytes));
          } else {
            avatar = CircleAvatar(radius: 36, child: Icon(Icons.person, size: 36));
          }
        } catch (e) {
          avatar = CircleAvatar(radius: 36, child: Icon(Icons.person, size: 36));
        }

        final role = data['role'] ?? '';
        final blood = data['bloodGroup'] ?? '';
        final approved = data['approved'] == true;

        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 720),
            child: AppCard(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      avatar,
                      SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(data['name'] ?? 'No name', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            SizedBox(height: 4),
                            Text(blood.isNotEmpty ? '$blood • ${role.isNotEmpty ? '${role[0].toUpperCase()}${role.substring(1)}' : ''}' : (data['email'] ?? ''), style: TextStyle(color: Colors.grey[700])),
                            if (role == 'donor') SizedBox(height: 6),
                            if (role == 'donor') Text(approved ? 'Approved' : 'Pending approval', style: TextStyle(color: approved ? Colors.green : Colors.orange)),
                          ],
                        ),
                      )
                    ],
                  ),
                  SizedBox(height: 20),
                  Text('Contact', style: TextStyle(fontWeight: FontWeight.bold)),
                  ListTile(leading: Icon(Icons.email), title: Text(data['email'] ?? '')),
                  ListTile(leading: Icon(Icons.phone), title: Text(data['contact'] ?? '')),
                  SizedBox(height: 12),
                  Text('Member since', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(data['createdAt'] != null ? data['createdAt'].toString() : ''),
                  const SizedBox(height: 18),
                  Text('Superadmin Contacts', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  FutureBuilder<List<String>>(
                    future: _loadSuperadminContacts(),
                    builder: (context, csnap) {
                      if (!csnap.hasData) return const SizedBox.shrink();
                      final contacts = csnap.data!;
                      if (contacts.isEmpty) return Text('No superadmin contacts configured');
                      return Column(
                        children: contacts.map((c) => ListTile(
                          leading: Icon(Icons.phone),
                          title: Text(c),
                          trailing: IconButton(
                            icon: Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: c));
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $c')));
                            },
                          ),
                        )).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<List<String>> _loadSuperadminContacts() async {
    if (FirebaseService.initialized) {
      try {
        final doc = await FirebaseFirestore.instance.collection('meta').doc('app_config').get();
        final data = doc.data() ?? {};
        final List contacts = data['superadmin_contacts'] ?? [];
        return contacts.map((e) => e.toString()).toList();
      } catch (_) {
        return <String>[];
      }
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('superadmin_contacts') ?? <String>[];
  }
}
