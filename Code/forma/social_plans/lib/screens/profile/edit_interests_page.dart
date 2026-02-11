import 'package:flutter/material.dart';

import '../../core/supabase.dart';

class EditInterestsPage extends StatefulWidget {
  const EditInterestsPage({super.key});

  @override
  State<EditInterestsPage> createState() => _EditInterestsPageState();
}

class _EditInterestsPageState extends State<EditInterestsPage> {
  List<Map<String, dynamic>> allInterests = [];
  final selected = <String>{};
  bool loading = true;
  bool saving = false;
  String? error;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      final rows = await supabase
          .from('interests')
          .select('id,name,icon,category')
          .order('category')
          .order('name');

      final ui = await supabase
          .from('user_interests')
          .select('interest_id')
          .eq('user_id', uid);

      final current = (ui as List)
          .map((x) => (x['interest_id'] ?? '').toString())
          .where((x) => x.isNotEmpty);

      setState(() {
        allInterests = List<Map<String, dynamic>>.from(rows as List);
        selected
          ..clear()
          ..addAll(current);
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> save() async {
    setState(() => error = null);

    if (selected.isEmpty) {
      setState(() => error = 'Pick at least 1 interest');
      return;
    }

    setState(() => saving = true);

    try {
      final uid = supabase.auth.currentUser!.id;

      await supabase.from('user_interests').delete().eq('user_id', uid);

      final inserts =
          selected.map((iid) => {'user_id': uid, 'interest_id': iid}).toList();

      await supabase.from('user_interests').insert(inserts);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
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

    if (error != null && allInterests.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit hobbies')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit hobbies'),
        actions: [
          TextButton(
            onPressed: saving ? null : save,
            child: saving
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 1.1,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: allInterests.length,
                itemBuilder: (_, i) {
                  final it = allInterests[i];
                  final id = it['id'].toString();
                  final name = (it['name'] ?? '').toString();
                  final isOn = selected.contains(id);

                  return InkWell(
                    onTap: saving
                        ? null
                        : () {
                            setState(() {
                              if (isOn) {
                                selected.remove(id);
                              } else {
                                selected.add(id);
                              }
                            });
                          },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          width: 2,
                          color: isOn ? Colors.blue : Colors.grey.shade300,
                        ),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Center(
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : save,
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(),
                      )
                    : const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
