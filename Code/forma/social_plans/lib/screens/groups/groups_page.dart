import 'package:flutter/material.dart';
import 'package:social_plans/screens/groups/create_community_page.dart';

import '../../core/supabase.dart';
// import 'create_group_page.dart';
import '../plans/plan_detail_page.dart';

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> interests = [];
  List<Map<String, dynamic>> plans = [];
  Map<String, Map<String, dynamic>> planById = {};
  Map<String, List<String>> interestPlanIds = {};
  String selectedInterestId = 'all';
  String query = '';

  final searchCtrl = TextEditingController();

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final iRows = await supabase
          .from('interests')
          .select('id,name,icon')
          .order('name');

      final pRows = await supabase
          .from('plans')
          .select('id,title,location_name,start_time,cover_image,status')
          .eq('status', 'active')
          .order('start_time', ascending: true);

      final piRows = await supabase
          .from('plan_interests')
          .select('plan_id,interest_id');

      final pList = List<Map<String, dynamic>>.from(pRows as List);
      final pMap = <String, Map<String, dynamic>>{};
      for (final p in pList) {
        pMap[(p['id'] ?? '').toString()] = p;
      }

      final ipMap = <String, List<String>>{};
      for (final row in (piRows as List)) {
        final iid = (row['interest_id'] ?? '').toString();
        final pid = (row['plan_id'] ?? '').toString();
        if (iid.isEmpty || pid.isEmpty) continue;
        ipMap.putIfAbsent(iid, () => []).add(pid);
      }

      setState(() {
        interests = List<Map<String, dynamic>>.from(iRows as List);
        plans = pList;
        planById = pMap;
        interestPlanIds = ipMap;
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
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _filteredInterests() {
    if (query.trim().isEmpty) return interests;
    final q = query.toLowerCase();
    return interests
        .where((i) => (i['name'] ?? '').toString().toLowerCase().contains(q))
        .toList();
  }

  List<Map<String, dynamic>> _plansForInterest(String interestId) {
    final ids = interestPlanIds[interestId] ?? const [];
    final list = <Map<String, dynamic>>[];
    for (final id in ids) {
      final p = planById[id];
      if (p != null) list.add(p);
    }
    return list;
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
      backgroundColor: const Color(0xFFF6F6F6),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(error!, style: const TextStyle(color: Colors.red)),
                    ),
                  )
                : _buildContent(context),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final filtered = _filteredInterests();

    if (filtered.isEmpty) {
      return const Center(child: Text('No tags found'));
    }

    final selected = (selectedInterestId != 'all' &&
            !filtered.any((i) => i['id'].toString() == selectedInterestId))
        ? 'all'
        : selectedInterestId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      children: [
        Row(
          children: [
            Image.asset(
              'assets/Logo.png',
              height: 28,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F0F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, size: 18, color: Color(0xFF6B7280)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: searchCtrl,
                        onChanged: (v) {
                          setState(() => query = v);
                        },
                        decoration: const InputDecoration(
                          hintText: 'Where is my tribe',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CreateCommunityPage()),
                );
                load();
              },
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 12),

        SizedBox(
          height: 70,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _TagSelector(
                label: 'All events',
                selected: selected == 'all',
                onTap: () => setState(() => selectedInterestId = 'all'),
              ),
              ...filtered.map(
                (i) => _TagSelector(
                  label: (i['name'] ?? '').toString(),
                  selected: selected == i['id'].toString(),
                  onTap: () => setState(() => selectedInterestId = i['id'].toString()),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 6),

        _KaosBanner(
          title: 'Зөвхөн KAOS хэрэглэгчид',
          subtitle: '1 удаа активити үүсгэх боломж',
        ),

        const SizedBox(height: 14),

        if (selected == 'all')
          ...filtered.map((i) {
            final list = _plansForInterest(i['id'].toString());
            if (list.isEmpty) return const SizedBox.shrink();
            final visible = list.take(3).toList();
            final hasMore = list.length > 3;
            return _InterestSection(
              title: (i['name'] ?? '').toString(),
              plans: visible,
              showMore: hasMore,
              onSeeMore: () {
                setState(() => selectedInterestId = i['id'].toString());
              },
              formatTime: (raw) => _formatStart(context, raw),
            );
          }).toList()
        else
          _InterestSection(
            title: filtered
                .firstWhere((i) => i['id'].toString() == selected)['name']
                .toString(),
            plans: _plansForInterest(selected),
            showMore: false,
            onSeeMore: null,
            formatTime: (raw) => _formatStart(context, raw),
          ),
      ],
    );
  }
}

class _TagSelector extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TagSelector({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 74,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF2F5BFF) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black12),
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : const Color(0xFF111827),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KaosBanner extends StatelessWidget {
  final String title;
  final String subtitle;

  const _KaosBanner({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 70,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text(
                'tribe',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_forward, color: Colors.white, size: 16),
          ),
        ],
      ),
    );
  }
}

class _InterestSection extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> plans;
  final bool showMore;
  final VoidCallback? onSeeMore;
  final String Function(String raw) formatTime;

  const _InterestSection({
    required this.title,
    required this.plans,
    required this.showMore,
    required this.onSeeMore,
    required this.formatTime,
  });

  @override
  Widget build(BuildContext context) {
    if (plans.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ...plans.map(
          (p) => _PlanCard(
            title: (p['title'] ?? '').toString(),
            time: formatTime((p['start_time'] ?? '').toString()),
            location: (p['location_name'] ?? '').toString(),
            imageUrl: (p['cover_image'] ?? '').toString(),
            onTap: () {
              final planId = (p['id'] ?? '').toString();
              if (planId.isEmpty) return;
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => PlanDetailPage(planId: planId)),
              );
            },
          ),
        ),
        if (showMore) ...[
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              height: 36,
              child: OutlinedButton(
                onPressed: onSeeMore,
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: const Text('See more'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String time;
  final String location;
  final String imageUrl;
  final VoidCallback onTap;

  const _PlanCard({
    required this.title,
    required this.time,
    required this.location,
    required this.imageUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      width: 76,
                      height: 76,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _imgPlaceholder(),
                    )
                  : _imgPlaceholder(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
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
            const SizedBox(width: 6),
            const Icon(Icons.bookmark_border, color: Color(0xFF6B7280)),
          ],
        ),
      ),
    );
  }

  Widget _imgPlaceholder() {
    return Container(
      width: 76,
      height: 76,
      color: Colors.grey.shade200,
      child: const Icon(Icons.image, color: Colors.white),
    );
  }
}
