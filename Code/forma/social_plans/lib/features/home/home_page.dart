import 'package:flutter/material.dart';

import '../../core/supabase.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl =
        supabase.auth.currentUser?.userMetadata?['avatar_url'] as String?;
    // ^ If you're storing avatar_url in profiles (recommended), ignore this line.
    // We'll just show a placeholder circle here; wire it later.

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              avatarUrl: avatarUrl,
              onSearch: () {
                // TODO: open search
              },
              onBell: () {
                // TODO: open notifications
              },
              onProfile: () {
                // TODO: open profile page
              },
            ),
            const SizedBox(height: 10),
            _SegmentTabs(controller: _tabController),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: const [
                  _MyActivityTab(),
                  _MyCommunityTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String? avatarUrl;
  final VoidCallback onSearch;
  final VoidCallback onBell;
  final VoidCallback onProfile;

  const _TopBar({
    required this.avatarUrl,
    required this.onSearch,
    required this.onBell,
    required this.onProfile,
  });

  @override
  Widget build(BuildContext context) {
    final hasAvatar = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Image.asset(
            'assets/Logo.png',
            height: 28,
            fit: BoxFit.contain,
          ),
          const Spacer(),
          IconButton(
            onPressed: onSearch,
            icon: const Icon(Icons.search, size: 22),
          ),
          IconButton(
            onPressed: onBell,
            icon: const Icon(Icons.notifications_none, size: 22),
          ),
          GestureDetector(
            onTap: onProfile,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.grey.shade300,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: ClipOval(
                child: hasAvatar
                    ? Image.network(
                        avatarUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.person, size: 18),
                      )
                    : const Icon(Icons.person, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTabs extends StatelessWidget {
  final TabController controller;
  const _SegmentTabs({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 44,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFEDEDED),
          borderRadius: BorderRadius.circular(22),
        ),
        child: TabBar(
          controller: controller,
          padding: EdgeInsets.zero,
          labelPadding: EdgeInsets.zero,
          indicatorPadding: EdgeInsets.zero,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          indicator: BoxDecoration(
            color: const Color(0xFF2F5BFF),
            borderRadius: BorderRadius.circular(18),
          ),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.black54,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: const [
            Tab(text: 'My activity'),
            Tab(text: 'My community'),
          ],
        ),
      ),
    );
  }
}

class _MyActivityTab extends StatelessWidget {
  const _MyActivityTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        // Black banner (placeholder)
        Container(
          height: 72,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              // Tribe logo placeholder circle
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
              const Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Зөвхөн KAOS хэрэглэгчид',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 4),
                    Text(
                      '1 удаа активити үүсгэх боломж',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Blue checkmark image (your asset)
              Image.asset(
                'assets/Tribe verfication.png',
                width: 22,
                height: 22,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.verified, color: Color(0xFF2F5BFF)),
              ),

              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_forward, color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Placeholder header
        const Text(
          'Активити',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        // Placeholder list block: for now we just show a grey container
        Container(
          height: 520,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: const Center(
            child: Text(
              'TODO: Activity list UI (cards)\nNext step: bind to v_plan_feed + design cards',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}

class _MyCommunityTab extends StatelessWidget {
  const _MyCommunityTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        // Community banner image placeholder (your asset)
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            'assets/Frame 1000004211.png',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              height: 140,
              color: Colors.grey.shade300,
              alignment: Alignment.center,
              child: const Text('Missing asset: Frame 1000004211.png'),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Коммунити',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Container(
          height: 520,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: const Center(
            child: Text(
              'TODO: Community list UI (cards)\nNext step: bind to groups + membership',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}
