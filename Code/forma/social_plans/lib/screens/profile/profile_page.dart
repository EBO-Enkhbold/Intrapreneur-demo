import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/supabase.dart';
import 'edit_profile_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool loading = true;
  String? error;

  Map<String, dynamic>? profile;
  List<String> interests = [];

  int activityCount = 0;
  int communityCount = 0;
  int goingCount = 0;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        throw Exception('No session. Please log in again.');
      }
      final uid = user.id;

      // Profile
      final p = await supabase
          .from('profiles')
          .select('id,username,display_name,avatar_url,bio')
          .eq('id', uid)
          .maybeSingle();

      // Interests (user_interests -> interests)
      final ui = await supabase
          .from('user_interests')
          .select('interest_id')
          .eq('user_id', uid);

      final interestIds = (ui as List)
          .map((x) => (x['interest_id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toList();

      List<String> interestNames = [];
      if (interestIds.isNotEmpty) {
        final it = await supabase
            .from('interests')
            .select('id,name')
            .inFilter('id', interestIds);

        final rows = List<Map<String, dynamic>>.from(it as List);
        // keep stable ordering by name for now
        rows.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
        interestNames = rows.map((r) => (r['name'] ?? '').toString()).toList();
      }

      // Counts (demo-friendly approximations)
      // Activity = plans created by user
      final plans = await supabase
          .from('plans')
          .select('id')
          .eq('creator_id', uid);

      // Community = groups owned by user
      final groups = await supabase
          .from('groups')
          .select('id')
          .eq('owner_id', uid);

      // Going = plan_attendees where user is attendee/creator
      final going = await supabase
          .from('plan_attendees')
          .select('plan_id')
          .eq('user_id', uid);

      setState(() {
        profile = p == null ? null : Map<String, dynamic>.from(p);
        interests = interestNames;

        activityCount = (plans as List).length;
        communityCount = (groups as List).length;
        goingCount = (going as List).length;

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

  String _safeName() {
    final dn = (profile?['display_name'] ?? '').toString().trim();
    final un = (profile?['username'] ?? '').toString().trim();
    if (dn.isNotEmpty) return dn;
    if (un.isNotEmpty) return un;
    return 'User';
  }

  String _safeBio() {
    final b = (profile?['bio'] ?? '').toString().trim();
    if (b.isNotEmpty) return b;
    return '';
  }

  List<String> _safeLookingFor() {
    final raw = profile?['looking_for'];
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    if (raw is String) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [];
  }

  String? _lookingToIcon(String label) {
    final key = label.toLowerCase().trim();
    switch (key) {
      case 'dance':
        return 'assets/painting.png';
      case 'boardgame':
      case 'board game':
        return 'assets/dice.png';
      case 'card game':
        return 'assets/card-game.png';
      case 'bowling':
        return 'assets/bowling.png';
      case 'beer':
        return 'assets/beer.png';
      default:
        return null;
    }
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
        appBar: AppBar(title: const Text('Profile')),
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

    final name = _safeName();
    final bio = (profile?['bio'] ?? '').toString().trim();
    final hasBio = bio.isNotEmpty;
    final lookingTo = _safeLookingFor();
    final lookingToChips = lookingTo.isNotEmpty
        ? lookingTo
        : const ['Dance', 'Boardgame', 'Bowling'];
    final interestChips = interests.isNotEmpty
        ? interests
        : const ['Dance and Movement', 'Fun Times', 'Social Networking'];
    final bottomPad = MediaQuery.of(context).padding.bottom + 96;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF2B2B2B),
        body: SafeArea(
          bottom: false,
          child: Stack(
            fit: StackFit.expand,
            children: [
            // Top image/cover area
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 360,
              child: _CoverImage(url: profile?['avatar_url']?.toString() ?? ''),
            ),

            // Top buttons overlay
            Positioned(
              top: 14,
              left: 14,
              child: _CircleIconButton(
                icon: Icons.arrow_back,
                filled: true,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: Row(
                children: [
                  _CircleIconButton(
                    icon: Icons.edit,
                    filled: false,
                    onTap: () async {
                      final result = await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const EditProfilePage(),
                        ),
                      );
                      if (!mounted) return;
                      if (result is Map<String, dynamic>) {
                        setState(() {
                          profile = {
                            ...?profile,
                            ...result,
                          };
                        });
                      }
                      await load();
                    },
                  ),
                  const SizedBox(width: 10),
                  _CircleIconButton(
                    icon: Icons.settings,
                    filled: false,
                    onTap: () {
                      // TODO: later open settings page
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Settings (coming soon)')),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Bottom dark panel
            Positioned.fill(
              top: 300,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFF2B2B2B),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 72, 16, 20 + bottomPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name (optional, not in your screenshot header, but nice)
                      Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 18),

                      const Text(
                        "I'm looking to",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Select why you're on Tribe",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.65),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: lookingToChips.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final label = lookingToChips[i];
                            return _PillChip(
                              label: label,
                              iconAsset: _lookingToIcon(label),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 22),
                      Row(
                        children: [
                          const Text(
                            'Interests',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: interestChips.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final label = interestChips[i];
                            return _PillChip(label: label);
                          },
                        ),
                      ),

                      const SizedBox(height: 22),
                      const Text(
                        'About me',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        hasBio ? bio : 'Tell people a bit about you...',
                        style: TextStyle(
                          color: Colors.white.withOpacity(hasBio ? 0.7 : 0.45),
                          fontSize: 13,
                          height: 1.35,
                          fontStyle: hasBio ? FontStyle.normal : FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Floating stats bar
            Positioned(
              top: 300 - 34,
              left: 18,
              right: 18,
              child: Container(
                height: 72,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3A),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatBlock(value: activityCount.toString(), label: 'Activity'),
                    _StatBlock(value: communityCount.toString(), label: 'Community'),
                    _StatBlock(value: goingCount.toString(), label: 'Going'),
                  ],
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

// ===== Helpers / Widgets =====
class _CoverImage extends StatelessWidget {
  final String url;
  const _CoverImage({required this.url});

  @override
  Widget build(BuildContext context) {
    // If you have a real "cover photo" later, replace this.
    // For now: use avatar_url as a fullscreen header image if present.
    if (url.trim().isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      color: Colors.grey.shade300,
      child: const Center(
        child: Icon(Icons.person, size: 86, color: Colors.white),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  const _CircleIconButton({
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = filled ? const Color(0xFF2F66FF) : Colors.white;
    final fg = filled ? Colors.white : Colors.black;

    return SizedBox(
      height: 44,
      width: 44,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(icon, color: fg),
        ),
      ),
    );
  }
}

class _StatBlock extends StatelessWidget {
  final String value;
  final String label;

  const _StatBlock({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.65),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PillChip extends StatelessWidget {
  final String label;
  final String? iconAsset;

  const _PillChip({required this.label, this.iconAsset});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white.withOpacity(0.25), width: 1),
        borderRadius: BorderRadius.circular(999),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconAsset != null) ...[
            Container(
              height: 18,
              width: 18,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              padding: const EdgeInsets.all(2),
              child: Image.asset(
                iconAsset!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.star, size: 12, color: Colors.white70),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

