import 'package:flutter/material.dart';

import '../../core/supabase.dart';

class InviteToGroupPage extends StatefulWidget {
  final String groupId;
  const InviteToGroupPage({super.key, required this.groupId});

  @override
  State<InviteToGroupPage> createState() => _InviteToGroupPageState();
}

class _InviteToGroupPageState extends State<InviteToGroupPage> {
  final username = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    super.dispose();
  }

  Future<void> invite() async {
    setState(() => error = null);
    final u = username.text.trim();
    if (u.isEmpty) {
      setState(() => error = 'Username required');
      return;
    }

    setState(() => saving = true);
    try {
      final prof = await supabase
          .from('profiles')
          .select('id')
          .eq('username', u)
          .maybeSingle();

      if (prof == null) {
        setState(() => error = 'User not found');
        return;
      }

      final userId = prof['id'] as String;

      await supabase.from('group_members').upsert({
        'group_id': widget.groupId,
        'user_id': userId,
        'role': 'member',
      });

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invite to group')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: username, decoration: const InputDecoration(labelText: 'Username')),
            const SizedBox(height: 12),
            if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : invite,
                child: saving
                    ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator())
                    : const Text('Invite'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
