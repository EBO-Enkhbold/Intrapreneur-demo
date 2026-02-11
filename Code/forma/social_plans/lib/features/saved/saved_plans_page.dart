import 'package:flutter/material.dart';

import '../../core/supabase.dart';
import '../../screens/plans/plan_detail_page.dart';

class SavedPlansPage extends StatefulWidget {
  const SavedPlansPage({super.key});

  @override
  State<SavedPlansPage> createState() => _SavedPlansPageState();
}

class _SavedPlansPageState extends State<SavedPlansPage> {
  static const planImageBucket = 'plan-images';

  bool loading = true;
  String? error;
  List<Map<String, dynamic>> savedPlans = [];
  Set<String> savedIds = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<Set<String>> _fetchSavedIds() async {
    final uid = supabase.auth.currentUser!.id;
    final rows = await supabase
        .from('plan_bookmarks')
        .select('plan_id')
        .eq('user_id', uid);

    return (rows as List)
        .map((x) => (x['plan_id'] ?? '').toString())
        .where((x) => x.isNotEmpty)
        .toSet();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final ids = await _fetchSavedIds();

      List<Map<String, dynamic>> rows = [];
      if (ids.isNotEmpty) {
        final res = await supabase
            .from('plans')
            .select('id,title,location_name,start_time,status')
            .inFilter('id', ids.toList())
            .neq('status', 'cancelled');

        rows = List<Map<String, dynamic>>.from(res as List);

        // keep same order as ids is not guaranteed; instead sort by start_time desc/asc if you want
        rows.sort((a, b) {
          final aRaw = (a['start_time'] ?? '').toString();
          final bRaw = (b['start_time'] ?? '').toString();
          final aDt = DateTime.tryParse(aRaw);
          final bDt = DateTime.tryParse(bRaw);
          if (aDt == null && bDt == null) return 0;
          if (aDt == null) return 1;
          if (bDt == null) return -1;
          return aDt.compareTo(bDt); // soonest first
        });
      }

      setState(() {
        savedIds = ids;
        savedPlans = rows;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> toggleSave(String planId) async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final isSaved = savedIds.contains(planId);

      if (isSaved) {
        await supabase
            .from('plan_bookmarks')
            .delete()
            .eq('user_id', uid)
            .eq('plan_id', planId);
      } else {
        await supabase.from('plan_bookmarks').upsert({
          'user_id': uid,
          'plan_id': planId,
        });
      }

      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  String _planImageUrl(String planId) {
    return supabase.storage
        .from(planImageBucket)
        .getPublicUrl('plans/$planId/cover.jpg');
  }

  String _formatStart(BuildContext context, String raw) {
    if (raw.trim().isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final dt = parsed.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(dt);
    final time =
        MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(dt));
    return '$date • $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Row(
                children: [
                  const Text(
                    'Saved',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(error!, style: const TextStyle(color: Colors.red)),
                                const SizedBox(height: 12),
                                ElevatedButton(onPressed: load, child: const Text('Retry')),
                              ],
                            ),
                          ),
                        )
                      : savedPlans.isEmpty
                          ? const Center(child: Text('No saved activities yet'))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
                              itemCount: savedPlans.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (_, i) {
                                final p = savedPlans[i];
                                final planId = (p['id'] ?? '').toString();
                                final time = _formatStart(
                                  context,
                                  (p['start_time'] ?? '').toString(),
                                );

                                return _ActivityCard(
                                  title: (p['title'] ?? '').toString(),
                                  location: (p['location_name'] ?? '').toString(),
                                  time: time,
                                  imageUrl: _planImageUrl(planId),
                                  saved: savedIds.contains(planId),
                                  onBookmark: () => toggleSave(planId),
                                  onTap: () async {
                                    final changed = await Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => PlanDetailPage(planId: planId),
                                      ),
                                    );
                                    if (changed == true) {
                                      await load();
                                    }
                                  },
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final String title;
  final String location;
  final String time;
  final String? imageUrl;
  final bool saved;
  final VoidCallback onTap;
  final VoidCallback onBookmark;

  const _ActivityCard({
    required this.title,
    required this.location,
    required this.time,
    required this.onTap,
    required this.onBookmark,
    required this.saved,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Container(
              height: 94,
              width: 94,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                child: imageUrl != null && imageUrl!.trim().isNotEmpty
                    ? Image.network(
                        imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.image, color: Colors.white),
                      )
                    : const Icon(Icons.image, color: Colors.white),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.calendar_month, size: 14, color: Color(0xFF6B7280)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            time,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 14, color: Color(0xFF6B7280)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            location.isEmpty ? 'Unknown' : location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: IconButton(
                icon: Icon(
                  saved ? Icons.bookmark : Icons.bookmark_border,
                  color: saved ? const Color(0xFF2F66FF) : const Color(0xFF6B7280),
                ),
                onPressed: onBookmark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
