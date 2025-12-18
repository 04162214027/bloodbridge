import 'package:flutter/material.dart';
import 'dart:convert';
import '../../services/gamification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'user_profile_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  _AdminDashboardState createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _totalUsers = 0;
  int _donors = 0;
  int _recipients = 0;
  // Selection for inbox details
  Map<String, dynamic>? _selectedItem;
  String? _selectedType; // 'donor_request' | 'emergency' | 'forgot' | 'registration'
  String? _selectedId; // firebase doc id or demo index as string

  @override
  void initState() {
    super.initState();
    // Ensure only super admin can view. If not super admin, navigate back.
    _isSuperAdmin().then((ok) {
      if (!ok) {
        // show brief message and pop
        Future.microtask(() {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Access denied: super admin only')));
          Navigator.of(context).pop();
        });
      } else {
        _loadStats();
      }
    });
  }

  // Guard: if not super_admin, redirect back (demo & Firebase)
  Future<bool> _isSuperAdmin() async {
    if (FirebaseService.initialized) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) return false;
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        final role = doc.data()?['role'] ?? '';
        return role == 'super_admin';
      } catch (_) {
        return false;
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString('demo_current_email');
      if (email == null) return false;
      final list = prefs.getStringList('demo_users') ?? <String>[];
      for (final s in list) {
        try {
          final Map<String, dynamic> u = jsonDecode(s);
          if ((u['email'] ?? '') == email) return (u['role'] ?? '') == 'super_admin';
        } catch (_) {}
      }
      return false;
    }
  }

  Future<void> _loadStats() async {
    if (FirebaseService.initialized) {
      try {
        final snap = await FirebaseFirestore.instance.collection('users').get();
        final docs = snap.docs;
        int donors = 0, recipients = 0;
        for (final d in docs) {
          final r = d.data()['role'] ?? '';
          if (r == 'donor') {
            donors++;
          } else if (r == 'recipient') recipients++;
        }
        setState(() {
          _totalUsers = docs.length;
          _donors = donors;
          _recipients = recipients;
        });
      } catch (e) {
        setState(() {
          _totalUsers = 0;
        });
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('demo_users') ?? <String>[];
      try {
        int donors = 0, recipients = 0;
        for (final s in list) {
          final Map<String, dynamic> u = jsonDecode(s);
          if ((u['role'] ?? '') == 'donor') {
            donors++;
          } else if ((u['role'] ?? '') == 'recipient') recipients++;
        }
        setState(() {
          _totalUsers = list.length;
          _donors = donors;
          _recipients = recipients;
        });
      } catch (e) {
        setState(() {
          _totalUsers = 0;
          _donors = 0;
          _recipients = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Dashboard'), centerTitle: true, elevation: 2),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Overview', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Row(
              children: [
                _statCard('Total users', _totalUsers.toString()),
                const SizedBox(width: 12),
                _statCard('Donors', _donors.toString()),
                const SizedBox(width: 12),
                _statCard('Recipients', _recipients.toString()),
              ],
            ),
            const SizedBox(height: 20),

            // Inbox + Details two-column layout
            _sectionCard(
              context,
              title: 'Admin Inbox',
              child: SizedBox(
                height: 420,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left column: stacked lists for Inbox and Recent registrations
                    Container(
                      width: 420,
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Inbox (tabs)
                          Expanded(
                            flex: 2,
                            child: Card(
                              elevation: 2,
                              child: Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: DefaultTabController(
                                  length: 3,
                                  child: Column(
                                    children: [
                                      TabBar(tabs: [Tab(text: 'Donor Requests'), Tab(text: 'Emergency'), Tab(text: 'Forgot')]),
                                      const SizedBox(height: 8),
                                      Expanded(
                                        child: ClipRRect(borderRadius: BorderRadius.circular(6), child: TabBarView(children: [
                                          _inboxDonorRequests(),
                                          _inboxEmergencyRequests(),
                                          _inboxForgotRequests(),
                                        ])),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Recent registrations (list)
                          Expanded(
                            flex: 1,
                            child: Card(
                              elevation: 2,
                              child: Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Recent registrations', style: TextStyle(fontWeight: FontWeight.w600)), IconButton(icon: Icon(Icons.refresh_outlined), onPressed: () => _loadStats())]),
                                  const SizedBox(height: 8),
                                  Expanded(child: _buildRecentList()),
                                ]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 12),

                    // Right: details panel
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), color: Theme.of(context).cardColor),
                        child: _buildDetailsPanel(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Keep recent list below for reference
            _sectionCard(
              context,
              title: 'Recent registrations',
              child: SizedBox(height: 300, child: _buildRecentList()),
            ),
          ],
        ),
      ),
    );
  }

  // --- Superadmin manager -----------------------------------------------
  void _openSuperadminManager() {
    showDialog(context: context, builder: (_) {
      return AlertDialog(
        title: Text('Manage Superadmins'),
        content: SizedBox(width: 600, height: 400, child: _superadminManagerBody()),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Close'))],
      );
    });
  }

  Widget _superadminManagerBody() {
    // Provide contacts manager + user list. Contacts are stored in demo prefs or in Firestore under 'meta/app_config'.
    if (FirebaseService.initialized) {
      // Firebase path
      return FutureBuilder<QuerySnapshot>(
        future: FirebaseFirestore.instance.collection('users').orderBy('createdAt', descending: true).get(),
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text('No users found'));
          return Column(
            children: [
              // Contacts manager (firebase)
              FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance.collection('meta').doc('app_config').get(),
                builder: (context, csnap) {
                  if (!csnap.hasData) return SizedBox.shrink();
                  final data = csnap.data!.data() as Map<String, dynamic>? ?? {};
                  final List contacts = data['superadmin_contacts'] ?? [];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Superadmin Contacts', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        for (int i = 0; i < contacts.length; i++) Chip(label: Text('${contacts[i]}'), onDeleted: () async { final newList = contacts.map((e) => e.toString()).toList(); newList.removeAt(i); await FirebaseFirestore.instance.collection('meta').doc('app_config').set({'superadmin_contacts': newList}, SetOptions(merge: true)); setState(() {}); }),
                        ActionChip(label: Text('Add'), onPressed: () => _editContactFirebase(null)),
                      ])
                    ]),
                  );
                },
              ),

              const SizedBox(height: 8),

              Expanded(
                child: ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => Divider(height: 1),
            itemBuilder: (context, i) {
              final d = docs[i];
              final Map<String, dynamic> u = d.data() as Map<String, dynamic>;
              final role = (u['role'] ?? '').toString();
              final isSuper = role == 'super_admin';
              return ListTile(
                title: Text(u['name'] ?? u['email'] ?? 'User'),
                subtitle: Text(u['email'] ?? ''),
                trailing: isSuper
                    ? ElevatedButton(onPressed: null, child: Text('Superadmin'))
                    : ElevatedButton(child: Text('Make super'), onPressed: () async { await _setSuperadminFirebase(d.id, true); setState(() {}); }),
              );
            },
                ),
              ),
            ],
          );
        },
      );
    }

    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('demo_users') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return Center(child: Text('No demo users'));
        return Column(
          children: [
            // Contacts manager (demo)
            FutureBuilder<List<String>>(
              future: SharedPreferences.getInstance().then((p) => p.getStringList('superadmin_contacts') ?? <String>[]),
              builder: (context, csnap) {
                if (!csnap.hasData) return SizedBox.shrink();
                final contacts = csnap.data!;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Superadmin Contacts', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      for (int i = 0; i < contacts.length; i++) Chip(label: Text(contacts[i]), onDeleted: () async { final prefs = await SharedPreferences.getInstance(); final newList = contacts.map((e) => e.toString()).toList(); newList.removeAt(i); await prefs.setStringList('superadmin_contacts', newList); setState(() {}); }),
                      ActionChip(label: Text('Add'), onPressed: () => _editContactDemo(null)),
                    ])
                  ]),
                );
              },
            ),

            const SizedBox(height: 8),

            Expanded(
              child: ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => Divider(height: 1),
                itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> u = jsonDecode(list[i]);
              final role = (u['role'] ?? '').toString();
              final isSuper = role == 'super_admin';
              return ListTile(
                title: Text(u['name'] ?? u['email'] ?? 'User'),
                subtitle: Text(u['email'] ?? ''),
                trailing: isSuper
                    ? ElevatedButton(onPressed: null, child: Text('Superadmin'))
                    : ElevatedButton(child: Text('Make super'), onPressed: () async { await _setSuperadminDemo(i, true); setState(() {}); }),
              );
            } catch (e) {
              return ListTile(title: Text('Invalid entry'));
            }
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // --- Contact editing helpers -----------------------------------------
  void _editContactDemo(int? index) async {
    final prefs = await SharedPreferences.getInstance();
    final contacts = prefs.getStringList('superadmin_contacts') ?? <String>[];
    final controller = TextEditingController(text: index != null && index >= 0 && index < contacts.length ? contacts[index] : '');
    final ok = await showDialog<bool>(context: context, builder: (_) {
      return AlertDialog(
        title: Text(index == null ? 'Add contact' : 'Edit contact'),
        content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Phone number')),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text('Save'))],
      );
    });
    if (ok != true) return;
    final t = controller.text.trim();
    final newList = List<String>.from(contacts);
    if (index == null) {
      newList.add(t);
    } else {
      newList[index] = t;
    }
    await prefs.setStringList('superadmin_contacts', newList);
    setState(() {});
  }

  void _editContactFirebase(String? indexStr) async {
    final docRef = FirebaseFirestore.instance.collection('meta').doc('app_config');
    final doc = await docRef.get();
    final data = doc.data() ?? {};
    final List contacts = data['superadmin_contacts'] ?? [];
    int? index = indexStr == null ? null : int.tryParse(indexStr);
    final controller = TextEditingController(text: index != null && index >= 0 && index < contacts.length ? contacts[index] : '');
    final ok = await showDialog<bool>(context: context, builder: (_) {
      return AlertDialog(
        title: Text(index == null ? 'Add contact' : 'Edit contact'),
        content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Phone number')),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text('Save'))],
      );
    });
    if (ok != true) return;
    final t = controller.text.trim();
    final newList = contacts.map((e) => e.toString()).toList();
    if (index == null) {
      newList.add(t);
    } else {
      newList[index] = t;
    }
    await docRef.set({'superadmin_contacts': newList}, SetOptions(merge: true));
    setState(() {});
  }

  Future<void> _setSuperadminFirebase(String uid, bool makeSuper) async {
    try {
      final docRef = FirebaseFirestore.instance.collection('users').doc(uid);
      await docRef.update({'role': makeSuper ? 'super_admin' : 'recipient'});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(makeSuper ? 'Granted super admin' : 'Revoked super admin')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _setSuperadminDemo(int index, bool makeSuper) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('demo_users') ?? <String>[];
    if (index < 0 || index >= list.length) return;
    try {
      final Map<String, dynamic> u = jsonDecode(list[index]);
      u['role'] = makeSuper ? 'super_admin' : 'recipient';
      list[index] = jsonEncode(u);
      await prefs.setStringList('demo_users', list);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(makeSuper ? 'Granted super admin (demo)' : 'Revoked super admin (demo)')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  // --- Inbox list builders ------------------------------------------------
  Widget _inboxDonorRequests() {
    if (FirebaseService.initialized) {
      return FutureBuilder<QuerySnapshot>(
        future: FirebaseFirestore.instance.collection('donor_requests').orderBy('requestedAt', descending: true).get(),
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text('No donor requests'));
          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => Divider(height: 1),
            itemBuilder: (context, i) {
              final d = docs[i];
              final Map<String, dynamic> rd = d.data() as Map<String, dynamic>;
              return ListTile(
                title: Text(rd['donorEmail'] ?? 'Unknown donor'),
                subtitle: Text('${rd['requesterEmail'] ?? ''} • ${rd['requesterPhone'] ?? ''}'),
                trailing: Text(rd['status'] ?? 'pending'),
                onTap: () {
                  setState(() {
                    _selectedItem = Map<String, dynamic>.from(rd);
                    _selectedType = 'donor_request';
                    _selectedId = d.id;
                  });
                },
              );
            },
          );
        },
      );
    }

    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('donor_requests') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return Center(child: Text('No donor requests (demo)'));
        return ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => Divider(height: 1),
          itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> r = jsonDecode(list[i]);
              return ListTile(
                title: Text(r['donorEmail'] ?? 'Unknown donor'),
                subtitle: Text('${r['requesterEmail'] ?? ''} • ${r['requesterPhone'] ?? ''}'),
                trailing: Text(r['status'] ?? 'pending'),
                onTap: () => setState(() { _selectedItem = Map<String, dynamic>.from(r); _selectedType = 'donor_request'; _selectedId = i.toString(); }),
              );
            } catch (e) {
              return ListTile(title: Text('Invalid request'));
            }
          },
        );
      },
    );
  }

  Widget _inboxEmergencyRequests() {
    if (FirebaseService.initialized) {
      return FutureBuilder<QuerySnapshot>(
        future: FirebaseFirestore.instance.collection('emergency_requests').orderBy('requestedAt', descending: true).get(),
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text('No emergency requests'));
          return ListView.separated(
            itemCount: docs.length,
            separatorBuilder: (_, __) => Divider(height: 1),
            itemBuilder: (context, i) {
              final d = docs[i];
              final Map<String, dynamic> rd = d.data() as Map<String, dynamic>;
              return ListTile(
                title: Text('${rd['bloodGroup'] ?? ''} • ${rd['urgency'] ?? ''}'),
                subtitle: Text('${rd['requesterPhone'] ?? ''} • ${rd['location'] ?? ''}'),
                trailing: Text(rd['status'] ?? 'new'),
                onTap: () => setState(() { _selectedItem = Map<String, dynamic>.from(rd); _selectedType = 'emergency'; _selectedId = d.id; }),
              );
            },
          );
        },
      );
    }

    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('emergency_requests') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return Center(child: Text('No emergency requests (demo)'));
        return ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => Divider(height: 1),
          itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> r = jsonDecode(list[i]);
              return ListTile(
                title: Text('${r['bloodGroup'] ?? ''} • ${r['urgency'] ?? ''}'),
                subtitle: Text('${r['requesterPhone'] ?? ''} • ${r['location'] ?? ''}'),
                trailing: Text(r['status'] ?? 'new'),
                onTap: () => setState(() { _selectedItem = Map<String, dynamic>.from(r); _selectedType = 'emergency'; _selectedId = i.toString(); }),
              );
            } catch (e) {
              return ListTile(title: Text('Invalid entry'));
            }
          },
        );
      },
    );
  }

  Widget _inboxForgotRequests() {
    if (FirebaseService.initialized) {
      return Center(child: Text('Forgot requests are server-managed'));
    }
    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('forgot_requests') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return Center(child: Text('No requests'));
        return ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => Divider(height: 1),
          itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> r = jsonDecode(list[i]);
              return ListTile(
                title: Text(r['email'] ?? 'Unknown'),
                subtitle: Text('${r['requestedAt'] ?? ''}'),
                trailing: Text(r['status'] ?? 'pending'),
                onTap: () => setState(() { _selectedItem = Map<String, dynamic>.from(r); _selectedType = 'forgot'; _selectedId = i.toString(); }),
              );
            } catch (e) { return ListTile(title: Text('Invalid')); }
          },
        );
      },
    );
  }

  // --- Details panel ------------------------------------------------------
  Widget _buildDetailsPanel() {
    if (_selectedItem == null) {
      return Center(child: Text('Select an item from the inbox to view details', style: TextStyle(color: Colors.grey[700])));
    }
    final item = _selectedItem!;
    final type = _selectedType ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(type.toUpperCase(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)), TextButton(onPressed: () { setState(() { _selectedItem = null; _selectedType = null; _selectedId = null; }); }, child: Text('Close'))]),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ...item.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [Text('${e.key}: ', style: TextStyle(fontWeight: FontWeight.w600)), Expanded(child: Text('${e.value}'))]))),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (type == 'donor_request') ElevatedButton(child: Text('Approve'), onPressed: () => _approveSelected()),
          const SizedBox(width: 8),
          if (type == 'emergency') ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: Text('Mark handled'), onPressed: () => _handleSelectedEmergency()),
        ])
      ],
    );
  }

  Future<void> _approveSelected() async {
    if (_selectedType != 'donor_request' || _selectedItem == null) return;
    if (FirebaseService.initialized) {
      try {
        await FirebaseFirestore.instance.collection('donor_requests').doc(_selectedId).update({'status': 'approved', 'handledBy': FirebaseAuth.instance.currentUser?.email ?? 'admin', 'handledAt': DateTime.now().toIso8601String(), 'sharedData': _selectedItem});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Approved')));
        // Award gamification for this donor in Firestore: try to find user uid by email or use provided uid
        try {
          final Map<String, dynamic> s = Map<String, dynamic>.from(_selectedItem!);
          final email = (s['email'] ?? s['userEmail'] ?? s['donorEmail'])?.toString();
          final uid = (s['userId'] ?? s['uid'])?.toString();
          if (uid != null && uid.isNotEmpty) {
            await GamificationService.awardDonationAchievementFirestore(uid, email ?? '');
          } else if (email != null && email.isNotEmpty) {
            // try to lookup user document by email
            final q = await FirebaseFirestore.instance.collection('users').where('email', isEqualTo: email).limit(1).get();
            if (q.docs.isNotEmpty) {
              final uidFound = q.docs.first.id;
              await GamificationService.awardDonationAchievementFirestore(uidFound, email);
            }
          }
        } catch (_) {}
      } catch (e) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e'))); }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('donor_requests') ?? <String>[];
      final idx = int.tryParse(_selectedId ?? '0') ?? 0;
      if (idx < 0 || idx >= list.length) return;
      final Map<String, dynamic> r = jsonDecode(list[idx]);
      r['status'] = 'approved';
      r['handledBy'] = prefs.getString('demo_current_email') ?? 'superadmin@bloodbridge.app';
      r['handledAt'] = DateTime.now().toIso8601String();
      r['sharedData'] = _selectedItem;
      list[idx] = jsonEncode(r);
      await prefs.setStringList('donor_requests', list);
      setState(() { _selectedItem = Map<String, dynamic>.from(r); });
      // Award gamification for demo donor
      try {
        final email = (r['email'] ?? r['userEmail'] ?? r['donorEmail'])?.toString() ?? prefs.getString('demo_current_email') ?? 'demo_user';
        await GamificationService.awardDonationAchievementDemo(email);
      } catch (_) {}
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Approved (demo)')));
    }
  }

  Future<void> _handleSelectedEmergency() async {
    if (_selectedType != 'emergency' || _selectedItem == null) return;
    if (FirebaseService.initialized) {
      try {
        await FirebaseFirestore.instance.collection('emergency_requests').doc(_selectedId).update({'status': 'handled', 'handledBy': FirebaseAuth.instance.currentUser?.email ?? 'admin', 'handledAt': DateTime.now().toIso8601String()});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Marked handled')));
      } catch (e) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e'))); }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('emergency_requests') ?? <String>[];
      final idx = int.tryParse(_selectedId ?? '0') ?? 0;
      if (idx < 0 || idx >= list.length) return;
      final Map<String, dynamic> r = jsonDecode(list[idx]);
      r['status'] = 'handled';
      r['handledBy'] = prefs.getString('demo_current_email') ?? 'superadmin@bloodbridge.app';
      r['handledAt'] = DateTime.now().toIso8601String();
      list[idx] = jsonEncode(r);
      await prefs.setStringList('emergency_requests', list);
      setState(() { _selectedItem = Map<String, dynamic>.from(r); });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Marked handled (demo)')));
    }
  }

  Widget _sectionCard(BuildContext context, {required String title, required Widget child}) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [Icon(Icons.folder_special_outlined, color: Theme.of(context).primaryColor), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))]),
                IconButton(
                  icon: const Icon(Icons.refresh_outlined),
                  tooltip: 'Refresh',
                  onPressed: () => _loadStats(),
                )
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(6), child: Container(color: Theme.of(context).cardColor, child: child)),
          ],
        ),
      ),
    );
  }

  // (Replaced by inbox variants: _inboxForgotRequests)

  // Forgot request handler moved to inbox flow (demo handled via details)

  // (Replaced by inbox variants: _inboxDonorRequests)

  // Donor request handling is now via inbox approveSelected / demo flow

  // Demo donor-request approve moved to approveSelected

  // (Replaced by inbox variants: _inboxEmergencyRequests)

  // Emergency handling is via _handleSelectedEmergency

  // Demo emergency handling moved to _handleSelectedEmergency

  Widget _buildRecentList() {
    if (FirebaseService.initialized) {
      return FutureBuilder<QuerySnapshot>(
        future: FirebaseFirestore.instance.collection('users').orderBy('createdAt', descending: true).get(),
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text('No registrations yet'));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i];
              final data = d.data() as Map<String, dynamic>;
              final approved = data['approved'] ?? false;
                  return ListTile(
                    title: Text(data['name'] ?? 'No name'),
                    subtitle: Text('${data['bloodGroup'] ?? ''} • ${data['role'] ?? ''}'),
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserProfileScreen(firebaseUid: d.id)));
                    },
                    trailing: ElevatedButton(
                      onPressed: approved ? null : () async {
                        await FirebaseFirestore.instance.collection('users').doc(d.id).update({'approved': true});
                        // Try to send SMS notification to the user (open SMS app with prefilled message)
                        try {
                          final data = d.data() as Map<String, dynamic>;
                          final phone = (data['contact'] ?? '').toString();
                          final name = (data['name'] ?? 'User').toString();
                          if (phone.isNotEmpty) {
                            final body = Uri.encodeComponent('Hello $name, your account/request has been approved on Blood Bridge.');
                            final uri = Uri.parse('sms:$phone?body=$body');
                            await launchUrl(uri);
                          }
                        } catch (e) {
                          // ignore SMS send failures
                        }
                        _loadStats();
                      },
                      child: Text(approved ? 'Approved' : 'Approve'),
                    ),
                  );
            },
          );
        },
      );
    }

    // Demo path: read demo_users list
    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('demo_users') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return Center(child: Text('No registrations (demo)'));
        return ListView.builder(
          itemCount: list.length,
          itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> u = jsonDecode(list[i]);
              final isDonor = (u['role'] ?? '') == 'donor';
              final approved = u['approved'] == true;
                  return ListTile(
                    leading: CircleAvatar(child: Text((i+1).toString())),
                    title: Text(u['name'] ?? 'No name'),
                    subtitle: Text('${u['bloodGroup'] ?? ''} • ${u['role'] ?? ''}'),
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserProfileScreen(demoData: u)));
                    },
                    trailing: isDonor ? ElevatedButton(
                      onPressed: approved ? null : () async {
                        // toggle approved in prefs
                        final prefs = await SharedPreferences.getInstance();
                        final list2 = prefs.getStringList('demo_users') ?? <String>[];
                        final Map<String, dynamic> uu = jsonDecode(list2[i]);
                        uu['approved'] = true;
                        list2[i] = jsonEncode(uu);
                        await prefs.setStringList('demo_users', list2);
                          // Simulate SMS for demo: save to sent_sms list and show snackbar
                          try {
                            final phone = (uu['contact'] ?? '').toString();
                            final name = (uu['name'] ?? 'User').toString();
                            if (phone.isNotEmpty) {
                              final msgs = prefs.getStringList('sent_sms') ?? <String>[];
                              final msg = {'to': phone, 'body': 'Hello $name, your account/request has been approved on Blood Bridge.', 'at': DateTime.now().toIso8601String()};
                              msgs.add(jsonEncode(msg));
                              await prefs.setStringList('sent_sms', msgs);
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Simulated SMS saved for $phone')));
                            }
                          } catch (_) {}
                        setState(() {});
                      },
                      child: Text(approved ? 'Approved' : 'Approve'),
                    ) : null,
                  );
            } catch (e) {
              return ListTile(title: Text('Invalid entry'));
            }
          },
        );
      },
    );
  }

  Widget _statCard(String title, String value) {
    return Expanded(
      child: Card(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              Text(title, style: TextStyle(fontSize: 14, color: Colors.grey[700])),
              SizedBox(height: 8),
              Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
