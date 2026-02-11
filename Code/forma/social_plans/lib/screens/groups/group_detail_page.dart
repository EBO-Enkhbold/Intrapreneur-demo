import 'package:flutter/material.dart';
import 'package:social_plans/screens/groups/create_group_plan_page.dart';

import '../../core/supabase.dart';
import '../plans/plan_detail_page.dart';
import 'invite_to_group_page.dart';

class GroupDetailPage extends StatefulWidget {
  final String groupId;
  const GroupDetailPage({super.key, required this.groupId});

  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage> {
  bool loading = true;
  String? error;

  Map<String, dynamic>? group;
  List<Map<String, dynamic>> tags = []; // interests
  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> plans = [];

  bool isOwner = false;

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

      // --- Group
      final g = await supabase
          .from('groups')
          .select('id,name,owner_id,is_private,created_at,description,cover_image')
          .eq('id', widget.groupId)
          .single();

      // --- Members
      final m = await supabase
          .from('group_members')
          .select('''
            user_id,
            role,
            created_at,
            profiles:profiles(
              id,
              username,
              display_name,
              avatar_url
            )
          ''')
          .eq('group_id', widget.groupId)
          .order('created_at', ascending: true);


      // --- Group plans (pivot)
      final gp = await supabase
          .from('group_plans')
          .select('plan_id,created_at')
          .eq('group_id', widget.groupId)
          .order('created_at', ascending: false);

      final planIds = (gp as List)
          .map((x) => (x['plan_id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toList();

      List<Map<String, dynamic>> planRows = [];
      if (planIds.isNotEmpty) {
        final pr = await supabase
            .from('plans')
            .select('id,title,location_name,start_time,status,visibility')
            .inFilter('id', planIds)
            .neq('status', 'cancelled');

        planRows = List<Map<String, dynamic>>.from(pr as List);

        planRows.sort((a, b) {
          final aId = (a['id'] ?? '').toString();
          final bId = (b['id'] ?? '').toString();
          return planIds.indexOf(aId).compareTo(planIds.indexOf(bId));
        });
      }

      // --- Tags (interests)
      List<Map<String, dynamic>> tagRows = [];
      try {
        final gi = await supabase
            .from('group_interests')
            .select('interest_id')
            .eq('group_id', widget.groupId)
            .order('created_at', ascending: true);

        final interestIds = (gi as List)
            .map((x) => (x['interest_id'] ?? '').toString())
            .where((x) => x.isNotEmpty)
            .toList();

        if (interestIds.isNotEmpty) {
          final ir = await supabase
              .from('interests')
              .select('id,name,category')
              .inFilter('id', interestIds);

          final tmp = List<Map<String, dynamic>>.from(ir as List);

          tmp.sort((a, b) {
            final aId = (a['id'] ?? '').toString();
            final bId = (b['id'] ?? '').toString();
            return interestIds.indexOf(aId).compareTo(interestIds.indexOf(bId));
          });

          tagRows = tmp;
        }
      } catch (_) {
        tagRows = [];
      }

      setState(() {
        group = Map<String, dynamic>.from(g);
        members = List<Map<String, dynamic>>.from(m as List);
        plans = planRows;
        tags = tagRows;
        isOwner = (g['owner_id'] ?? '').toString() == uid;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  String _formatStart(BuildContext context, String raw) {
    if (raw.trim().isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final dt = parsed.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(dt);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(dt));
    return '$date • $time';
  }

  String _memberDisplayName(Map<String, dynamic> member) {
    final profile = member['profiles'];
    if (profile is Map<String, dynamic>) {
      final username = (profile['username'] ?? '').toString().trim();
      if (username.isNotEmpty) return username;
      final displayName = (profile['display_name'] ?? '').toString().trim();
      if (displayName.isNotEmpty) return displayName;
    }
    final uid = (member['user_id'] ?? '').toString();
    if (uid.length > 6) return '${uid.substring(0, 6)}…';
    return uid;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    if (error != null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('Group')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final name = (group?['name'] ?? '').toString();
    final isPrivate = group?['is_private'] == true;
    final desc = (group?['description'] ?? '').toString().trim();
    final cover = (group?['cover_image'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  title: name.isEmpty ? 'Group' : name,
                  onBack: () => Navigator.of(context).pop(),
                  onMore: () {},
                ),
                const SizedBox(height: 12),

                // Optional banner (safe: shows if asset exists; otherwise just gray)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    color: const Color(0xFFF3F4F6),
                    child: cover.isNotEmpty
                        ? Image.network(
                            cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Image.asset(
                              'assets/Frame 1000004211.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          )
                        : Image.asset(
                            'assets/Frame 1000004211.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                  ),
                ),
                const SizedBox(height: 12),

                // Header card
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name.isEmpty ? 'Group' : name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          _Pill(text: isPrivate ? 'Private' : 'Public', filled: false),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Stats row
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StatChip(label: 'Members', value: '${members.length}'),
                          _StatChip(label: 'Plans', value: '${plans.length}'),
                          _StatChip(label: 'Tags', value: '${tags.length}'),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Description
                      if (desc.isNotEmpty) ...[
                        Text(
                          desc,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                            height: 1.35,
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'No description yet.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),

                      // Tags section
                      Row(
                        children: const [
                          Text(
                            'Tags',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (tags.isEmpty)
                        const Text(
                          'No tags yet.',
                          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: tags
                              .take(12)
                              .map((t) => _TagChip(text: (t['name'] ?? '').toString()))
                              .toList(),
                        ),

                      const SizedBox(height: 14),

                      // Owner actions
                      if (isOwner)
                        Row(
                          children: [
                            Expanded(
                              child: _PrimaryButton(
                                text: 'Invite',
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => InviteToGroupPage(groupId: widget.groupId),
                                    ),
                                  );
                                  load();
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _OutlineButton(
                                text: 'Create plan',
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => CreateGroupPlanPage(groupId: widget.groupId),
                                    ),
                                  );
                                  load();
                                },
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Members
                _SectionHeader(
                  title: 'Members',
                  action: members.isNotEmpty ? 'See all' : null,
                  onAction: () {
                    _showSimpleList(
                      context,
                      title: 'Members',
                      rows: members.map((m) {
                        final name = _memberDisplayName(m);
                        final role = (m['role'] ?? '').toString();
                        return role.isEmpty ? name : '$name  •  $role';
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 10),

                _Card(
                  child: members.isEmpty
                      ? const Text('No members yet', style: TextStyle(color: Color(0xFF6B7280)))
                      : Column(
                          children: [
                            // Avatar stack summary
                            Row(
                              children: [
                                _AvatarStack(count: members.length),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    '${members.length} member${members.length == 1 ? '' : 's'}',
                                    style: const TextStyle(fontWeight: FontWeight.w900),
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Divider(height: 1),
                            const SizedBox(height: 10),

                            // Preview list (first 4)
                            ...members.take(4).map((m) {
                              final role = (m['role'] ?? '').toString();
                              final name = _memberDisplayName(m);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    const CircleAvatar(
                                      radius: 16,
                                      backgroundColor: Color(0xFFF3F4F6),
                                      child: Icon(Icons.person, size: 16, color: Color(0xFF6B7280)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    if (role.isNotEmpty) _Pill(text: role, filled: false),
                                  ],
                                ),
                              );
                            }).toList(),

                            if (members.length > 4)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '+${members.length - 4} more',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),

                const SizedBox(height: 18),

                // Plans
                _SectionHeader(
                  title: 'Group plans',
                  action: isOwner ? 'Create' : null,
                  onAction: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CreateGroupPlanPage(groupId: widget.groupId),
                      ),
                    );
                    load();
                  },
                ),
                const SizedBox(height: 10),

                if (plans.isEmpty)
                  const _EmptyHint(
                    text: 'No group plans yet.\nCreate the first activity for this community.',
                  )
                else
                  Column(
                    children: plans.map((p) {
                      final id = (p['id'] ?? '').toString();
                      final title = (p['title'] ?? '').toString();
                      final loc = (p['location_name'] ?? '').toString();
                      final start = _formatStart(context, (p['start_time'] ?? '').toString());

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PlanCard(
                          title: title,
                          location: loc,
                          time: start,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => PlanDetailPage(planId: id)),
                            );
                          },
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _showSimpleList(
  BuildContext context, {
  required String title,
  required List<String> rows,
}) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const Spacer(),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(rows[i]),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _TopBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final VoidCallback onMore;

  const _TopBar({
    required this.title,
    required this.onBack,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          onTap: onBack,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.arrow_back),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(width: 12),
        InkWell(
          onTap: onMore,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.more_horiz),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const _SectionHeader({required this.title, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const Spacer(),
        if (action != null && onAction != null)
          InkWell(
            onTap: onAction,
            child: Text(
              action!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111827),
              ),
            ),
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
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
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF6B7280), height: 1.35),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final bool filled;
  const _Pill({required this.text, required this.filled});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? const Color(0xFF2F66FF) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: filled ? Colors.white : const Color(0xFF6B7280),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String text;
  const _TagChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: Color(0xFF374151),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class _AvatarStack extends StatelessWidget {
  final int count;
  const _AvatarStack({required this.count});

  @override
  Widget build(BuildContext context) {
    final show = count > 3 ? 3 : count;
    return SizedBox(
      height: 36,
      width: 36 + (show - 1) * 18,
      child: Stack(
        children: List.generate(show, (i) {
          return Positioned(
            left: i * 18.0,
            child: const CircleAvatar(
              radius: 18,
              backgroundColor: Color(0xFFF3F4F6),
              child: Icon(Icons.person, size: 18, color: Color(0xFF6B7280)),
            ),
          );
        }),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final String title;
  final String location;
  final String time;
  final VoidCallback onTap;

  const _PlanCard({
    required this.title,
    required this.location,
    required this.time,
    required this.onTap,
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
              child: const Icon(Icons.image, color: Colors.white),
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
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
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
                        const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF6B7280)),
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
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _PrimaryButton({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2F66FF),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _OutlineButton({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF111827),
          side: BorderSide(color: Colors.grey.shade300),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    );
  }
}
