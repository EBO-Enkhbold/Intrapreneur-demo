import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';

class CreateCommunityPage extends StatefulWidget {
  const CreateCommunityPage({super.key});

  @override
  State<CreateCommunityPage> createState() => _CreateCommunityPageState();
}

class _CreateCommunityPageState extends State<CreateCommunityPage> {
  static const groupImageBucket = 'group-images';

  final name = TextEditingController();
  final description = TextEditingController();

  bool isPrivate = true;
  int maxMembers = 10; // default 5-10 range (we start at 10)

  bool loadingTags = true;
  bool saving = false;
  String? error;

  List<Map<String, dynamic>> interests = [];
  final Set<String> selectedInterestIds = {}; // interest.id is uuid -> String
  Uint8List? coverBytes;
  String? coverExt;

  @override
  void initState() {
    super.initState();
    _loadInterests();
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> _loadInterests() async {
    setState(() {
      loadingTags = true;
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
        loadingTags = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loadingTags = false;
      });
    }
  }

  Future<void> create() async {
    setState(() => error = null);

    final n = name.text.trim();
    final d = description.text.trim();

    if (n.isEmpty) {
      setState(() => error = 'Community name required');
      return;
    }
    if (coverBytes == null) {
      setState(() => error = 'Please add a cover photo');
      return;
    }

    // tags optional, but recommended
    // if you want to enforce at least 1 tag, uncomment:
    // if (selectedInterestIds.isEmpty) {
    //   setState(() => error = 'Pick at least 1 tag');
    //   return;
    // }

    if (maxMembers < 5) maxMembers = 5;

    setState(() => saving = true);

    try {
      // 1) Create group using your RPC (RLS-safe)
      final groupId = await supabase.rpc(
        'create_group',
        params: {'p_name': n, 'p_is_private': isPrivate},
      );

      final gid = groupId.toString();

      // 2) Update extra fields on groups (description + max_members)
      // NOTE: This requires your groups UPDATE policy to allow owner to update.
      final updates = <String, dynamic>{
        'description': d.isEmpty ? null : d,
        'max_members': maxMembers, // if your table doesn't have this column, remove this line
      };

      String? coverUrl;
      try {
        coverUrl = await _uploadCover(gid);
      } catch (e) {
        // Best-effort cleanup if upload fails
        await supabase.from('groups').delete().eq('id', gid);
        rethrow;
      }
      if (coverUrl != null) {
        updates['cover_image'] = coverUrl;
      }

      // If max_members column doesn't exist, remove it:
      // updates.remove('max_members');

      await supabase.from('groups').update(updates).eq('id', gid);

      // 3) Insert tags into group_interests
      if (selectedInterestIds.isNotEmpty) {
        final tagRows = selectedInterestIds
            .map((iid) => {'group_id': gid, 'interest_id': iid})
            .toList();

        await supabase.from('group_interests').insert(tagRows);
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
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

  Future<String?> _uploadCover(String groupId) async {
    if (coverBytes == null) return null;
    final ext = (coverExt ?? 'jpg').toLowerCase();
    final path = 'groups/$groupId/cover.jpg';

    await supabase.storage.from(groupImageBucket).uploadBinary(
          path,
          coverBytes!,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _contentTypeForExt(ext),
          ),
        );

    return supabase.storage.from(groupImageBucket).getPublicUrl(path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Create community')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Name
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Community name',
                  hintText: 'e.g. Hiking in UB',
                ),
              ),
              const SizedBox(height: 12),

              // Description
              TextField(
                controller: description,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'About',
                  hintText: 'What is this community about?',
                ),
              ),
            const SizedBox(height: 12),

              // Cover photo
              InkWell(
                onTap: saving ? null : pickCover,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 160,
                  width: double.infinity,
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
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.add_a_photo, color: Color(0xFF6B7280)),
                            SizedBox(height: 8),
                            Text(
                              'Tap to upload a cover photo',
                              style: TextStyle(color: Color(0xFF6B7280)),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 12),

              // Privacy
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SwitchListTile(
                  value: isPrivate,
                  onChanged: saving ? null : (v) => setState(() => isPrivate = v),
                  title: Text(isPrivate ? 'Private community' : 'Public community'),
                  subtitle: Text(
                    isPrivate
                        ? 'Only invited members can see it'
                        : 'Anyone can discover and join',
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Max members
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Max members',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Slider(
                            value: maxMembers.toDouble(),
                            min: 5,
                            max: 50,
                            divisions: 45,
                            onChanged: saving
                                ? null
                                : (v) => setState(() => maxMembers = v.round()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 56,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$maxMembers',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'Tip: for demo keep 5–10 for “small tribe” feel',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Tags
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Tags (hobbies)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 8),

              if (loadingTags)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                )
              else
                Expanded(
                  child: GridView.builder(
                    itemCount: interests.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 2.2,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemBuilder: (_, i) {
                      final it = interests[i];
                      final id = (it['id'] ?? '').toString();
                      final label = (it['name'] ?? '').toString();
                      final isOn = selectedInterestIds.contains(id);

                      return InkWell(
                        onTap: saving
                            ? null
                            : () {
                                setState(() {
                                  if (isOn) {
                                    selectedInterestIds.remove(id);
                                  } else {
                                    selectedInterestIds.add(id);
                                  }
                                });
                              },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: isOn ? const Color(0xFF2F66FF) : const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isOn ? Colors.white : const Color(0xFF111827),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!, style: const TextStyle(color: Colors.red)),
                ),

              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: saving ? null : create,
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(),
                        )
                      : const Text('Create'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
