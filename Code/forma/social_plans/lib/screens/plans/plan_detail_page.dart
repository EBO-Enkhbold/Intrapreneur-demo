import 'package:flutter/material.dart';

import '../../core/supabase.dart';
import 'chat_page.dart';
import 'create_plan_page.dart';

class PlanDetailPage extends StatefulWidget {
  final String planId;
  const PlanDetailPage({super.key, required this.planId});

  @override
  State<PlanDetailPage> createState() => _PlanDetailPageState();
}

class _PlanDetailPageState extends State<PlanDetailPage> {
  static const planImageBucket = 'plan-images';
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

  Map<String, dynamic>? plan;
  List<Map<String, dynamic>> attendees = [];
  bool isAttendee = false;
  bool isCreator = false;
  List<String> tags = [];
  List<String> hostAvatars = [];
  List<String> goingAvatars = [];
  bool _changed = false;

  // --- Chat (embedded)
  bool chatLoading = true;
  String? chatError;
  List<Map<String, dynamic>> messages = [];
  final chatText = TextEditingController();
  bool sending = false;

  final ScrollController _scroll = ScrollController();
  final GlobalKey _chatKey = GlobalKey();

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      final p = await supabase
          .from('plans')
          .select('id,title,description,location_name,start_time,creator_id,visibility,status')
          .eq('id', widget.planId)
          .single();

      final a = await supabase
          .from('plan_attendees')
          .select('user_id,role,joined_at,profiles:profiles(avatar_url)')
          .eq('plan_id', widget.planId)
          .order('joined_at', ascending: true);

      final aList = List<Map<String, dynamic>>.from(a as List);
      final joined = aList.any((x) => x['user_id'] == uid);

      final hostPics = <String>[];
      final goingPics = <String>[];
      for (final row in aList) {
        final role = (row['role'] ?? '').toString();
        final profile = row['profiles'];
        String avatar = '';
        if (profile is Map) {
          avatar = (profile['avatar_url'] ?? '').toString();
        }
        if (role == 'creator') {
          hostPics.add(avatar);
        } else {
          goingPics.add(avatar);
        }
      }

      // Tags (plan_interests -> interests)
      final pi = await supabase
          .from('plan_interests')
          .select('interest_id')
          .eq('plan_id', widget.planId);

      final interestIds = (pi as List)
          .map((x) => (x['interest_id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toList();

      List<String> tagNames = [];
      if (interestIds.isNotEmpty) {
        final it = await supabase
            .from('interests')
            .select('id,name')
            .inFilter('id', interestIds);
        final rows = List<Map<String, dynamic>>.from(it as List);
        rows.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
        tagNames = rows.map((r) => (r['name'] ?? '').toString()).toList();
      }

      final creatorId = (p['creator_id'] ?? '').toString();
      final creatorByRole =
          aList.any((x) => x['user_id'] == uid && (x['role'] ?? '') == 'creator');

      setState(() {
        plan = Map<String, dynamic>.from(p);
        attendees = aList;
        isAttendee = joined;
        isCreator = creatorId == uid || creatorByRole;
        tags = tagNames;
        hostAvatars = hostPics;
        goingAvatars = goingPics;
        loading = false;
      });

      // load chat after plan loads (so isAttendee is known)
      await loadChat(scrollToBottom: false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> loadChat({bool scrollToBottom = true}) async {
    setState(() {
      chatLoading = true;
      chatError = null;
    });

    try {
      final rows = await supabase
          .from('plan_messages')
          .select('id,user_id,message,created_at')
          .eq('plan_id', widget.planId)
          .order('created_at', ascending: true)
          .limit(200);

      setState(() {
        messages = List<Map<String, dynamic>>.from(rows as List);
        chatLoading = false;
      });

      if (scrollToBottom) _scrollToBottom();
    } catch (e) {
      setState(() {
        chatError = e.toString();
        chatLoading = false;
      });
    }
  }

  Future<void> sendChat() async {
    final msg = chatText.text.trim();
    if (msg.isEmpty) return;

    setState(() {
      sending = true;
      chatError = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      await supabase.from('plan_messages').insert({
        'plan_id': widget.planId,
        'user_id': uid,
        'message': msg,
      });

      chatText.clear();
      await loadChat(scrollToBottom: true);
    } catch (e) {
      setState(() => chatError = e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _scrollToChat() {
    final ctx = _chatKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: 0.1,
    );
  }

  Future<void> join() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      await supabase.from('plan_attendees').upsert({
        'plan_id': widget.planId,
        'user_id': uid,
        'role': 'attendee',
      });
      _changed = true;
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> leave() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      await supabase
          .from('plan_attendees')
          .delete()
          .eq('plan_id', widget.planId)
          .eq('user_id', uid);
      _changed = true;
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> _showPlanActions() async {
    if (!isCreator) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit'),
                onTap: () => Navigator.of(context).pop('edit'),
              ),
              ListTile(
                leading: const Icon(Icons.block, color: Colors.red),
                title: const Text('Cancel', style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.of(context).pop('cancel'),
              ),
            ],
          ),
        );
      },
    );

    if (action == 'edit') {
      final changed = await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CreatePlanPage(planId: widget.planId)),
      );
      if (changed == true) {
        _changed = true;
        await load();
      }
    } else if (action == 'cancel') {
      final ok = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (_) => AlertDialog(
          title: const Text('Cancel activity?'),
          content: const Text('This will hide the activity from lists and prevent joins.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
              child: const Text('Cancel activity', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );
      if (ok == true) {
        await _cancelPlan();
      }
    }
  }

  Future<void> _cancelPlan() async {
    try {
      final pid = widget.planId;
      await supabase.from('plans').update({'status': 'cancelled'}).eq('id', pid);

      if (!mounted) return;
      _changed = true;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  String _planImageUrl(String planId) {
    return supabase.storage.from(planImageBucket).getPublicUrl('plans/$planId/cover.jpg');
  }

  String _fallbackAssetFor(String planId) {
    if (_fallbackAssets.isEmpty) return '';
    if (planId.trim().isEmpty) return _fallbackAssets.first;
    final sum = planId.codeUnits.fold<int>(0, (a, b) => a + b);
    return _fallbackAssets[sum % _fallbackAssets.length];
  }

  DateTime? _parseStart() {
    final raw = plan?['start_time'];
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  String _formatDate(DateTime dt) => MaterialLocalizations.of(context).formatMediumDate(dt);

  String _formatTime(DateTime dt) {
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: false,
    );
  }

  String _formatDateChip(DateTime dt) {
    final date = MaterialLocalizations.of(context).formatCompactDate(dt);
    final time = _formatTime(dt);
    return '$date  •  $time';
  }

  String _formatChatTime(dynamic raw) {
    final s = (raw ?? '').toString();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s);
    if (dt == null) return '';
    final local = dt.toLocal();
    return MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    chatText.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Activity details')),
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

    final title = (plan?['title'] ?? '').toString();
    final desc = (plan?['description'] ?? '').toString();
    final location = (plan?['location_name'] ?? '').toString();
    final status = (plan?['status'] ?? '').toString();
    final isCancelled = status == 'cancelled';
    final dt = _parseStart()?.toLocal();
    final dateChip = dt == null ? '' : _formatDateChip(dt);

    // We need extra bottom padding because composer is fixed at bottom
    final composerH = 74.0;
    final bottomPad = MediaQuery.of(context).padding.bottom + composerH + 18;

    final timeRange = dt == null ? '' : '${_formatDate(dt)} • ${_formatTime(dt)}';

    return WillPopScope(
      onWillPop: () async {
        Navigator.of(context).pop(_changed);
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Stack(
            children: [
              // Scrollable content
              SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _CircleIcon(
                          icon: Icons.arrow_back,
                          onTap: () => Navigator.of(context).pop(_changed),
                          filled: true,
                        ),
                        const Spacer(),
                        _CircleIcon(icon: Icons.ios_share_outlined, onTap: () {}),
                        const SizedBox(width: 8),
                        if (isCreator) ...[
                          _CircleIcon(icon: Icons.more_horiz, onTap: _showPlanActions),
                          const SizedBox(width: 8),
                        ],
                        _CircleIcon(icon: Icons.bookmark_border, onTap: () {}),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2A2A2A),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'KAOS-д нэгдэх',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Өнөөдөр 1 активити үүсгэх',
                                  style: TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PrimaryPill(
                            label: isCancelled
                                ? 'Cancelled'
                                : isAttendee
                                    ? 'Нэгдсэн'
                                    : 'Үүсгэх',
                            onTap: (isCancelled || isAttendee) ? null : join,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(
                        _planImageUrl(widget.planId),
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) {
                          final asset = _fallbackAssetFor(widget.planId);
                          if (asset.isNotEmpty) {
                            return Image.asset(
                              asset,
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                height: 180,
                                color: Colors.grey.shade200,
                                alignment: Alignment.center,
                                child: const Icon(Icons.image, size: 42, color: Colors.white),
                              ),
                            );
                          }
                          return Container(
                            height: 180,
                            color: Colors.grey.shade200,
                            alignment: Alignment.center,
                            child: const Icon(Icons.image, size: 42, color: Colors.white),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),

                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _ChipPill(label: dateChip.isEmpty ? 'Date TBD' : dateChip, selected: true),
                        const SizedBox(width: 8),
                        _ChipPill(label: dateChip.isEmpty ? 'Date TBD' : dateChip),
                      ],
                    ),

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.access_time, size: 18, color: Color(0xFF2F5BFF)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            timeRange.isEmpty ? 'Time TBD' : timeRange,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const Icon(Icons.calendar_month, size: 18, color: Color(0xFF9CA3AF)),
                      ],
                    ),

                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 18, color: Color(0xFF2F5BFF)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            location.isEmpty ? 'Location TBD' : location,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),
                    _CommunityCard(
                      name: "Pet lover's community",
                      rating: '4.5',
                      reviews: '246 reviews',
                      onJoin: () {},
                    ),

                    const SizedBox(height: 12),
                    Text(
                      desc.isEmpty ? "Pet lover's community" : desc,
                      style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xFF4B5563)),
                    ),

                    const SizedBox(height: 12),
                    if (tags.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: tags.map((t) => _TagChip(label: t)).toList(),
                      ),

                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _PeopleCount(
                            label: 'Hosting',
                            count: hostAvatars.length,
                            avatars: hostAvatars,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _PeopleCount(
                            label: 'Going',
                            count: goingAvatars.length,
                            avatars: goingAvatars,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Text(
                          '25,000₮',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        _CircleIcon(
                          icon: Icons.chat_bubble_outline,
                          onTap: _scrollToChat,
                        ),
                        const SizedBox(width: 8),
                        _PrimaryPill(
                          label: isCancelled
                              ? 'Cancelled'
                              : isAttendee
                                  ? 'Нэгдсэн'
                                  : 'Нэгдэх',
                          onTap: isCancelled ? null : (isAttendee ? leave : join),
                        ),
                      ],
                    ),

                    // ----------------- CHAT SECTION -----------------
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                    const SizedBox(height: 14),

                    Row(
                      key: _chatKey,
                      children: [
                        const Text(
                          'Chat',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: chatLoading ? null : () => loadChat(scrollToBottom: false),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),

                    if (!isAttendee)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'Join this activity to chat.',
                          style: TextStyle(color: Color(0xFF6B7280), fontWeight: FontWeight.w600),
                        ),
                      )
                    else if (chatLoading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (chatError != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(chatError!, style: const TextStyle(color: Colors.red)),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => loadChat(scrollToBottom: false),
                            child: const Text('Retry'),
                          ),
                        ],
                      )
                    else if (messages.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'No messages yet',
                          style: TextStyle(color: Color(0xFF6B7280), fontWeight: FontWeight.w600),
                        ),
                      )
                    else
                      Column(
                        children: messages.map((m) {
                          final uid = supabase.auth.currentUser?.id ?? '';
                          final mine = (m['user_id'] ?? '').toString() == uid;
                          final msg = (m['message'] ?? '').toString();
                          final ts = _formatChatTime(m['created_at']);

                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              constraints: const BoxConstraints(maxWidth: 320),
                              decoration: BoxDecoration(
                                color: mine ? const Color(0xFF2F5BFF) : const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    msg,
                                    style: TextStyle(
                                      color: mine ? Colors.white : const Color(0xFF111827),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      height: 1.3,
                                    ),
                                  ),
                                  if (ts.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      ts,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: mine
                                            ? Colors.white.withOpacity(0.7)
                                            : const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),

              // Fixed composer
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade200)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: chatText,
                            enabled: isAttendee && !sending,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: isAttendee ? 'Message…' : 'Join to chat…',
                              filled: true,
                              fillColor: const Color(0xFFF3F4F6),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          height: 44,
                          width: 44,
                          child: ElevatedButton(
                            onPressed: (!isAttendee || sending) ? null : sendChat,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2F5BFF),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: EdgeInsets.zero,
                              elevation: 0,
                            ),
                            child: sending
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- existing widgets below unchanged ----

class _CircleIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  const _CircleIcon({
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? const Color(0xFF2F5BFF) : const Color(0xFFF2F3F7),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            icon,
            color: filled ? Colors.white : const Color(0xFF111827),
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _PrimaryPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _PrimaryPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2F5BFF),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          elevation: 0,
        ),
        child: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
    );
  }
}

class _ChipPill extends StatelessWidget {
  final String label;
  final bool selected;

  const _ChipPill({required this.label, this.selected = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF2F5BFF) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : const Color(0xFF6B7280),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _CommunityCard extends StatelessWidget {
  final String name;
  final String rating;
  final String reviews;
  final VoidCallback onJoin;

  const _CommunityCard({
    required this.name,
    required this.rating,
    required this.reviews,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F1F),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.pets, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$rating  •  $reviews',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          _PrimaryPill(label: 'Нэгдэх', onTap: onJoin),
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String label;

  const _TagChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF6B7280),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _PeopleCount extends StatelessWidget {
  final String label;
  final int count;
  final List<String> avatars;

  const _PeopleCount({
    required this.label,
    required this.count,
    required this.avatars,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Row(
          children: [
            _AvatarStack(
              avatars: avatars,
              total: count,
            ),
            const SizedBox(width: 8),
            Text(
              count.toString(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ],
    );
  }
}

class _AvatarStack extends StatelessWidget {
  final List<String> avatars;
  final int total;
  const _AvatarStack({required this.avatars, required this.total});

  @override
  Widget build(BuildContext context) {
    final shown = avatars.take(3).toList();
    final hasAny = shown.isNotEmpty || total > 0;
    final showExtra = total > shown.length;
    final count = hasAny ? (shown.isEmpty ? 1 : shown.length) : 0;
    final circles = count + (showExtra ? 1 : 0);
    final width = circles == 0 ? 0.0 : (circles - 1) * 14.0 + 24.0;

    return SizedBox(
      height: 24,
      width: width,
      child: Stack(
        children: [
          for (int i = 0; i < shown.length; i++)
            Positioned(
              left: i * 14,
              child: _AvatarCircle(url: shown[i]),
            ),
          if (shown.isEmpty && total > 0)
            const Positioned(
              left: 0,
              child: _AvatarCircle(url: ''),
            ),
          if (showExtra)
            Positioned(
              left: (shown.isEmpty ? 1 : shown.length) * 14,
              child: _MoreCircle(label: '+${total - shown.length}'),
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
      radius: 12,
      backgroundColor: Colors.grey.shade300,
      backgroundImage: url.trim().isNotEmpty ? NetworkImage(url) : null,
      child: url.trim().isNotEmpty
          ? null
          : const Icon(Icons.person, size: 14, color: Colors.white),
    );
  }
}

class _MoreCircle extends StatelessWidget {
  final String label;
  const _MoreCircle({required this.label});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 12,
      backgroundColor: Colors.grey.shade200,
      child: Text(
        label,
        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
      ),
    );
  }
}
