import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/animated_blood_bg.dart';
import '../../theme.dart';
import '../../services/firebase_service.dart';
import 'register_screen.dart';
import '../home/home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtl = TextEditingController();
  final _passCtl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    // Ensure demo super-admin exists and if demo session is active, auto-navigate to Home
    if (!FirebaseService.initialized) {
      _ensureDemoSuperAdmin().then((_) {
        SharedPreferences.getInstance().then((prefs) {
          final logged = prefs.getBool('demo_logged_in') ?? false;
          if (logged) {
            Future.microtask(() => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => HomeScreen())));
          }
        });
      });
    }
  }

  Future<void> _ensureDemoSuperAdmin() async {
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
    // ensure recovery contact exists
    final recovery = prefs.getString('recovery_admin_email') ?? '';
    if (recovery.isEmpty) {
      await prefs.setString('recovery_admin_email', 'burhanmalik672@gmail.com');
    }
  }

  @override
  void dispose() {
    _emailCtl.dispose();
    _passCtl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailCtl.text.trim();
    final pass = _passCtl.text;

    setState(() => _isLoading = true);
    try {
      if (FirebaseService.initialized) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Signed in')));
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => HomeScreen()));
      } else {
        final prefs = await SharedPreferences.getInstance();
        final list = prefs.getStringList('demo_users') ?? <String>[];
        if (list.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No demo users found. Please register.')));
          return;
        }
        Map<String, dynamic>? found;
        for (final s in list) {
          final Map<String, dynamic> u = jsonDecode(s);
          if ((u['email'] ?? '') == email && (u['password'] ?? '') == pass) {
            found = u;
            break;
          }
        }
        if (found != null) {
          await prefs.setBool('demo_logged_in', true);
          await prefs.setString('demo_current_email', email);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Signed in (demo)')));
          Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => HomeScreen()));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Wrong credentials')));
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign in failed: ${e.toString()}')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _forgotPassword() async {
    final email = _emailCtl.text.trim();
    if (email.isEmpty) {
      // ask for email if not filled
      final eCtl = TextEditingController();
      final ok = await showDialog<bool>(context: context, builder: (_) {
        return AlertDialog(
          title: Text('Forgot password'),
          content: TextField(controller: eCtl, decoration: InputDecoration(labelText: 'Enter your email')),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text('Next'))],
        );
      });
      if (ok != true) return;
      _emailCtl.text = eCtl.text.trim();
    }
    final usedEmail = _emailCtl.text.trim();
    if (usedEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Email is required')));
      return;
    }

    if (FirebaseService.initialized) {
      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: usedEmail);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Password reset email sent')));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Reset failed: ${e.toString()}')));
      }
      return;
    }

    // Demo flow: give user choice to self-reset password or request admin help to change email/password
    final choice = await showDialog<String>(context: context, builder: (_) {
      return SimpleDialog(
        title: Text('Forgot password'),
        children: [
          SimpleDialogOption(child: Text('Reset password myself (demo)'), onPressed: () => Navigator.of(context).pop('self')),
          SimpleDialogOption(child: Text('Request admin help (change email/password)'), onPressed: () => Navigator.of(context).pop('admin')),
          SimpleDialogOption(child: Text('Cancel'), onPressed: () => Navigator.of(context).pop('cancel')),
        ],
      );
    });
    if (choice == null || choice == 'cancel') return;

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('demo_users') ?? <String>[];
    int foundIndex = -1;
    Map<String, dynamic>? found;
    for (int i = 0; i < list.length; i++) {
      try {
        final Map<String, dynamic> u = jsonDecode(list[i]);
        if ((u['email'] ?? '') == usedEmail) {
          foundIndex = i;
          found = u;
          break;
        }
      } catch (_) {}
    }
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No demo account with that email')));
      return;
    }

    if (choice == 'self') {
      final pwCtl = TextEditingController();
      final pwCtl2 = TextEditingController();
      final changed = await showDialog<bool>(context: context, builder: (_) {
        return AlertDialog(
          title: Text('Set new demo password'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: pwCtl, decoration: InputDecoration(labelText: 'New password'), obscureText: true),
            TextField(controller: pwCtl2, decoration: InputDecoration(labelText: 'Confirm'), obscureText: true),
          ]),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancel')), TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text('Save'))],
        );
      });
      if (changed != true) return;
      final newPw = pwCtl.text;
      final newPw2 = pwCtl2.text;
      if (newPw.isEmpty || newPw != newPw2) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Passwords do not match or empty')));
        return;
      }
      try {
        found['password'] = newPw;
        list[foundIndex] = jsonEncode(found);
        await prefs.setStringList('demo_users', list);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Demo password updated — you can now login')));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update demo password')));
      }
      return;
    }

    // choice == 'admin' -> create a forgot request so super admin can handle email/password change
    final reqs = prefs.getStringList('forgot_requests') ?? <String>[];
    final recovery = prefs.getString('recovery_admin_email') ?? 'burhanmalik672@gmail.com';
    final req = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'email': usedEmail,
      'requestedAt': DateTime.now().toIso8601String(),
      'status': 'pending',
      'handledBy': null,
      'note': 'Requested admin help via app',
    };
    reqs.add(jsonEncode(req));
    await prefs.setStringList('forgot_requests', reqs);
    // In a real app we'd send an email to recovery contact; here we store the request and admin will see it in Admin Dashboard
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request submitted — super admin will handle (recovery: $recovery)')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // static gradient background underneath the animated blood cells
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [AppTheme.bgDeep, Color(0xFFFFEBEE)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              ),
            ),
          ),
          // animated blood cells on top so their colors/effects remain visible
          Positioned.fill(child: AnimatedBloodBackground(cellCount: 9)),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 520),
                child: Card(
                  color: Colors.white.withOpacity(0.95),
                  elevation: 12,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 22.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundColor: Theme.of(context).primaryColor,
                          child: Icon(Icons.bloodtype, size: 36, color: Colors.white),
                        ),
                        SizedBox(height: 12),
                        Text('Welcome back', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text('Serve Humanity!', style: TextStyle(color: Colors.grey[700])),
                        SizedBox(height: 18),
                        Form(
                          key: _formKey,
                          child: Column(children: [
                            TextFormField(
                              controller: _emailCtl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(prefixIcon: Icon(Icons.email), labelText: 'Email', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) return 'Email required';
                                if (!v.contains('@')) return 'Enter a valid email';
                                return null;
                              },
                            ),
                            SizedBox(height: 12),
                            TextFormField(
                              controller: _passCtl,
                              obscureText: !_showPassword,
                              decoration: InputDecoration(
                                prefixIcon: Icon(Icons.lock),
                                labelText: 'Password',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                suffixIcon: IconButton(icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _showPassword = !_showPassword)),
                              ),
                              validator: (v) {
                                if (v == null || v.isEmpty) return 'Password required';
                                if (v.length < 4) return 'Password too short';
                                return null;
                              },
                            ),
                            SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton(
                                  onPressed: _isLoading ? null : _login,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.actionRed,
                                    foregroundColor: Colors.black,
                                    elevation: 6,
                                    shadowColor: Colors.black45,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  child: _isLoading ? CircularProgressIndicator(color: Colors.white) : Text('Sign in', style: TextStyle(fontSize: 16, color: Colors.black)),
                                ),
                            ),
                            SizedBox(height: 10),
                            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                              TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RegisterScreen())), child: Text('Create an account', style: TextStyle(color: Colors.black))),
                              TextButton(onPressed: _forgotPassword, child: Text('Forgot password?', style: TextStyle(color: Colors.black))),
                            ]),
                            SizedBox(height: 6),
                            Row(children: [Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: 8.0), child: Text('OR', style: TextStyle(color: Colors.grey))), Expanded(child: Divider())]),
                            SizedBox(height: 10),
                            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              OutlinedButton.icon(onPressed: null, icon: Icon(Icons.g_mobiledata), label: Text('Google'), style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)))),
                              SizedBox(width: 10),
                              OutlinedButton.icon(onPressed: null, icon: Icon(Icons.apple), label: Text('Apple'), style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)))),
                            ])
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
