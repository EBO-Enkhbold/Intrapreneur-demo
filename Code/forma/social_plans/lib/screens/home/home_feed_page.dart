import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../core/supabase.dart';
// import '../groups/groups_page.dart';
import '../plans/plan_detail_page.dart';
import '../profile/profile_page.dart';
import '../../features/community/community_tab.dart';


class HomeFeedPage extends StatefulWidget {
  final bool showMyList;
  final ValueListenable<int>? refreshListenable;
  const HomeFeedPage({super.key, this.showMyList = false, this.refreshListenable});

  @override
  State<HomeFeedPage> createState() => _HomeFeedPageState();
}

class _HomeFeedPageState extends State<HomeFeedPage> {
  static const planImageBucket = 'plan-images';
  static const int _pageSize = 20;
  static const _fallbackAssets = [
    'assets/Activity 1.png',
    'assets/Activity 2.png',
    'assets/Activity 3.png',
    'assets/Activity 4.png',
    'assets/Activity 5.png',
    'assets/Activity 6.png',
  ];

  bool loading = true;
  String? error;
  String? avatarUrl;
  List<Map<String, dynamic>> plans = [];
  bool savedLoading = false;
  String? savedError;
  List<Map<String, dynamic>> savedPlans = [];
  Set<String> savedIds = {};
  Map<String, int> attendeeCounts = {};
  Map<String, int> savedAttendeeCounts = {};
  Map<String, List<String>> attendeeAvatars = {};
  Map<String, List<String>> savedAttendeeAvatars = {};
  bool loadingMore = false;
  bool hasMore = true;

  int topTab = 0; // 0 = My activity, 1 = My community
  int activityFilter = 0; // 0=Your activity,1=Going,2=Saved,3=Past

  VoidCallback? _refreshListener;
  final ScrollController _activityController = ScrollController();
  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
      hasMore = true;
    });

    try {
      final rows = await _fetchPlansPage(0);

      final planIds = rows
          .map((x) => (x['id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toList();
      final info = await _loadAttendeeInfo(planIds);

      Set<String> ids = savedIds;
      try {
        ids = await _fetchSavedIds();
      } catch (_) {}

      setState(() {
        plans = rows;
        savedIds = ids;
        attendeeCounts = info.counts;
        attendeeAvatars = info.avatars;
        hasMore = rows.length == _pageSize;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPlansPage(int offset) async {
    final rows = await supabase
        .from('plans')
        .select('id,title,location_name,start_time,visibility,status')
        .eq('visibility', 'public')
        .or('status.is.null,status.eq.active')
        .order('start_time', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + _pageSize - 1);

    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> _loadMore() async {
    if (loadingMore || !hasMore || loading) return;
    setState(() => loadingMore = true);

    try {
      final offset = plans.length;
      final rows = await _fetchPlansPage(offset);
      final planIds = rows
          .map((x) => (x['id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toList();
      final info = await _loadAttendeeInfo(planIds);

      setState(() {
        plans.addAll(rows);
        attendeeCounts.addAll(info.counts);
        attendeeAvatars.addAll(info.avatars);
        hasMore = rows.length == _pageSize;
        loadingMore = false;
      });
    } catch (_) {
      setState(() => loadingMore = false);
    }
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

  Future<_AttendeeInfo> _loadAttendeeInfo(List<String> planIds) async {
    if (planIds.isEmpty) return const _AttendeeInfo({}, {});
    final rows = await supabase
        .from('plan_attendees')
        .select('plan_id,role,profiles:profiles(avatar_url)')
        .inFilter('plan_id', planIds);

    final counts = <String, int>{};
    final raw = <String, List<_AvatarRow>>{};

    for (final row in (rows as List)) {
      final id = (row['plan_id'] ?? '').toString();
      if (id.isEmpty) continue;
      counts[id] = (counts[id] ?? 0) + 1;

      final role = (row['role'] ?? '').toString();
      final profile = row['profiles'];
      String avatar = '';
      if (profile is Map) {
        avatar = (profile['avatar_url'] ?? '').toString();
      }
      raw.putIfAbsent(id, () => []).add(_AvatarRow(avatar, role));
    }

    final avatars = <String, List<String>>{};
    for (final entry in raw.entries) {
      final list = entry.value;
      list.sort((a, b) {
        if (a.role == 'creator' && b.role != 'creator') return -1;
        if (b.role == 'creator' && a.role != 'creator') return 1;
        return 0;
      });
      avatars[entry.key] = list.map((e) => e.url).toList();
    }

    return _AttendeeInfo(counts, avatars);
  }

  Future<void> _loadAvatar() async {
    try {
      final uid = supabase.auth.currentUser?.id;
      if (uid == null) return;
      final row = await supabase
          .from('profiles')
          .select('avatar_url')
          .eq('id', uid)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        avatarUrl = (row?['avatar_url'] ?? '').toString();
      });
    } catch (_) {
      // Ignore avatar load errors; keep placeholder
    }
  }

  Future<void> loadMyList() async {
    setState(() {
      savedLoading = true;
      savedError = null;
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
      }

      final info = await _loadAttendeeInfo(
        rows.map((x) => (x['id'] ?? '').toString()).where((x) => x.isNotEmpty).toList(),
      );

      setState(() {
        savedIds = ids;
        savedPlans = rows;
        savedAttendeeCounts = info.counts;
        savedAttendeeAvatars = info.avatars;
        savedLoading = false;
      });
    } catch (e) {
      setState(() {
        savedError = e.toString();
        savedLoading = false;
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

      await loadMyList();
    } catch (e) {
      setState(() => savedError = e.toString());
    }
  }

  Future<void> _openPlanDetail(
    BuildContext context,
    String planId, {
    bool refreshAll = false,
    bool refreshSaved = false,
  }) async {
    final changed = await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlanDetailPage(planId: planId)),
    );
    if (changed == true) {
      if (refreshAll) {
        await load();
      }
      if (refreshSaved) {
        await loadMyList();
      }
    }
  }

  String _planImageUrl(String planId) {
    return supabase.storage
        .from(planImageBucket)
        .getPublicUrl('plans/$planId/cover.jpg');
  }

  String _fallbackAssetFor(String planId, int index) {
    if (_fallbackAssets.isEmpty) return '';
    if (planId.trim().isEmpty) {
      return _fallbackAssets[index % _fallbackAssets.length];
    }
    final sum = planId.codeUnits.fold<int>(0, (a, b) => a + b);
    return _fallbackAssets[sum % _fallbackAssets.length];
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
  void initState() {
    super.initState();
    load();
    loadMyList();
    _loadAvatar();
    _activityController.addListener(() {
      if (!_activityController.hasClients) return;
      if (topTab != 0) return;
      final max = _activityController.position.maxScrollExtent;
      final current = _activityController.position.pixels;
      if (current >= max - 200) {
        _loadMore();
      }
    });
    if (widget.refreshListenable != null) {
      _refreshListener = () {
        if (widget.showMyList) {
          loadMyList();
        }
      };
      widget.refreshListenable!.addListener(_refreshListener!);
    }
  }

  @override
  void dispose() {
    if (_refreshListener != null && widget.refreshListenable != null) {
      widget.refreshListenable!.removeListener(_refreshListener!);
    }
    _activityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      // We draw our own top area (matches Figma better than AppBar)
      body: SafeArea(
        child: widget.showMyList ? _buildMyListPage() : _buildHomePage(),
      ),
    );
  }

  Widget _buildHomePage() {
    return Column(
      children: [
        // Top bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Image.asset(
                'assets/Logo.png',
                height: 30,
                fit: BoxFit.contain,
              ),
              const Spacer(),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.search),
              ),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.notifications_none),
              ),
              const SizedBox(width: 6),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ProfilePage()),
                    );
                  },
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: Colors.grey.shade300,
                    child: avatarUrl != null && avatarUrl!.trim().isNotEmpty
                        ? ClipOval(
                            child: Image.network(
                              avatarUrl!,
                              width: 28,
                              height: 28,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.person, size: 16, color: Colors.white),
                            ),
                          )
                        : const Icon(Icons.person, size: 16, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Top tabs (My activity / My community)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: _SegmentedTabs(
            left: 'My activity',
            right: 'My community',
            value: topTab,
            onChanged: (v) => setState(() => topTab = v),
          ),
        ),

        // Content
        Expanded(
          child: topTab == 0 ? _buildActivityTab() : _buildCommunityTab(),
        ),
      ],
    );
  }

  Widget _buildMyListPage() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: const [
              Text(
                'My list',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
        Expanded(
          child: savedLoading
              ? const Center(child: CircularProgressIndicator())
              : savedError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(savedError!, style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: loadMyList, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    )
                  : savedPlans.isEmpty
                      ? const Center(child: Text('No saved activities yet'))
                      : RefreshIndicator(
                          onRefresh: loadMyList,
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
                            itemCount: savedPlans.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (_, i) {
                              final p = savedPlans[i];
                              final planId = (p['id'] ?? '').toString();
                              final time =
                                  _formatStart(context, (p['start_time'] ?? '').toString());

                              return _ActivityCard(
                                title: (p['title'] ?? '').toString(),
                                location: (p['location_name'] ?? '').toString(),
                                time: time,
                                imageUrl: _planImageUrl(planId),
                                fallbackAsset: _fallbackAssetFor(planId, i),
                                attendeeCount: savedAttendeeCounts[planId] ?? 0,
                                attendeeAvatars: savedAttendeeAvatars[planId] ?? const [],
                                saved: savedIds.contains(planId),
                                onBookmark: () => toggleSave(planId),
                                onTap: () => _openPlanDetail(
                                  context,
                                  planId,
                                  refreshSaved: true,
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildActivityTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: _KaosBanner(
            leadingAsset: 'assets/Tribe verfication.png',
            title: 'Only for KAOS users',
            subtitle: 'Exclusive activities',
          ),
        ),

        // Sub filters
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: [
              _Chip(
                label: 'Your activity',
                selected: activityFilter == 0,
                onTap: () => setState(() => activityFilter = 0),
              ),
              const SizedBox(width: 8),
              _Chip(
                label: 'Saved',
                selected: activityFilter == 1,
                onTap: () {
                  setState(() => activityFilter = 1);
                  loadMyList();
                },
              ),
              const SizedBox(width: 8),
              _Chip(
                label: 'Past',
                selected: activityFilter == 2,
                onTap: () => setState(() => activityFilter = 2),
              ),
            ],
          ),
        ),

        Expanded(
          child: activityFilter == 1
              ? _buildSavedInActivityTab()
              : _buildAllActivities(),
        ),
      ],
    );
  }

  Widget _buildSavedInActivityTab() {
    if (savedLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (savedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(savedError!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: loadMyList, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (savedPlans.isEmpty) {
      return const Center(child: Text('No saved activities yet'));
    }

    return RefreshIndicator(
      onRefresh: loadMyList,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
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
            fallbackAsset: _fallbackAssetFor(planId, i),
            attendeeCount: savedAttendeeCounts[planId] ?? 0,
            attendeeAvatars: savedAttendeeAvatars[planId] ?? const [],
            saved: true,
            onBookmark: () => toggleSave(planId),
            onTap: () => _openPlanDetail(
              context,
              planId,
              refreshSaved: true,
            ),
          );
        },
      ),
    );
  }

  Widget _buildAllActivities() {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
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
    if (plans.isEmpty) {
      return const Center(child: Text('No activities yet'));
    }

    return RefreshIndicator(
      onRefresh: () async {
        await load();
        await loadMyList();
      },
      child: ListView.builder(
        controller: _activityController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 80),
        itemCount: plans.length + (hasMore ? 1 : 0),
        itemBuilder: (_, i) {
          if (i >= plans.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: loadingMore
                    ? const CircularProgressIndicator()
                    : const SizedBox(height: 24),
              ),
            );
          }

          final p = plans[i];
          final mc = p['match_count'] ?? 0;
          final planId = (p['id'] ?? '').toString();
          final time = _formatStart(
            context,
            (p['start_time'] ?? '').toString(),
          );

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ActivityCard(
              title: (p['title'] ?? '').toString(),
              location: (p['location_name'] ?? '').toString(),
              time: time,
              seatsText: mc > 0 ? '$mc seats left' : null,
              imageUrl: _planImageUrl(planId),
              fallbackAsset: _fallbackAssetFor(planId, i),
              attendeeCount: attendeeCounts[planId] ?? 0,
              attendeeAvatars: attendeeAvatars[planId] ?? const [],
              saved: savedIds.contains(planId),
              onBookmark: () => toggleSave(planId),
              onTap: () => _openPlanDetail(
                context,
                planId,
                refreshAll: true,
                refreshSaved: true,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCommunityTab() {
    return const CommunityTab();
  }

}

class _SegmentedTabs extends StatelessWidget {
  final String left;
  final String right;
  final int value; // 0 left, 1 right
  final ValueChanged<int> onChanged;

  const _SegmentedTabs({
    required this.left,
    required this.right,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegBtn(
              label: left,
              selected: value == 0,
              onTap: () => onChanged(0),
            ),
          ),
          Expanded(
            child: _SegBtn(
              label: right,
              selected: value == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegBtn({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2F66FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF6B7280),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2F66FF) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF6B7280),
          ),
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final String title;
  final String location;
  final String time;
  final String? seatsText;
  final String? imageUrl;
  final String? fallbackAsset;
  final int attendeeCount;
  final List<String> attendeeAvatars;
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
    this.seatsText,
    this.imageUrl,
    this.fallbackAsset,
    this.attendeeCount = 0,
    this.attendeeAvatars = const [],
  });

  Widget _buildImage() {
    final url = imageUrl ?? '';
    if (url.trim().isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    }
    return _buildFallback();
  }

  Widget _buildFallback() {
    final asset = fallbackAsset ?? '';
    if (asset.trim().isNotEmpty) {
      return Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Icon(Icons.image, color: Colors.white),
      );
    }
    return const Icon(Icons.image, color: Colors.white);
  }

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
            // image placeholder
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
                child: _buildImage(),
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
                    if (seatsText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        seatsText!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ],
                    if (attendeeCount > 0) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _AvatarStack(
                            avatars: attendeeAvatars,
                            total: attendeeCount,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$attendeeCount going',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _KaosBanner extends StatelessWidget {
  final String leadingAsset;
  final String title;
  final String subtitle;

  const _KaosBanner({
    required this.leadingAsset,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Image.asset(leadingAsset, fit: BoxFit.contain),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 28,
            width: 28,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_forward, size: 16),
          ),
        ],
      ),
    );
  }
}

class _AttendeeInfo {
  final Map<String, int> counts;
  final Map<String, List<String>> avatars;
  const _AttendeeInfo(this.counts, this.avatars);
}

class _AvatarRow {
  final String url;
  final String role;
  const _AvatarRow(this.url, this.role);
}

class _AvatarStack extends StatelessWidget {
  final List<String> avatars;
  final int total;
  const _AvatarStack({required this.avatars, required this.total});

  @override
  Widget build(BuildContext context) {
    final shown = avatars.take(3).toList();
    final extra = total - shown.length;
    final count = shown.isEmpty ? 1 : shown.length;
    final showExtra = extra > 0;
    final width = (count + (showExtra ? 1 : 0)) * 14 + 8;

    return SizedBox(
      height: 22,
      width: width.toDouble(),
      child: Stack(
        children: [
          for (int i = 0; i < shown.length; i++)
            Positioned(
              left: i * 14,
              child: _AvatarCircle(url: shown[i]),
            ),
          if (shown.isEmpty)
            const Positioned(
              left: 0,
              child: _AvatarCircle(url: ''),
            ),
          if (showExtra)
            Positioned(
              left: shown.isEmpty ? 14 : shown.length * 14,
              child: _MoreCircle(label: '+$extra'),
            ),
        ],
      ),
    );
  }
}

class _AvatarCircle extends StatelessWidget {
  final String url;
  const _AvatarCircle({required this.url});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 11,
      backgroundColor: Colors.grey.shade300,
      backgroundImage: url.trim().isNotEmpty ? NetworkImage(url) : null,
      child: url.trim().isNotEmpty
          ? null
          : const Icon(Icons.person, size: 12, color: Colors.white),
    );
  }
}

class _MoreCircle extends StatelessWidget {
  final String label;
  const _MoreCircle({required this.label});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 11,
      backgroundColor: Colors.grey.shade200,
      child: Text(
        label,
        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
      ),
    );
  }
}

