import 'package:flutter/material.dart';
import 'package:social_plans/screens/groups/group_detail_page.dart';
import 'package:social_plans/screens/groups/groups_page.dart';

import '../../core/supabase.dart';

class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});

  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  bool loading = true;
  String? error;

  List<Map<String, dynamic>> featured = [];
  List<Map<String, dynamic>> joined = [];
  List<Map<String, dynamic>> recommended = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      // 1) Featured
      final featuredRows = await supabase
          .from('groups')
          .select('id,name,is_private,created_at')
          .eq('is_featured', true)
          .order('created_at', ascending: false)
          .limit(10);

      // 2) My joined (group_members -> groups)
      final joinedRows = await supabase
          .from('group_members')
          .select('''
            group_id,
            role,
            created_at,
            groups:groups(
              id,
              name,
              is_private,
              created_at,
              description
            )
          ''')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(30);


      // 3) Recommended (view)
      final recRows = await supabase
          .from('v_group_recommendations')
          .select('group_id,name,is_private,created_at,match_count')
          .order('match_count', ascending: false)
          .order('created_at', ascending: false)
          .limit(20);

      setState(() {
        featured = List<Map<String, dynamic>>.from(featuredRows as List);
        joined = List<Map<String, dynamic>>.from(joinedRows as List);
        recommended = List<Map<String, dynamic>>.from(recRows as List);
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  void _openGroups() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const GroupsPage()),
    );
  }

  void _openGroupDetail(String groupId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GroupDetailPage(groupId: groupId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (error != null) {
      return Center(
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
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner image you already have
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset(
              'assets/Frame 1000004211.png',
              height: 110,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 14),

          // ===== Featured =====
          _SectionHeader(
            title: 'Онцолсон',
            actionText: 'Бүгдийг үзэх →',
            onAction: _openGroups,
          ),
          const SizedBox(height: 10),
          if (featured.isEmpty)
            _EmptyHint(text: 'No featured communities yet')
          else
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: featured.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final g = featured[i];
                  final id = (g['id'] ?? '').toString();
                  return _FeaturedCard(
                    title: (g['name'] ?? '').toString(),
                    onTap: () => _openGroupDetail(id),
                  );
                },
              ),
            ),

          const SizedBox(height: 18),

          // ===== My Joined =====
          const Text(
            'Коммюнити',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),

          if (joined.isEmpty)
            _EmptyHint(text: 'Та одоогоор коммюнитид нэгдээгүй байна')
          else
            Column(
              children: joined.map((row) {
                final g = row['groups'];
                if (g == null || g is! Map) return const SizedBox.shrink();

                final group = Map<String, dynamic>.from(g as Map);
                final groupId = (group['id'] ?? '').toString();

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CommunityRow(
                    title: (group['name'] ?? '').toString(),
                    subtitle: (group['is_private'] == true) ? 'Private' : 'Public',
                    onTap: () => _openGroupDetail(groupId),
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 18),

          // ===== Recommended =====
          _SectionHeader(
            title: 'Санал болгох',
            actionText: 'Бүгдийг үзэх →',
            onAction: _openGroups,
          ),
          const SizedBox(height: 10),

          if (recommended.isEmpty)
            _EmptyHint(text: 'Одоогоор санал болгох коммюнити алга')
          else
            Column(
              children: recommended.map((g) {
                final groupId = (g['group_id'] ?? '').toString();
                final name = (g['name'] ?? '').toString();
                final match = (g['match_count'] ?? 0).toString();

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _RecommendationRow(
                    title: name,
                    subtitle: '$match+ тохирол',
                    onTap: () => _openGroupDetail(groupId),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionText;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.actionText,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const Spacer(),
        InkWell(
          onTap: onAction,
          child: Row(
            children: [
              Text(
                actionText,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF6B7280)),
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  final String title;
  final VoidCallback onTap;

  const _FeaturedCard({required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Container(
              height: 46,
              width: 46,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.groups, color: Color(0xFF6B7280)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              height: 34,
              width: 34,
              decoration: BoxDecoration(
                color: const Color(0xFF2F66FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_forward, color: Colors.white, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _CommunityRow({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Container(
              height: 56,
              width: 92,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.image, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF2F66FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.arrow_forward, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecommendationRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _RecommendationRow({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFFF3F4F6),
              child: Icon(Icons.groups, color: Color(0xFF6B7280), size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF2F66FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Center(
                child: Text(
                  'Нэгдэх',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
