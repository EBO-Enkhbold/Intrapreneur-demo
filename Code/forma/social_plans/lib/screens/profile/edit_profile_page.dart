import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase.dart';
import 'edit_interests_page.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  static const avatarBucket = 'avatars';

  final displayName = TextEditingController();
  final bio = TextEditingController();
  final lookingFor = <String>{};
  static const lookingOptions = [
    'Dance',
    'Boardgame',
    'Card game',
    'Bowling',
    'Beer',
  ];

  bool loading = true;
  bool saving = false;
  String? error;

  String? avatarUrl;
  Uint8List? newAvatarBytes;
  String? newAvatarExt;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;
      final profile = await supabase
          .from('profiles')
          .select('display_name,avatar_url,bio,looking_for')
          .eq('id', uid)
          .maybeSingle();

      displayName.text = (profile?['display_name'] ?? '').toString();
      bio.text = (profile?['bio'] ?? '').toString();
      avatarUrl = (profile?['avatar_url'] ?? '').toString();
      final rawLooking = profile?['looking_for'];
      final values = <String>[];
      if (rawLooking is List) {
        values.addAll(rawLooking.map((e) => e.toString()));
      } else if (rawLooking is String) {
        values.addAll(rawLooking.split(',').map((e) => e.trim()));
      }
      lookingFor
        ..clear()
        ..addAll(values.where((e) => e.trim().isNotEmpty));

      setState(() => loading = false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> pickAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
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
      newAvatarBytes = bytes;
      newAvatarExt = ext;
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

  Future<String?> uploadAvatar(String uid) async {
    if (newAvatarBytes == null) return null;
    final ext = newAvatarExt ?? 'jpg';
    final filePath = '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';

    debugPrint('avatarBucket=$avatarBucket, filePath=$filePath');
    await supabase.storage.from(avatarBucket).uploadBinary(
          filePath,
          newAvatarBytes!,
          fileOptions: FileOptions(
            contentType: _contentTypeForExt(ext),
            upsert: true,
          ),
        );

    return supabase.storage.from(avatarBucket).getPublicUrl(filePath);
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      String? newUrl;
      if (newAvatarBytes != null) {
        newUrl = await uploadAvatar(uid);
      }

      final updates = <String, dynamic>{
        'display_name': displayName.text.trim(),
        'bio': bio.text.trim(),
        'looking_for': lookingFor.toList(),
      };
      if (newUrl != null) {
        updates['avatar_url'] = newUrl;
      }

      final updated = await supabase
          .from('profiles')
          .update(updates)
          .eq('id', uid)
          .select('id,username,display_name,avatar_url,bio')
          .single();

      if (!mounted) return;
      Navigator.of(context).pop(Map<String, dynamic>.from(updated));
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    displayName.dispose();
    bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        actions: [
          TextButton(
            onPressed: saving ? null : save,
            child: saving
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (error != null) ...[
                Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 12),
              ],
              Center(
                child: Stack(
                  children: [
                    ClipOval(
                      child: Container(
                        height: 96,
                        width: 96,
                        color: Colors.grey.shade200,
                        child: newAvatarBytes != null
                            ? Image.memory(newAvatarBytes!, fit: BoxFit.cover)
                            : (avatarUrl != null && avatarUrl!.trim().isNotEmpty)
                                ? Image.network(avatarUrl!, fit: BoxFit.cover)
                                : const Icon(Icons.person, size: 48, color: Colors.white),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Material(
                        color: const Color(0xFF2F66FF),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: pickAvatar,

                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(Icons.camera_alt, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: displayName,
                decoration: const InputDecoration(
                  labelText: 'Display name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bio,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'About me',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                "I'm looking to",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: lookingOptions.map((label) {
                  final isOn = lookingFor.contains(label);
                  return FilterChip(
                    label: Text(label),
                    selected: isOn,
                    onSelected: saving
                        ? null
                        : (v) {
                            setState(() {
                              if (v) {
                                lookingFor.add(label);
                              } else {
                                lookingFor.remove(label);
                              }
                            });
                          },
                    showCheckmark: false,
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Interests',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () async {
                    final changed = await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const EditInterestsPage()),
                    );
                    if (changed == true) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Interests updated')),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Edit interests'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Keep it short, like a Twitter bio.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
