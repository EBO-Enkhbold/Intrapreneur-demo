import 'package:flutter/material.dart';

import '../../core/supabase.dart';

class ChatPage extends StatefulWidget {
  final String planId;
  const ChatPage({super.key, required this.planId});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> messages = [];
  final text = TextEditingController();
  bool sending = false;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final rows = await supabase
          .from('plan_messages')
          .select('id,user_id,message,created_at,profiles:profiles(username,avatar_url)')
          .eq('plan_id', widget.planId)
          .order('created_at', ascending: true)
          .limit(200);

      setState(() {
        messages = List<Map<String, dynamic>>.from(rows as List);
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> send() async {
    final msg = text.text.trim();
    if (msg.isEmpty) return;

    setState(() => sending = true);
    try {
      final uid = supabase.auth.currentUser!.id;
      await supabase.from('plan_messages').insert({
        'plan_id': widget.planId,
        'user_id': uid,
        'message': msg,
      });
      text.clear();
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(child: Text(error!, style: const TextStyle(color: Colors.red)))
                    : ListView.builder(
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = messages[i];
                          final profile = m['profiles'] as Map<String, dynamic>?;
                          final username = profile?['username'] ?? 'Unknown';
                          final avatar = profile?['avatar_url'];
                          return ListTile(
                            title: Text(m['message'] ?? ''),
                            subtitle: Text(username),
                          );
                        },
                      ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    decoration: const InputDecoration(
                      hintText: 'Message...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(onPressed: sending ? null : send, icon: const Icon(Icons.send)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
