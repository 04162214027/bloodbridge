import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

class UserProfileScreen extends StatefulWidget {
  final Map<String, dynamic>? demoData;
  final String? firebaseUid;

  const UserProfileScreen({super.key, this.demoData, this.firebaseUid});

  @override
  _UserProfileScreenState createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  Future<Map<String, dynamic>?> _load() async {
    if (widget.demoData != null) return widget.demoData;
    if (widget.firebaseUid != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(widget.firebaseUid).get();
        final data = doc.data();
        if (data == null) return null;
        if (data['createdAt'] is Timestamp) {
          data['createdAt'] = (data['createdAt'] as Timestamp).toDate().toIso8601String();
        }
        return data;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _load(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return Scaffold(body: Center(child: CircularProgressIndicator()));
        final data = snap.data;
        if (data == null) return Scaffold(appBar: AppBar(title: Text('Profile')), body: Center(child: Text('Profile not found')));

        Widget avatar;
        try {
          final pd = data['photoData'] ?? '';
          if (pd is String && pd.isNotEmpty) {
            final bytes = base64Decode(pd);
            avatar = CircleAvatar(radius: 48, backgroundImage: MemoryImage(bytes));
          } else {
            avatar = CircleAvatar(radius: 48, child: Icon(Icons.person, size: 48));
          }
        } catch (e) {
          avatar = CircleAvatar(radius: 48, child: Icon(Icons.person, size: 48));
        }

        final role = data['role'] ?? '';
        final blood = data['bloodGroup'] ?? '';
        final approved = data['approved'] == true;

        return Scaffold(
          appBar: AppBar(title: Text('${data['name'] ?? 'Profile'}')),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    avatar,
                    SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(data['name'] ?? 'No name', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text(blood.isNotEmpty ? '$blood • ${role[0].toUpperCase()}${role.substring(1)}' : (data['email'] ?? '')),
                        if (role == 'donor') SizedBox(height: 6),
                        if (role == 'donor') Text(approved ? 'Approved' : 'Pending approval', style: TextStyle(color: approved ? Colors.green : Colors.orange)),
                      ],
                    )
                  ],
                ),
                SizedBox(height: 24),
                Text('Contact', style: TextStyle(fontWeight: FontWeight.bold)),
                ListTile(leading: Icon(Icons.email), title: Text(data['email'] ?? '')),
                ListTile(leading: Icon(Icons.phone), title: Text(data['contact'] ?? '')),
                SizedBox(height: 12),
                Text('Location', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(data['location'] ?? ''),
                SizedBox(height: 12),
                Text('Member since', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(data['createdAt'] != null ? data['createdAt'].toString() : ''),
                const SizedBox(height: 18),
                Text('Superadmin Contacts', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                // Load contacts from Firestore meta doc or demo prefs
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
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(icon: Icon(Icons.copy), onPressed: () { Clipboard.setData(ClipboardData(text: c)); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $c'))); }),
                          IconButton(icon: Icon(Icons.call), onPressed: () async { final uri = Uri.parse('tel:$c'); try { await launchUrl(uri); } catch (_) {} }),
                        ]),
                      )).toList(),
                    );
                  },
                ),
              ],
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
      } catch (_) { return <String>[]; }
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('superadmin_contacts') ?? <String>[];
  }
}
