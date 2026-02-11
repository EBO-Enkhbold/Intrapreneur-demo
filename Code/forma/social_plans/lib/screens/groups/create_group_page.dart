import 'package:flutter/material.dart';

import '../../core/supabase.dart';

class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({super.key});

  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final name = TextEditingController();
  bool isPrivate = true;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> create() async {
    setState(() => error = null);
    final n = name.text.trim();
    if (n.isEmpty) {
      setState(() => error = 'Group name required');
      return;
    }

    setState(() => saving = true);
    try {
      final groupId = await supabase.rpc(
        'create_group',
        params: {'p_name': n, 'p_is_private': isPrivate},
      );

      debugPrint('created groupId=$groupId');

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
      appBar: AppBar(title: const Text('Create group')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Group name')),
            SwitchListTile(
              value: isPrivate,
              onChanged: saving ? null : (v) => setState(() => isPrivate = v),
              title: const Text('Private group'),
            ),
            if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : create,
                child: saving
                    ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator())
                    : const Text('Create'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
