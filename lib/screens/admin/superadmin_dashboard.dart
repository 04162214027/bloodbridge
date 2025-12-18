import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SuperadminDashboard extends StatefulWidget {
  const SuperadminDashboard({super.key});

  @override
  State<SuperadminDashboard> createState() => _SuperadminDashboardState();
}

class _SuperadminDashboardState extends State<SuperadminDashboard> {
  int _selected = 0; // 0: Inbox,1: Contacts,2: Stats,3: Chatbot
  int _pendingCount = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _updatePendingCount();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _updatePendingCount());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _updatePendingCount() async {
    try {
      final c = await _countPendingRequests();
      if (mounted) setState(() => _pendingCount = c);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Superadmin Dashboard')),
      body: Row(
        children: [
          // Left navigation
          Container(
            width: 260,
            color: Theme.of(context).cardColor,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Superadmin', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Overview & tools', style: TextStyle(color: Colors.grey[600])),
                  ]),
                ),
                const Divider(height: 1),
                // Menu
                _navTile(Icons.inbox, 'Inbox', 0, _buildInboxBadge()),
                _navTile(Icons.contacts, 'Contacts', 1, null),
                _navTile(Icons.bar_chart, 'Stats', 2, null),
                _navTile(Icons.chat_bubble_outline, 'Chatbot', 3, null),
                const Spacer(),
                Padding(padding: const EdgeInsets.all(8.0), child: TextButton.icon(onPressed: () => Navigator.of(context).pop(), icon: Icon(Icons.close), label: Text('Close'))),
              ],
            ),
          ),

          // Right content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: _buildRightContent(),
            ),
          )
        ],
      ),
    );
  }

  Widget _navTile(IconData icon, String label, int idx, Widget? trailing) {
    final selected = _selected == idx;
    return ListTile(
      leading: Icon(icon, color: selected ? Theme.of(context).primaryColor : null),
      title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.normal)),
      trailing: trailing,
      selected: selected,
      onTap: () => setState(() { _selected = idx; }),
    );
  }

  Widget _buildInboxBadge() {
    if (_pendingCount <= 0) return const SizedBox.shrink();
    return CircleAvatar(radius: 12, backgroundColor: Colors.red, child: Text('$_pendingCount', style: TextStyle(color: Colors.white, fontSize: 12)));
  }

  Future<int> _countPendingRequests() async {
    if (FirebaseService.initialized) {
      final donorSnap = await FirebaseFirestore.instance.collection('donor_requests').where('status', isEqualTo: 'pending').get();
      final emergencySnap = await FirebaseFirestore.instance.collection('emergency_requests').where('status', isEqualTo: 'new').get();
      return donorSnap.docs.length + emergencySnap.docs.length;
    }
    final prefs = await SharedPreferences.getInstance();
    final donors = prefs.getStringList('donor_requests') ?? <String>[];
    final emergencies = prefs.getStringList('emergency_requests') ?? <String>[];
    int c = 0;
    for (final s in donors) {
      try { final Map<String, dynamic> r = jsonDecode(s); if ((r['status'] ?? '') == 'pending') c++; } catch (_) {}
    }
    for (final s in emergencies) {
      try { final Map<String, dynamic> r = jsonDecode(s); if ((r['status'] ?? '') == 'new') c++; } catch (_) {}
    }
    return c;
  }

  Widget _buildRightContent() {
    switch (_selected) {
      case 1:
        return const _ContactsView();
      case 2:
        return const _StatsView();
      case 3:
        return const _ChatbotView();
      case 0:
      default:
        return const _InboxView();
    }
  }
}

// --- Inbox view ---------------------------------------------------------
class _InboxView extends StatelessWidget {
  const _InboxView();

  Future<List<Map<String, dynamic>>> _loadCombined() async {
    if (FirebaseService.initialized) {
      final dr = await FirebaseFirestore.instance.collection('donor_requests').orderBy('requestedAt', descending: true).get();
      final er = await FirebaseFirestore.instance.collection('emergency_requests').orderBy('requestedAt', descending: true).get();
      final List<Map<String, dynamic>> items = [];
      for (final d in dr.docs) { final m = d.data(); m['_type']='donor'; m['_id']=d.id; items.add(m); }
      for (final d in er.docs) { final m = d.data(); m['_type']='emergency'; m['_id']=d.id; items.add(m); }
      items.sort((a,b) => (b['requestedAt'] ?? '').toString().compareTo((a['requestedAt'] ?? '').toString()));
      return items;
    }
    final prefs = await SharedPreferences.getInstance();
    final donors = prefs.getStringList('donor_requests') ?? <String>[];
    final emergencies = prefs.getStringList('emergency_requests') ?? <String>[];
    final List<Map<String,dynamic>> items = [];
    for (final s in donors) { try { final m = jsonDecode(s) as Map<String,dynamic>; m['_type']='donor'; items.add(m); } catch (_) {} }
    for (final s in emergencies) { try { final m = jsonDecode(s) as Map<String,dynamic>; m['_type']='emergency'; items.add(m); } catch (_) {} }
    items.sort((a,b) => (b['requestedAt'] ?? '').toString().compareTo((a['requestedAt'] ?? '').toString()));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String,dynamic>>>(
      future: _loadCombined(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final items = snap.data!;
        if (items.isEmpty) return const Center(child: Text('No active requests'));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Inbox', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_,__) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final it = items[i];
                  if (it['_type']=='donor') {
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(it['donorEmail'] ?? it['donorName'] ?? 'Donor'),
                      subtitle: Text('${it['requesterEmail'] ?? ''} • ${it['requesterPhone'] ?? ''}'),
                      trailing: Text(it['status'] ?? 'pending'),
                      onTap: () => showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Donor request'), content: Text(jsonEncode(it)), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))])),
                    );
                  } else {
                    return ListTile(
                      leading: const CircleAvatar(backgroundColor: Colors.red, child: Icon(Icons.local_hospital, color: Colors.white)),
                      title: Text('${it['bloodGroup'] ?? ''} • ${it['urgency'] ?? ''}'),
                      subtitle: Text('${it['requesterPhone'] ?? ''} • ${it['location'] ?? ''}'),
                      trailing: Text(it['status'] ?? 'new'),
                      onTap: () => showDialog(context: context, builder: (_) => AlertDialog(title: const Text('Emergency'), content: Text(jsonEncode(it)), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))])),
                    );
                  }
                },
              ),
            )
          ],
        );
      },
    );
  }
}

// --- Contacts view (reused) --------------------------------------------
class _ContactsView extends StatelessWidget {
  const _ContactsView();

  Future<List<String>> _loadContacts() async {
    if (FirebaseService.initialized) {
      final doc = await FirebaseFirestore.instance.collection('meta').doc('app_config').get();
      final data = doc.data() ?? {};
      final List contacts = data['superadmin_contacts'] ?? [];
      return contacts.map((e) => e.toString()).toList();
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('superadmin_contacts') ?? <String>[];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _loadContacts(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final contacts = snap.data!;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Superadmin Contacts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (contacts.isEmpty) const Center(child: Text('No contacts configured')),
          for (final c in contacts) ListTile(leading: const Icon(Icons.phone), title: Text(c), trailing: IconButton(icon: const Icon(Icons.copy), onPressed: () { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $c'))); })),
        ]);
      },
    );
  }
}

// --- Stats view (reused) -----------------------------------------------
class _StatsView extends StatelessWidget {
  const _StatsView();

  Future<Map<String, int>> _loadStats() async {
    if (FirebaseService.initialized) {
      final snap = await FirebaseFirestore.instance.collection('users').get();
      int donors = 0, recipients = 0;
      for (final d in snap.docs) {
        final r = d.data()['role'] ?? '';
        if (r == 'donor') {
          donors++;
        } else if (r == 'recipient') recipients++;
      }
      return {'total': snap.docs.length, 'donors': donors, 'recipients': recipients};
    }
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('demo_users') ?? <String>[];
    int donors = 0, recipients = 0;
    for (final s in list) {
      try {
        final Map<String, dynamic> u = jsonDecode(s);
        if ((u['role'] ?? '') == 'donor') {
          donors++;
        } else if ((u['role'] ?? '') == 'recipient') recipients++;
      } catch (_) {}
    }
    return {'total': list.length, 'donors': donors, 'recipients': recipients};
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
      future: _loadStats(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final stats = snap.data!;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Total users: ${stats['total']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Donors: ${stats['donors']}'),
          const SizedBox(height: 8),
          Text('Recipients: ${stats['recipients']}'),
        ]);
      },
    );
  }
}

// --- Chatbot view (simple) ---------------------------------------------
class _ChatbotView extends StatefulWidget {
  const _ChatbotView();

  @override
  State<_ChatbotView> createState() => _ChatbotViewState();
}

class _ChatbotViewState extends State<_ChatbotView> {
  final TextEditingController _ctl = TextEditingController();
  List<Map<String, dynamic>> _msgs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (FirebaseService.initialized) {
      final q = await FirebaseFirestore.instance.collection('chatbot_messages').orderBy('at', descending: false).get();
      _msgs = q.docs.map((d) => d.data()).toList();
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('chat_history') ?? <String>[];
      _msgs = list.map((s) { try { return jsonDecode(s) as Map<String,dynamic>; } catch (_) { return {'from':'bot','text':s,'at':DateTime.now().toIso8601String()}; } }).toList();
    }
    setState(() {});
  }

  Future<void> _send(String text) async {
    if (text.isEmpty) return;
    final msg = {'from':'admin','text':text,'at':DateTime.now().toIso8601String()};
    if (FirebaseService.initialized) {
      await FirebaseFirestore.instance.collection('chatbot_messages').add(msg);
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('chat_history') ?? <String>[];
      list.add(jsonEncode(msg));
      await prefs.setStringList('chat_history', list);
    }
    // simple auto-reply to guide users (demo)
    final reply = {'from':'bot','text':'Thanks — to learn about donating blood, open the donor guide or contact a superadmin.', 'at':DateTime.now().toIso8601String()};
    if (FirebaseService.initialized) {
      await FirebaseFirestore.instance.collection('chatbot_messages').add(reply);
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('chat_history') ?? <String>[];
      list.add(jsonEncode(reply));
      await prefs.setStringList('chat_history', list);
    }
    _ctl.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Chatbot', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Expanded(child: ListView.builder(itemCount: _msgs.length, itemBuilder: (context, i) {
        final m = _msgs[i];
        final who = (m['from'] ?? 'bot').toString();
        return ListTile(leading: CircleAvatar(child: Text(who.isNotEmpty?who[0].toUpperCase():'B')), title: Text(m['text'] ?? ''), subtitle: Text(m['at'] ?? ''));
      })),
      Row(children: [Expanded(child: TextField(controller: _ctl, decoration: const InputDecoration(hintText: 'Send message to chatbot'))), const SizedBox(width: 8), ElevatedButton(onPressed: () => _send(_ctl.text.trim()), child: const Text('Send'))])
    ]);
  }
}
