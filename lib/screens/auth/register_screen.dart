import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/firebase_service.dart';
import '../../widgets/animated_blood_bg.dart';
import '../../widgets/app_card.dart';
import '../../widgets/location_picker_map.dart';
import '../../theme.dart';
// home_screen not needed here because we now redirect to LoginScreen after register
// profile screen not needed directly here (navigating to HomeScreen after register)
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  _RegisterScreenState createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  final _passCtl = TextEditingController();
  final _contactCtl = TextEditingController();
  final _designationCtl = TextEditingController();
  String _bloodGroup = 'A+';
  String _role = 'donor'; // 'donor' or 'recipient'
  final _locationCtl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  Uint8List? _pickedBytes;

  final List<String> _bloodTypes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

  @override
  void dispose() {
    _nameCtl.dispose();
    _emailCtl.dispose();
    _passCtl.dispose();
    _contactCtl.dispose();
    _designationCtl.dispose();
  _locationCtl.dispose();
    super.dispose();
  }

  void _register() {
    final name = _nameCtl.text.trim();
    final designation = _designationCtl.text.trim();
    final email = _emailCtl.text.trim();
    final pass = _passCtl.text;
    final contact = _contactCtl.text.trim();
    final blood = _bloodGroup;
    final loc = _locationCtl.text.trim();
  // availability and medical history removed per request

    // Validate all required fields
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Name is required'), backgroundColor: Colors.red));
      return;
    }
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Email is required'), backgroundColor: Colors.red));
      return;
    }
    if (pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Password is required'), backgroundColor: Colors.red));
      return;
    }
    if (contact.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Contact is required'), backgroundColor: Colors.red));
      return;
    }
    if (blood.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Blood Group is required'), backgroundColor: Colors.red));
      return;
    }
    if (loc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Please fill all required fields: Location is required'), backgroundColor: Colors.red));
      return;
    }

    showDialog(context: context, barrierDismissible: false, builder: (_) => Center(child: CircularProgressIndicator()));

  // prepare photo data (base64) if uploaded — only include when provided
  final String? photoData = (_pickedBytes != null) ? base64Encode(_pickedBytes!) : null;

    // If Firebase is available use it, otherwise save demo user locally so the UI demo works.
    print('🔍 Firebase initialized: ${FirebaseService.initialized}');
    if (FirebaseService.initialized) {
      print('📝 Creating Firebase account for: $email');
      FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass).then((cred) async {
        // Save profile to Firestore (build map conditionally)
        final data = {
          'name': name,
          'email': email,
          'contact': contact,
          'bloodGroup': blood,
          'role': _role,
          'designation': designation,
          'location': loc,
          'approved': (_role == 'donor') ? false : true,
          'createdAt': FieldValue.serverTimestamp(),
        };
        if (photoData != null) data['photoData'] = photoData;
        
        try {
          await FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set(data);
          print('✅ User profile saved to Firestore: ${cred.user!.uid}');
        } catch (e) {
          print('❌ Profile save failed: $e');
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Account created but profile save failed: $e'),
              backgroundColor: Colors.orange,
              duration: Duration(seconds: 5),
            ),
          );
          return;
        }

        // Sign out so user will need to login to see their profile
        await FirebaseAuth.instance.signOut();

        Navigator.of(context).pop();
        // Show a top banner informing the user the account was created, then navigate to Login
        ScaffoldMessenger.of(context).clearMaterialBanners();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Account created successfully! Please login to continue.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            leading: Icon(Icons.check_circle, color: Colors.green),
            content: Text('Account created successfully. Please login.'),
            backgroundColor: Colors.lightGreen[50],
            actions: [
              TextButton(
                onPressed: () => ScaffoldMessenger.of(context).clearMaterialBanners(),
                child: Text('Dismiss'),
              ),
            ],
          ),
        );
        Future.delayed(Duration(seconds: 3), () {
          ScaffoldMessenger.of(context).clearMaterialBanners();
          Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LoginScreen()));
        });
      }).catchError((e) {
        Navigator.of(context).pop();
        print('❌ Firebase Auth Error: $e');
        String errorMessage = 'Sign up failed: ';
        if (e.toString().contains('email-already-in-use')) {
          errorMessage = 'This email is already registered. Please login instead.';
        } else if (e.toString().contains('weak-password')) {
          errorMessage = 'Password is too weak. Please use at least 6 characters.';
        } else if (e.toString().contains('invalid-email')) {
          errorMessage = 'Invalid email format.';
        } else {
          errorMessage += e.toString();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 5),
          ),
        );
      });
    } else {
      // Demo local save (including password for local login demo only)
      SharedPreferences.getInstance().then((prefs) async {
        final demo = {
          'id': DateTime.now().millisecondsSinceEpoch.toString(),
          'name': name,
          'email': email,
          'password': pass,
          'contact': contact,
          'bloodGroup': blood,
          'role': _role,
          'designation': designation,
          'location': loc,
          // only include photoData when provided
          if (photoData != null) 'photoData': photoData,
          'createdAt': DateTime.now().toIso8601String(),
          // donors require admin approval before recipients can access contact
          'approved': (_role == 'donor') ? false : true,
        };

        // Append to demo_users list (keeps registration sequence)
        final list = prefs.getStringList('demo_users') ?? <String>[];
        list.add(jsonEncode(demo));
        await prefs.setStringList('demo_users', list);

        // Do NOT auto-login in demo mode. Ask user to login to view their profile.
        Navigator.of(context).pop();
        // Show top banner in demo flow as well
        ScaffoldMessenger.of(context).clearMaterialBanners();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Account created successfully! Please login to continue.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
        ScaffoldMessenger.of(context).showMaterialBanner(
          MaterialBanner(
            leading: Icon(Icons.check_circle, color: Colors.green),
            content: Text('Account created (demo). Please login.'),
            backgroundColor: Colors.lightGreen[50],
            actions: [
              TextButton(
                onPressed: () => ScaffoldMessenger.of(context).clearMaterialBanners(),
                child: Text('Dismiss'),
              ),
            ],
          ),
        );
        Future.delayed(Duration(seconds: 2), () {
          ScaffoldMessenger.of(context).clearMaterialBanners();
          Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LoginScreen()));
        });
      });
    }
  }

  Future<void> _useMyLocation() async {
    try {
      // Open map picker dialog
      final selectedAddress = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (context) => LocationPickerMap(),
        ),
      );
      
      if (selectedAddress != null && selectedAddress.isNotEmpty) {
        setState(() {
          _locationCtl.text = selectedAddress;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Location selected: $selectedAddress'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not select location: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _pickImage() async {
    try {
      final xfile = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
      if (xfile == null) return;
      
      // Show loading indicator
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => Center(child: CircularProgressIndicator()),
      );
      
      final bytes = await xfile.readAsBytes();
      
      // Validate if image contains a human face
      final isValid = await _validateHumanPhoto(xfile.path);
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog
      
      if (!isValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Invalid photo! Please upload a clear photo of a human face (male or female). No animals, objects, or other images are allowed.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
      
      setState(() {
        _pickedBytes = bytes;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Human face detected successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog if open
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Image pick failed: ${e.toString()}')));
      }
    }
  }

  Future<bool> _validateHumanPhoto(String imagePath) async {
    try {
      // Create InputImage from file path
      final inputImage = InputImage.fromFilePath(imagePath);
      
      // Initialize face detector with high accuracy mode
      final options = FaceDetectorOptions(
        enableClassification: true,
        enableTracking: false,
        minFaceSize: 0.15, // Minimum face size (15% of image)
        performanceMode: FaceDetectorMode.accurate,
      );
      final faceDetector = FaceDetector(options: options);
      
      // Detect faces
      final List<Face> faces = await faceDetector.processImage(inputImage);
      
      // Close the detector
      await faceDetector.close();
      
      // Validation: At least one face must be detected
      if (faces.isEmpty) {
        return false; // No human face detected
      }
      
      // Optional: Check if the detected face has good quality
      // You can add more checks here like:
      // - Face confidence score
      // - Face size relative to image
      // - Multiple faces (might want to reject or allow)
      
      return true; // Human face detected!
      
    } catch (e) {
      print('Face detection error: $e');
      // On error, reject the image for safety
      return false;
    }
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
          Positioned.fill(child: AnimatedBloodBackground(cellCount: 10)),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 720),
                    child: AppCard(
                      color: Color(0xFFFFE4E8).withOpacity(0.90),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      // Firebase Status Indicator (for debugging)
                      Container(
                        padding: EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: FirebaseService.initialized ? Colors.green[100] : Colors.orange[100],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FirebaseService.initialized ? Icons.check_circle : Icons.warning,
                              color: FirebaseService.initialized ? Colors.green : Colors.orange,
                              size: 16,
                            ),
                            SizedBox(width: 8),
                            Text(
                              FirebaseService.initialized ? 'Firebase Connected' : 'Firebase Not Initialized',
                              style: TextStyle(
                                color: FirebaseService.initialized ? Colors.green[900] : Colors.orange[900],
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 16),
                      // Photo upload & preview
                      Text('Profile Photo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      SizedBox(height: 8),
                      if (_pickedBytes != null)
                        Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(shape: BoxShape.circle, image: DecorationImage(image: MemoryImage(_pickedBytes!), fit: BoxFit.cover)),
                        )
                      else
                        CircleAvatar(radius: 64, child: Icon(Icons.person, size: 64)),
                      SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _pickImage,
                            icon: Icon(Icons.upload_file),
                            label: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 4.0),
                              child: Text('Upload Photo', style: TextStyle(fontSize: 16)),
                            ),
                            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                          ),
                          SizedBox(width: 8),
                          if (_pickedBytes != null)
                            TextButton(onPressed: () => setState(() { _pickedBytes = null; }), child: Text('Remove')),
                        ],
                      ),
                      SizedBox(height: 12),
                      Text('Create Account', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      SizedBox(height: 12),
                      // Name
                      TextField(controller: _nameCtl, decoration: InputDecoration(labelText: 'Full name')),
                      SizedBox(height: 12),
                      // Designation
                      TextField(controller: _designationCtl, decoration: InputDecoration(labelText: 'Designation (e.g., Dr., Nurse, Student)')),
                      SizedBox(height: 12),
                      // Email
                      TextField(controller: _emailCtl, decoration: InputDecoration(labelText: 'Email')),
                      SizedBox(height: 12),
                      // Password
                      TextField(controller: _passCtl, decoration: InputDecoration(labelText: 'Password'), obscureText: true),
                      SizedBox(height: 12),
                      // Contact
                      TextField(controller: _contactCtl, decoration: InputDecoration(labelText: 'Contact number'), keyboardType: TextInputType.phone),
                      SizedBox(height: 12),
                        SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: _bloodGroup,
                          decoration: InputDecoration(labelText: 'Blood group'),
                          items: _bloodTypes.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _bloodGroup = v);
                          },
                        ),
                        SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: _role,
                          decoration: InputDecoration(labelText: 'Role'),
                          items: [
                            DropdownMenuItem(value: 'donor', child: Text('Donor')),
                            DropdownMenuItem(value: 'recipient', child: Text('Recipient')),
                          ],
                          onChanged: (v) => setState(() => _role = v ?? 'donor'),
                        ),
                        SizedBox(height: 8),
                        TextField(controller: _locationCtl, decoration: InputDecoration(labelText: 'Location (City, Area)'), keyboardType: TextInputType.text),
                        SizedBox(height: 6),
                        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _useMyLocation, child: Text('Use My Location', style: TextStyle(color: Colors.black)))),
                        SizedBox(height: 16),
                        
                        SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _register, child: Padding(padding: const EdgeInsets.symmetric(vertical: 12.0), child: Text('Create Account', style: TextStyle(color: Colors.black))))),
                    ],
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
