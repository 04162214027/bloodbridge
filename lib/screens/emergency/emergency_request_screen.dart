import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

class EmergencyRequestScreen extends StatefulWidget {
  final Map<String, dynamic>? initialData;
  const EmergencyRequestScreen({super.key, this.initialData});

  @override
  _EmergencyRequestScreenState createState() => _EmergencyRequestScreenState();
}

class _EmergencyRequestScreenState extends State<EmergencyRequestScreen> {
  String _blood = 'A+';
  String _urgency = 'High';
  final _qtyCtl = TextEditingController(text: '1');
  final _msgCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  String _location = '';
  bool _sending = false;

  final List<String> _bloodTypes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  final List<String> _urgencies = ['Low', 'Medium', 'High', 'Critical'];

  @override
  void dispose() {
    _qtyCtl.dispose();
    _msgCtl.dispose();
    _phoneCtl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final init = widget.initialData;
    if (init != null) {
      setState(() {
        _blood = (init['bloodGroup'] ?? _blood).toString();
        _urgency = (init['urgency'] ?? _urgency).toString();
        _qtyCtl.text = (init['quantity'] ?? _qtyCtl.text).toString();
        _msgCtl.text = (init['message'] ?? '').toString();
        _phoneCtl.text = (init['requesterPhone'] ?? '').toString();
        _location = (init['location'] ?? _location).toString();
      });
    }
  }

  Future<void> _useMyLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.best);
      setState(() => _location = '${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}');
    } catch (e) {
      setState(() => _location = '24.8607,67.0011');
    }
  }

  Future<void> _sendRequest() async {
    final qty = int.tryParse(_qtyCtl.text.trim()) ?? 1;
    final msg = _msgCtl.text.trim();
    final phone = _phoneCtl.text.trim();
    if (msg.isEmpty || phone.isEmpty || _location.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Fill message, contact phone and location')));
      return;
    }
    setState(() => _sending = true);
    final payload = {
      'bloodGroup': _blood,
      'urgency': _urgency,
      'quantity': qty,
      'message': msg,
      'requesterPhone': phone,
      'location': _location,
      'status': 'new',
      'requestedAt': DateTime.now().toIso8601String(),
    };

    if (FirebaseService.initialized) {
      try {
        await FirebaseFirestore.instance.collection('emergency_requests').add(payload);
        // try finding super_admin contact
        final snap = await FirebaseFirestore.instance.collection('users').where('role', isEqualTo: 'super_admin').limit(1).get();
        String adminPhone = '';
        if (snap.docs.isNotEmpty) {
          final adminData = snap.docs.first.data();
          adminPhone = (adminData['contact'] ?? '').toString();
        }
        if (adminPhone.isNotEmpty) {
          final body = Uri.encodeComponent('Emergency ($_urgency): $qty x $_blood. Message: $msg. Location: $_location');
          final uri = Uri.parse('sms:$adminPhone?body=$body');
          await launchUrl(uri);
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency request submitted')));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Submit failed: ${e.toString()}')));
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('emergency_requests') ?? <String>[];
      list.add(jsonEncode(payload));
      await prefs.setStringList('emergency_requests', list);
      // simulate notifying superadmin: find demo super admin
      final users = prefs.getStringList('demo_users') ?? <String>[];
      String adminPhone = '';
      for (final s in users) {
        try {
          final Map<String,dynamic> u = jsonDecode(s);
          if ((u['role'] ?? '') == 'super_admin') { adminPhone = (u['contact'] ?? '').toString(); break; }
        } catch (_) {}
      }
      final sms = {'to': adminPhone.isNotEmpty ? adminPhone : 'superadmin', 'body': 'Emergency ($_urgency): $qty x $_blood. ${msg.isNotEmpty ? msg : ''} Location: $_location', 'at': DateTime.now().toIso8601String()};
      final msgs = prefs.getStringList('sent_sms') ?? <String>[];
      msgs.add(jsonEncode(sms));
      await prefs.setStringList('sent_sms', msgs);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Emergency request saved (demo) and superadmin notified (simulated)')));
    }

    setState(() => _sending = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Emergency request')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView(
          child: Column(children: [
            DropdownButtonFormField<String>(value: _blood, items: _bloodTypes.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(), onChanged: (v) => setState(() => _blood = v ?? _blood), decoration: InputDecoration(labelText: 'Blood group')),
            SizedBox(height: 8),
            DropdownButtonFormField<String>(value: _urgency, items: _urgencies.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(), onChanged: (v) => setState(() => _urgency = v ?? _urgency), decoration: InputDecoration(labelText: 'Urgency')),
            SizedBox(height: 8),
            TextField(controller: _qtyCtl, decoration: InputDecoration(labelText: 'Quantity (units)'), keyboardType: TextInputType.number),
            SizedBox(height: 8),
            TextField(controller: _phoneCtl, decoration: InputDecoration(labelText: 'Your contact phone'), keyboardType: TextInputType.phone),
            SizedBox(height: 8),
            TextField(controller: _msgCtl, decoration: InputDecoration(labelText: 'Message / additional details'), maxLines: 3),
            SizedBox(height: 8),
            Row(children: [Expanded(child: TextField(readOnly: true, decoration: InputDecoration(labelText: 'Location (lat,lng)', hintText: _location), controller: TextEditingController(text: _location))), SizedBox(width: 8), ElevatedButton(onPressed: _useMyLocation, child: Text('Use my location'))]),
            SizedBox(height: 16),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _sending ? null : _sendRequest, child: Padding(padding: const EdgeInsets.symmetric(vertical: 12.0), child: Text(_sending ? 'Sending...' : 'Send emergency request')))),
          ]),
        ),
      ),
    );
  }
}
