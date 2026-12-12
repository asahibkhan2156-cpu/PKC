import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
  if (FirebaseAuth.instance.currentUser == null) {
    await FirebaseAuth.instance.signInAnonymously();
  }
  final prefs = await SharedPreferences.getInstance();
  runApp(MyApp(role: prefs.getString('role'), code: prefs.getString('code')));
}

class MyApp extends StatelessWidget {
  final String? role, code;
  const MyApp({super.key, this.role, this.code});
  @override
  Widget build(BuildContext context) {
    Widget home = const RoleScreen();
    if (role == 'parent' && code != null) home = ParentHome(code: code!);
    if (role == 'child' && code != null) home = ChildHome(code: code!);
    return MaterialApp(
      title: 'PKC',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF7B5AEB), useMaterial3: true),
      home: home,
    );
  }
}

class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});
  Future<void> _go(BuildContext c, String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('role', role);
    if (!c.mounted) return;
    Navigator.pushReplacement(c, MaterialPageRoute(
        builder: (_) => role == 'parent' ? const ParentSetup() : const ChildSetup()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('PKC',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold)),
              const SizedBox(height: 32),
              const Text('Who uses this device?',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 32),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: () => _go(context, 'parent'),
                      child: const Padding(
                          padding: EdgeInsets.all(16), child: Text('Parent'))) ),
              const SizedBox(height: 16),
              SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                      onPressed: () => _go(context, 'child'),
                      child: const Padding(
                          padding: EdgeInsets.all(16), child: Text('Child')))),
            ]),
          ),
        ),
      );
}

// ---------------- PARENT ----------------
class ParentSetup extends StatefulWidget {
  const ParentSetup({super.key});
  @override
  State<ParentSetup> createState() => _ParentSetupState();
}

class _ParentSetupState extends State<ParentSetup> {
  Future<void> _create() async {
    final code = (100000000 + Random.secure().nextInt(900000000)).toString();
    await FirebaseFirestore.instance.collection('pairings').doc(code).set({
      'parentUid': FirebaseAuth.instance.currentUser!.uid,
      'childUid': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('code', code);
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ParentHome(code: code)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Add New Device')),
        body: Center(
            child: FilledButton(
                onPressed: _create, child: const Text('Generate binding code'))),
      );
}

class ParentHome extends StatelessWidget {
  final String code;
  const ParentHome({super.key, required this.code});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('PKC - Parent Dashboard')),
        body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('pairings').doc(code).snapshots(),
          builder: (c, s) {
            final d = s.data?.data();
            if (d == null) return const Center(child: CircularProgressIndicator());
            final paired = d['childUid'] != null;
            final seen = (d['lastSeen'] as Timestamp?)?.toDate();
            final online = seen != null && DateTime.now().difference(seen).inMinutes < 3;
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Binding code', style: Theme.of(c).textTheme.titleMedium),
                SelectableText(code,
                    style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
                ListTile(
                  leading: Icon(paired ? Icons.check_circle : Icons.hourglass_empty,
                      color: paired ? Colors.green : Colors.orange),
                  title: Text(paired ? 'Child device connected' : 'Waiting for child device'),
                  subtitle: paired
                      ? Text(online ? 'Online' : 'Offline (last seen: ${seen ?? "-"})')
                      : const Text('Child phone par app kholo aur ye code daalo'),
                ),
              ]),
            );
          },
        ),
      );
}

// ---------------- CHILD ----------------
class ChildSetup extends StatefulWidget {
  const ChildSetup({super.key});
  @override
  State<ChildSetup> createState() => _ChildSetupState();
}

class _ChildSetupState extends State<ChildSetup> {
  final _ctrl = TextEditingController();
  String? _err;
  Future<void> _bind() async {
    final code = _ctrl.text.trim();
    final ref = FirebaseFirestore.instance.collection('pairings').doc(code);
    try {
      final snap = await ref.get();
      if (!snap.exists || snap.data()!['childUid'] != null) {
        setState(() => _err = 'Code galat hai ya pehle se use ho chuka hai');
        return;
      }
      await ref.update({'childUid': FirebaseAuth.instance.currentUser!.uid});
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('code', code);
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => ChildHome(code: code)));
    } catch (e) {
      setState(() => _err = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Bind to parent')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            TextField(
                controller: _ctrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: 'Binding code', errorText: _err,
                    border: const OutlineInputBorder())),
            const SizedBox(height: 16),
            FilledButton(onPressed: _bind, child: const Text('Bind')),
          ]),
        ),
      );
}

class ChildHome extends StatefulWidget {
  final String code;
  const ChildHome({super.key, required this.code});
  @override
  State<ChildHome> createState() => _ChildHomeState();
}

class _ChildHomeState extends State<ChildHome> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _beat();
    _t = Timer.periodic(const Duration(minutes: 1), (_) => _beat());
  }

  void _beat() => FirebaseFirestore.instance
      .collection('pairings')
      .doc(widget.code)
      .update({'lastSeen': FieldValue.serverTimestamp()}).catchError((_) {});

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
            child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.shield, size: 72, color: Colors.green),
            SizedBox(height: 16),
            Text('This phone is supervised by a parent',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 20)),
          ]),
        )),
      );
}
