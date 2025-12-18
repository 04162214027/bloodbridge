import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';


class DonorListScreen extends StatefulWidget {
  const DonorListScreen({super.key});

  @override
  _DonorListScreenState createState() => _DonorListScreenState();
}

class _DonorListScreenState extends State<DonorListScreen> {
  String? _currentEmail;
  String? _currentRole;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  Future<void> _loadCurrentUser() async {
    if (FirebaseService.initialized) {
      final u = FirebaseAuth.instance.currentUser;
      setState(() { _currentEmail = u?.email; });
      if (u != null) {
        try {
          final snap = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
          if (snap.exists) setState(() { _currentRole = snap.data()?['role']?.toString(); });
        } catch (_) {}
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _currentEmail = prefs.getString('demo_current_email');
        final users = prefs.getStringList('demo_users') ?? <String>[];
        try {
          final me = users.map((s) => jsonDecode(s) as Map<String, dynamic>).firstWhere((u) => (u['email'] ?? '') == (_currentEmail ?? ''), orElse: () => <String, dynamic>{});
          _currentRole = me['role']?.toString();
        } catch (_) { _currentRole = null; }
      });
    }
  }

  ImageProvider? _imageFromBase64(String? base64Str) {
    if (base64Str == null || base64Str.isEmpty) return null;
    try {
      final bytes = base64Decode(base64Str);
      return MemoryImage(Uint8List.fromList(bytes));
    } catch (_) { return null; }
  }

  Future<void> _openSms(String phone, String body) async {
    final uri = Uri.parse('sms:$phone?body=${Uri.encodeComponent(body)}');
    try {
      if (!await launchUrl(uri)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open SMS app')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error opening SMS: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Donors')),
      body: Padding(
        padding: const EdgeInsets.all(8.0),
        child: FirebaseService.initialized ? _buildFirebaseList() : _buildDemoList(),
      ),
    );
  }

  Widget _buildFirebaseList() {
    return FutureBuilder<QuerySnapshot>(
      future: FirebaseFirestore.instance.collection('users').get(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs.where((d) {
          final r = (d.data() as Map<String, dynamic>)['role']?.toString() ?? '';
          return r == 'donor' || r == 'recipient' || r == 'super_admin' || r == 'admin';
        }).toList();
        if (docs.isEmpty) return const Center(child: Text('No users yet'));
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, i) {
            final d = docs[i];
            final data = d.data() as Map<String, dynamic>;
            final role = (data['role'] ?? 'donor').toString();
            final approved = data['approved'] == true;

            Widget avatar() {
              final img = _imageFromBase64(data['photoData'] as String?);
              if (img != null) return CircleAvatar(backgroundImage: img, radius: 24);
              final n = (data['name'] ?? '') as String? ?? '';
              return CircleAvatar(radius: 24, child: Text(n.isNotEmpty ? n[0].toUpperCase() : '?'));
            }

            // Role badge
            Widget roleChip() => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: role == 'donor' ? Colors.red.shade100 : Colors.blue.shade50, borderRadius: BorderRadius.circular(12)),
                  child: Text(role[0].toUpperCase() + role.substring(1)),
                );

            // For donors show request/emergency controls (if current user is recipient). For recipients show simple info.
            if (role == 'donor') {
              final isRecipient = _currentRole == 'recipient';
              if (isRecipient) {
                return ListTile(
                  leading: avatar(),
                  title: Text(data['name'] ?? 'No name'),
                  subtitle: Row(children: [Expanded(child: Text('${data['bloodGroup'] ?? ''} • ${data['location'] ?? ''} • ${approved ? 'Approved' : 'Pending'}')), roleChip()]),
                  trailing: FutureBuilder<QuerySnapshot>(
                    future: FirebaseFirestore.instance.collection('donor_requests').where('donorId', isEqualTo: d.id).where('requesterEmail', isEqualTo: _currentEmail).get(),
                    builder: (context, rs) {
                      if (!rs.hasData) return ElevatedButton(onPressed: null, child: const Text('Request'));
                      final existing = rs.data!.docs;
                      if (existing.isNotEmpty) {
                        final reqDoc = existing.first;
                        final reqData = reqDoc.data() as Map<String, dynamic>;
                        final status = (reqData['status'] ?? 'pending').toString();
                        if (status == 'approved') {
                          return ElevatedButton(
                            child: const Text('View'),
                            onPressed: () {
                              final shared = reqData['sharedData'] as Map<String, dynamic>?;
                              showDialog(context: context, builder: (_) => AlertDialog(
                                title: const Text('Donor details'),
                                content: Text('Name: ${shared?['name'] ?? data['name']}\nBlood: ${shared?['bloodGroup'] ?? data['bloodGroup']}\nContact: ${shared?['contact'] ?? data['contact']}\nLocation: ${shared?['location'] ?? data['location']}'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK')),
                                ],
                              ));
                            },
                          );
                        }

                        if (status == 'pending') {
                          return Row(mainAxisSize: MainAxisSize.min, children: [
                            ElevatedButton(child: const Text('Cancel'), onPressed: () async {
                              try {
                                await FirebaseFirestore.instance.collection('donor_requests').doc(reqDoc.id).delete();
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request cancelled')));
                                setState(() {});
                              } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cancel failed: $e'))); }
                            }),
                            const SizedBox(width: 8),
                            ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('Emergency'), onPressed: () async {
                              // reuse existing emergency flow
                              final payload = {
                                'bloodGroup': data['bloodGroup'] ?? '',
                                'urgency': 'Critical',
                                'quantity': 1,
                                'message': 'Emergency reported by requester for donor ${data['name'] ?? ''}',
                                'requesterPhone': reqData['requesterPhone'] ?? '',
                                'location': data['location'] ?? '',
                                'status': 'new',
                                'requestedAt': DateTime.now().toIso8601String(),
                                'donorId': d.id,
                              };
                              try {
                                await FirebaseFirestore.instance.collection('emergency_requests').add(payload);
                                final snapAdmin = await FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'super_admin').limit(1).get();
                                String adminPhone = '';
                                if (snapAdmin.docs.isNotEmpty) {
                                  final adminData = snapAdmin.docs.first.data();
                                  adminPhone = (adminData['contact'] ?? '').toString();
                                }
                                if (adminPhone.isNotEmpty) {
                                  final body = 'Emergency (critical) for donor ${data['name'] ?? ''}. Contact: ${data['contact'] ?? ''}';
                                  await _openSms(adminPhone, body);
                                }
                                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Emergency reported to super admin')));
                              } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency failed: $e'))); }
                            })
                          ]);
                        }
                      }

                      // no existing request -> show Request + Emergency buttons
                      return Row(mainAxisSize: MainAxisSize.min, children: [
                        ElevatedButton(child: const Text('Request'), onPressed: () async {
                          final phoneCtl = TextEditingController();
                          final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
                            title: const Text('Request contact'),
                            content: TextField(controller: phoneCtl, decoration: const InputDecoration(labelText: 'Your phone number to receive approval SMS')),
                            actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send request'))],
                          ));
                          if (ok != true) return;
                          final phone = phoneCtl.text.trim();
                          try {
                            await FirebaseFirestore.instance.collection('donor_requests').add({'donorId': d.id, 'donorEmail': data['email'] ?? '', 'requesterEmail': _currentEmail ?? '', 'requesterPhone': phone, 'status': 'pending', 'requestedAt': DateTime.now().toIso8601String()});
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request sent to super admin')));
                          } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request failed: $e'))); }
                        }),
                        const SizedBox(width: 8),
                        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('Emergency'), onPressed: () async {
                          final phoneCtl = TextEditingController();
                          final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(title: const Text('Report Emergency'), content: TextField(controller: phoneCtl, decoration: const InputDecoration(labelText: 'Your phone number (optional)')), actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send emergency'))]));
                          if (ok != true) return;
                          final phone = phoneCtl.text.trim();
                          final payload = {'bloodGroup': data['bloodGroup'] ?? '', 'urgency': 'Critical', 'quantity': 1, 'message': 'Emergency reported by requester for donor ${data['name'] ?? ''}', 'requesterPhone': phone, 'location': data['location'] ?? '', 'status': 'new', 'requestedAt': DateTime.now().toIso8601String(), 'donorId': d.id};
                          try {
                            await FirebaseFirestore.instance.collection('emergency_requests').add(payload);
                            final snapAdmin = await FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'super_admin').limit(1).get();
                            String adminPhone = '';
                            if (snapAdmin.docs.isNotEmpty) {
                              final adminData = snapAdmin.docs.first.data();
                              adminPhone = (adminData['contact'] ?? '').toString();
                            }
                            if (adminPhone.isNotEmpty) {
                              final body = 'Emergency (critical) for donor ${data['name'] ?? ''}. Contact: ${data['contact'] ?? ''}';
                              await _openSms(adminPhone, body);
                            }
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Emergency reported to super admin')));
                          } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency failed: $e'))); }
                        })
                      ]);
                    },
                  ),
                );
              }

              // if current user is not recipient, show basic donor entry
              final showContact = approved || (_currentRole == 'admin');
              return ListTile(
                leading: avatar(),
                title: Text(data['name'] ?? 'No name'),
                subtitle: Row(children: [Expanded(child: Text('${data['bloodGroup'] ?? ''} • ${data['location'] ?? ''} • ${approved ? 'Approved' : 'Pending'}')), roleChip()]),
                trailing: ElevatedButton(onPressed: showContact ? () { showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Contact'), content: Text(data['contact'] ?? 'No contact'), actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))])); } : null, child: Text(showContact ? 'Contact' : 'Pending')),
              );
            }

            // role is recipient or other: show compact list item
            return ListTile(
              leading: avatar(),
              title: Text(data['name'] ?? 'No name'),
              subtitle: Row(children: [Expanded(child: Text('${data['designation'] ?? ''} • ${data['location'] ?? ''}')), roleChip()]),
            );
          },
        );
      },
    );
  }

  Widget _buildDemoList() {
    return FutureBuilder<List<String>>(
      future: SharedPreferences.getInstance().then((p) => p.getStringList('demo_users') ?? <String>[]),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return const Center(child: Text('No donors (demo)'));
        final currRole = _currentRole;
        return ListView.builder(
          itemCount: list.length,
          itemBuilder: (context, i) {
            try {
              final Map<String, dynamic> u = jsonDecode(list[i]);
              final role = (u['role'] ?? 'donor').toString();
              final approved = u['approved'] == true;
              final isRecipient = currRole == 'recipient';

              Widget avatarDemo() {
                final img = _imageFromBase64(u['photoData'] as String?);
                if (img != null) return CircleAvatar(backgroundImage: img, radius: 24);
                final n = (u['name'] ?? '') as String? ?? '';
                return CircleAvatar(radius: 24, child: Text(n.isNotEmpty ? n[0].toUpperCase() : '?'));
              }

              Widget roleChipDemo() => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: role == 'donor' ? Colors.red.shade100 : Colors.blue.shade50, borderRadius: BorderRadius.circular(12)), child: Text(role[0].toUpperCase() + role.substring(1)));

              if (role == 'donor' && isRecipient) {
                return FutureBuilder<List<String>>(
                  future: SharedPreferences.getInstance().then((p) => p.getStringList('donor_requests') ?? <String>[]),
                  builder: (context, snapReq) {
                    final reqs = snapReq.data ?? [];
                    final myReq = reqs.map((s) => jsonDecode(s) as Map<String, dynamic>).firstWhere((r) => (r['donorEmail'] ?? '') == (u['email'] ?? '') && (r['requesterEmail'] ?? '') == (_currentEmail ?? ''), orElse: () => <String, dynamic>{});
                    final hasApproved = myReq.isNotEmpty && (myReq['status'] ?? '') == 'approved';
                    final isPending = myReq.isNotEmpty && (myReq['status'] ?? '') == 'pending';
                    if (hasApproved) {
                      final shared = myReq['sharedData'] as Map<String, dynamic>?;
                      return ListTile(
                        leading: avatarDemo(),
                        title: Text(u['name'] ?? 'No name'),
                        subtitle: Row(children: [Expanded(child: Text('${u['bloodGroup'] ?? ''} • ${u['location'] ?? ''} • ${approved ? 'Approved' : 'Pending'}')), roleChipDemo()]),
                        trailing: ElevatedButton(child: const Text('View'), onPressed: () {
                          showDialog(context: context, builder: (_) => AlertDialog(
                            title: const Text('Donor details'),
                            content: Text('Name: ${shared?['name'] ?? u['name']}\nBlood: ${shared?['bloodGroup'] ?? u['bloodGroup']}\nContact: ${shared?['contact'] ?? u['contact']}\nLocation: ${shared?['location'] ?? u['location']}'),
                            actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
                          ));
                        }),
                      );
                    }

                    if (isPending) {
                      // show cancel + emergency buttons in demo
                      return Row(mainAxisSize: MainAxisSize.min, children: [ElevatedButton(child: const Text('Cancel'), onPressed: () async {
                        try {
                          final prefs = await SharedPreferences.getInstance();
                          final list2 = prefs.getStringList('donor_requests') ?? <String>[];
                          final updated = list2.where((s) {
                            try { final Map<String, dynamic> rr = jsonDecode(s); return (rr['id'] ?? '') != (myReq['id'] ?? ''); } catch (_) { return true; }
                          }).toList();
                          await prefs.setStringList('donor_requests', updated);
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request cancelled (demo)')));
                          setState(() {});
                        } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cancel failed: $e'))); }
                      }), const SizedBox(width: 8), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('Emergency'), onPressed: () async {
                        try {
                          final prefs = await SharedPreferences.getInstance();
                          final emList = prefs.getStringList('emergency_requests') ?? <String>[];
                          final payload = {'id': DateTime.now().millisecondsSinceEpoch.toString(), 'bloodGroup': u['bloodGroup'] ?? '', 'urgency': 'Critical', 'quantity': 1, 'message': 'Emergency reported by requester for donor ${u['name'] ?? ''}', 'requesterPhone': myReq['requesterPhone'] ?? '', 'location': u['location'] ?? '', 'status': 'new', 'requestedAt': DateTime.now().toIso8601String(), 'donorEmail': u['email'] ?? ''};
                          emList.add(jsonEncode(payload));
                          await prefs.setStringList('emergency_requests', emList);
                          final users = prefs.getStringList('demo_users') ?? <String>[]; String adminPhone = '';
                          for (final s in users) { try { final Map<String, dynamic> uu = jsonDecode(s); if ((uu['role'] ?? '') == 'super_admin') { adminPhone = (uu['contact'] ?? '').toString(); break; } } catch (_) {} }
                          final msgs = prefs.getStringList('sent_sms') ?? <String>[]; final sms = {'to': adminPhone.isNotEmpty ? adminPhone : 'superadmin', 'body': 'Emergency (critical): 1 x ${u['bloodGroup'] ?? ''}. Location: ${u['location'] ?? ''}', 'at': DateTime.now().toIso8601String()}; msgs.add(jsonEncode(sms)); await prefs.setStringList('sent_sms', msgs);
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Emergency saved (demo) and superadmin notified (simulated)')));
                          setState(() {});
                        } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency failed: $e'))); }
                      })]);
                    }

                    // no existing request -> show Request + Emergency buttons (demo)
                    return ListTile(
                      leading: avatarDemo(),
                      title: Text(u['name'] ?? 'No name'),
                      subtitle: Text('${u['bloodGroup'] ?? ''} • ${u['location'] ?? ''} • ${approved ? 'Approved' : 'Pending'}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(child: const Text('Request'), onPressed: () async {
                            final phoneCtl = TextEditingController();
                            final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
                              title: const Text('Request contact'),
                              content: TextField(controller: phoneCtl, decoration: const InputDecoration(labelText: 'Your phone number to receive approval SMS')),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
                                TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send request')),
                              ],
                            ));
                            if (ok != true) return;
                            final phone = phoneCtl.text.trim();
                            final prefs = await SharedPreferences.getInstance();
                            final reqs2 = prefs.getStringList('donor_requests') ?? <String>[];
                            final req = {
                              'id': DateTime.now().millisecondsSinceEpoch.toString(),
                              'donorEmail': u['email'] ?? '',
                              'requesterEmail': _currentEmail ?? '',
                              'requesterPhone': phone,
                              'status': 'pending',
                              'requestedAt': DateTime.now().toIso8601String(),
                            };
                            reqs2.add(jsonEncode(req));
                            await prefs.setStringList('donor_requests', reqs2);
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request sent to super admin')));
                            setState(() {});
                          }),
                          const SizedBox(width: 8),
                          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('Emergency'), onPressed: () async {
                            try {
                              final prefs = await SharedPreferences.getInstance();
                              final phoneCtl = TextEditingController();
                              final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
                                title: const Text('Report Emergency'),
                                content: TextField(controller: phoneCtl, decoration: const InputDecoration(labelText: 'Your phone number (optional)')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
                                  TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send emergency')),
                                ],
                              ));
                              if (ok != true) return;
                              final phone = phoneCtl.text.trim();
                              final emList = prefs.getStringList('emergency_requests') ?? <String>[];
                              final payload = {
                                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                                'bloodGroup': u['bloodGroup'] ?? '',
                                'urgency': 'Critical',
                                'quantity': 1,
                                'message': 'Emergency reported by requester for donor ${u['name'] ?? ''}',
                                'requesterPhone': phone,
                                'location': u['location'] ?? '',
                                'status': 'new',
                                'requestedAt': DateTime.now().toIso8601String(),
                                'donorEmail': u['email'] ?? '',
                              };
                              emList.add(jsonEncode(payload));
                              await prefs.setStringList('emergency_requests', emList);
                              // simulate notifying superadmin
                              final users = prefs.getStringList('demo_users') ?? <String>[];
                              String adminPhone = '';
                              for (final s in users) {
                                try {
                                  final Map<String, dynamic> uu = jsonDecode(s);
                                  if ((uu['role'] ?? '') == 'super_admin') { adminPhone = (uu['contact'] ?? '').toString(); break; }
                                } catch (_) {}
                              }
                              final msgs = prefs.getStringList('sent_sms') ?? <String>[];
                              final sms = {'to': adminPhone.isNotEmpty ? adminPhone : 'superadmin', 'body': 'Emergency (critical): 1 x ${u['bloodGroup'] ?? ''}. Location: ${u['location'] ?? ''}', 'at': DateTime.now().toIso8601String()};
                              msgs.add(jsonEncode(sms));
                              await prefs.setStringList('sent_sms', msgs);
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Emergency saved (demo) and superadmin notified (simulated)')));
                              setState(() {});
                            } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency failed: $e'))); }
                          }),
                        ],
                      ),
                    );
                  },
                );
              }

              final showContact = approved || (currRole == 'admin');
              return ListTile(
                leading: avatarDemo(),
                title: Text(u['name'] ?? 'No name'),
                subtitle: Text('${u['bloodGroup'] ?? ''} • ${approved ? 'Approved' : 'Pending'}'),
                trailing: ElevatedButton(
                  onPressed: showContact ? () {
                    showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Contact'), content: Text(u['contact'] ?? 'No contact'), actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))]));
                  } : null,
                  child: Text(showContact ? 'Contact' : 'Pending'),
                ),
              );
            } catch (e) {
              return const ListTile(title: Text('Invalid entry'));
            }
          },
        );
      },
    );
  }
}
