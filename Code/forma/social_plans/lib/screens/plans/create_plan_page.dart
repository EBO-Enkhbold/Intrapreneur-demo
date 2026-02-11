import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';

class CreatePlanPage extends StatefulWidget {
  final String? planId;
  final String? groupId;
  const CreatePlanPage({super.key, this.planId, this.groupId});

  @override
  State<CreatePlanPage> createState() => _CreatePlanPageState();
}

class _CreatePlanPageState extends State<CreatePlanPage> {
  final title = TextEditingController();
  final description = TextEditingController();
  final locationName = TextEditingController(text: 'Ulaanbaatar');

  DateTime start = DateTime.now().add(const Duration(hours: 2));
  bool saving = false;
  String? error;
  bool loadingPlan = false;
  String? existingCoverUrl;

  // Interests
  bool loadingInterests = true;
  List<Map<String, dynamic>> interests = [];
  final selected = <String>{}; // interests.id is uuid (string)

  // Optional cover image (plug in later)
  Uint8List? coverBytes;
  String? coverExt; // 'jpg' / 'png' etc.

  @override
  void initState() {
    super.initState();
    _loadInterests();
    if (widget.planId != null) {
      _loadPlan();
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    locationName.dispose();
    super.dispose();
  }

  Future<void> _loadInterests() async {
    setState(() {
      loadingInterests = true;
      error = null;
    });

    try {
      final rows = await supabase
          .from('interests')
          .select('id,name,category')
          .order('category')
          .order('name');

      setState(() {
        interests = List<Map<String, dynamic>>.from(rows as List);
        loadingInterests = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loadingInterests = false;
      });
    }
  }

  Future<void> _loadPlan() async {
    setState(() {
      loadingPlan = true;
      error = null;
    });

    try {
      final pid = widget.planId!;
      final plan = await supabase
          .from('plans')
          .select('id,title,description,location_name,start_time,cover_image')
          .eq('id', pid)
          .single();

      final pi = await supabase
          .from('plan_interests')
          .select('interest_id')
          .eq('plan_id', pid);

      final interestIds = (pi as List)
          .map((x) => (x['interest_id'] ?? '').toString())
          .where((x) => x.isNotEmpty)
          .toSet();

      final rawStart = (plan['start_time'] ?? '').toString();
      final parsed = DateTime.tryParse(rawStart);

      setState(() {
        title.text = (plan['title'] ?? '').toString();
        description.text = (plan['description'] ?? '').toString();
        locationName.text = (plan['location_name'] ?? '').toString();
        if (parsed != null) start = parsed.toLocal();
        existingCoverUrl = (plan['cover_image'] ?? '').toString();
        selected
          ..clear()
          ..addAll(interestIds);
        loadingPlan = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loadingPlan = false;
      });
    }
  }

  Future<void> pickStart() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: start,
    );
    if (date == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time == null) return;

    setState(() {
      start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> pickCover() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    final name = picked.name;
    String ext = 'jpg';
    final dot = name.lastIndexOf('.');
    if (dot >= 0 && dot < name.length - 1) {
      ext = name.substring(dot + 1).toLowerCase();
    }

    setState(() {
      coverBytes = bytes;
      coverExt = ext;
    });
  }

  String _contentTypeForExt(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  Future<String> _uploadCover(String planId) async {
    final ext = (coverExt ?? 'jpg').toLowerCase();
    final path = 'plans/$planId/cover.jpg';

    await supabase.storage.from('plan-images').uploadBinary(
          path,
          coverBytes!,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _contentTypeForExt(ext),
          ),
        );

    return supabase.storage.from('plan-images').getPublicUrl(path);
  }

  Future<void> save() async {
    setState(() => error = null);

    final t = title.text.trim();
    if (t.isEmpty) {
      setState(() => error = 'Title required');
      return;
    }
    if (locationName.text.trim().isEmpty) {
      setState(() => error = 'Location required');
      return;
    }
    if (selected.isEmpty) {
      setState(() => error = 'Pick at least 1 interest');
      return;
    }
    if (widget.planId == null && coverBytes == null) {
      setState(() => error = 'Please add a cover photo');
      return;
    }
    if (widget.planId != null &&
        (existingCoverUrl == null || existingCoverUrl!.trim().isEmpty) &&
        coverBytes == null) {
      setState(() => error = 'Please add a cover photo');
      return;
    }

    setState(() => saving = true);

    try {
      final uid = supabase.auth.currentUser!.id;
      String planId;

      if (widget.planId == null) {
        final inserted = await supabase
            .from('plans')
            .insert({
              'creator_id': uid,
              'title': t,
              'description': description.text.trim(),
              'cover_image': null,
              'location_name': locationName.text.trim(),
              'start_time': start.toUtc().toIso8601String(),
              'end_time': start.add(const Duration(hours: 2)).toUtc().toIso8601String(),
              'visibility': widget.groupId == null ? 'public' : 'group',
              'status': 'active',
            })
            .select('id')
            .single();

        planId = inserted['id'] as String;
        String coverUrl;
        try {
          coverUrl = await _uploadCover(planId);
        } catch (e) {
          await supabase.from('plans').delete().eq('id', planId);
          rethrow;
        }

        await supabase
            .from('plans')
            .update({'cover_image': coverUrl})
            .eq('id', planId);

        // Add creator as attendee
        await supabase.from('plan_attendees').upsert({
          'plan_id': planId,
          'user_id': uid,
          'role': 'creator',
        });

        if (widget.groupId != null) {
          await supabase.from('group_plans').insert({
            'group_id': widget.groupId,
            'plan_id': planId,
          });
        }
      } else {
        planId = widget.planId!;

        final updates = <String, dynamic>{
          'title': t,
          'description': description.text.trim(),
          'location_name': locationName.text.trim(),
          'start_time': start.toUtc().toIso8601String(),
          'end_time': start.add(const Duration(hours: 2)).toUtc().toIso8601String(),
        };

        if (coverBytes != null) {
          final coverUrl = await _uploadCover(planId);
          updates['cover_image'] = coverUrl;
          existingCoverUrl = coverUrl;
        }

        await supabase.from('plans').update(updates).eq('id', planId);
      }

      // Replace plan interests
      await supabase.from('plan_interests').delete().eq('plan_id', planId);
      final pi = selected.map((iid) => {'plan_id': planId, 'interest_id': iid}).toList();
      await supabase.from('plan_interests').insert(pi);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      debugPrint('POSTGREST code=${e.code}');
      debugPrint('POSTGREST message=${e.message}');
      debugPrint('POSTGREST details=${e.details}');
      debugPrint('POSTGREST hint=${e.hint}');
      setState(() => error = '${e.code}: ${e.message}\n${e.details ?? ''}');
    } catch (e) {
      debugPrint('UNKNOWN error: $e');
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomPadding = MediaQuery.of(context).padding.bottom + kBottomNavigationBarHeight + 16;

    if (loadingPlan) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: AppBar(
        title: Text(widget.planId == null ? 'Create activity' : 'Edit activity'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPadding),
          children: [
            // Progress indicator (cosmetic)
            const _ProgressPill(on: true),
            const SizedBox(height: 18),

            Text(
              widget.planId == null ? 'Create an activity' : 'Edit activity',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Add the basics so people nearby can discover and join.',
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black54),
            ),
            const SizedBox(height: 16),

            if (error != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withOpacity(0.25)),
                ),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),

            _SectionCard(
              title: "What's the name of your activity?",
              subtitle: 'Choose a name that clearly describes what people will do.',
              child: TextField(
                controller: title,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'e.g. Boardgames night in UB',
                  border: OutlineInputBorder(),
                ),
              ),
            ),

            const SizedBox(height: 12),

            _SectionCard(
              title: 'Add a cover photo',
              subtitle: 'Required. This will show on the home feed and details page.',
              child: InkWell(
                onTap: saving ? null : pickCover,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 160,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: coverBytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.memory(
                            coverBytes!,
                            fit: BoxFit.cover,
                            width: double.infinity,
                          ),
                        )
                      : (existingCoverUrl != null &&
                              existingCoverUrl!.trim().isNotEmpty)
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.network(
                                existingCoverUrl!,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                errorBuilder: (_, __, ___) => Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: const [
                                    Icon(Icons.add_a_photo, color: Color(0xFF6B7280)),
                                    SizedBox(height: 8),
                                    Text(
                                      'Tap to upload a photo',
                                      style: TextStyle(color: Color(0xFF6B7280)),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Icon(Icons.add_a_photo, color: Color(0xFF6B7280)),
                                SizedBox(height: 8),
                                Text(
                                  'Tap to upload a photo',
                                  style: TextStyle(color: Color(0xFF6B7280)),
                                ),
                              ],
                            ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            _SectionCard(
              title: 'Where will your group be located?',
              subtitle: 'Use a city or a place name for the demo.',
              child: TextField(
                controller: locationName,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'Location',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
            ),

            const SizedBox(height: 12),

            _SectionCard(
              title: 'When does it start?',
              subtitle: 'Pick a date and time.',
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Text(
                        start.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: saving ? null : pickStart,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Pick'),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            _SectionCard(
              title: 'What is it about?',
              subtitle: 'Select at least 1 topic so we can show it to the right people.',
              child: loadingInterests
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _InterestChips(
                      interests: interests,
                      selected: selected,
                      saving: saving,
                      onToggle: (id) {
                        setState(() {
                          if (selected.contains(id)) {
                            selected.remove(id);
                          } else {
                            selected.add(id);
                          }
                        });
                      },
                    ),
            ),

            const SizedBox(height: 12),

            _SectionCard(
              title: 'How would you describe your activity?',
              subtitle: 'People will see this before they join.',
              child: TextField(
                controller: description,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: 'Write a short description...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),

            const SizedBox(height: 18),

            SizedBox(
              height: 52,
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : save,
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.planId == null ? 'Create activity' : 'Save changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressPill extends StatelessWidget {
  final bool on;
  const _ProgressPill({required this.on});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: on ? const Color(0xFF2F5BFF) : const Color(0xFFD0D0D0),
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: Colors.black54)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _InterestChips extends StatelessWidget {
  final List<Map<String, dynamic>> interests;
  final Set<String> selected;
  final bool saving;
  final void Function(String id) onToggle;

  const _InterestChips({
    required this.interests,
    required this.selected,
    required this.saving,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    // Simple Wrap of FilterChips for now
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: interests.map((it) {
        final id = it['id'].toString();
        final name = (it['name'] ?? '').toString();
        final isOn = selected.contains(id);

        return FilterChip(
          label: Text(name),
          selected: isOn,
          onSelected: saving ? null : (_) => onToggle(id),
          showCheckmark: false,
        );
      }).toList(),
    );
  }
}
