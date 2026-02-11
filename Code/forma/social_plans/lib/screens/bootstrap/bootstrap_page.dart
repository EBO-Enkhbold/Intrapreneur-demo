import 'package:flutter/material.dart';

import '../../core/supabase.dart';
import '../main_shell.dart';
import '../onboarding/onboarding_page.dart';

class BootstrapPage extends StatefulWidget {
  const BootstrapPage({super.key});
  @override
  State<BootstrapPage> createState() => _BootstrapPageState();
}

class _BootstrapPageState extends State<BootstrapPage> {
  bool loading = true;
  bool onboarded = false;
  String? error;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      // Ensure profile row exists (hackathon-stable)
      await supabase.from('profiles').upsert({'id': uid});

      final profile = await supabase
          .from('profiles')
          .select('username')
          .eq('id', uid)
          .maybeSingle();

      final interests = await supabase
          .from('user_interests')
          .select('interest_id')
          .eq('user_id', uid);

      final hasUsername =
          (profile?['username'] as String?)?.trim().isNotEmpty == true;
      final hasInterests = (interests as List).isNotEmpty;

      setState(() {
        onboarded = hasUsername && hasInterests;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: load, child: const Text('Retry')),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => supabase.auth.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      );
    }

    return onboarded ? const MainShell() : const OnboardingPage();
  }
}
