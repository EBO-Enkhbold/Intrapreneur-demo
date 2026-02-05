import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  runApp(const MyApp());
}

final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Social Plans',
      theme: ThemeData(useMaterial3: true),
      home: const AuthGate(),
    );
  }
}

/// Decides: SignIn vs app flow
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = supabase.auth.currentSession;
        if (session == null) return const SignInPage();
        return const BootstrapPage();
      },
    );
  }
}

/// Email sign in/up (hackathon-friendly)
class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool loading = false;
  String? error;

  Future<void> signIn() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await supabase.auth.signInWithPassword(
        email: email.text.trim(),
        password: pass.text,
      );
    } on AuthException catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> signUp() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await supabase.auth.signUp(email: email.text.trim(), password: pass.text);
      // Tip: disable email confirmations in Supabase Auth settings for hackathon.
    } on AuthException catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            TextField(
              controller: pass,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
            ),
            const SizedBox(height: 12),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: loading ? null : signIn,
                    child: loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(),
                          )
                        : const Text('Sign in'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: loading ? null : signUp,
                    child: const Text('Sign up'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// After auth: decides onboarding vs home
class BootstrapPage extends StatefulWidget {
  const BootstrapPage({super.key});
  @override
  State<BootstrapPage> createState() => _BootstrapPageState();
}

class _BootstrapPageState extends State<BootstrapPage> {
  bool loading = true;
  bool onboarded = false;
  String? error;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      // Ensure profile row exists (hackathon-stable)
      await supabase.from('profiles').upsert({'id': uid});

      final profile = await supabase
          .from('profiles')
          .select('username')
          .eq('id', uid)
          .maybeSingle();

      final interests = await supabase
          .from('user_interests')
          .select('interest_id')
          .eq('user_id', uid);

      final hasUsername =
          (profile?['username'] as String?)?.trim().isNotEmpty == true;
      final hasInterests = (interests as List).isNotEmpty;

      setState(() {
        onboarded = hasUsername && hasInterests;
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
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: load, child: const Text('Retry')),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => supabase.auth.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      );
    }

    return onboarded ? const HomeFeedPage() : const OnboardingPage();
  }
}

/// Onboarding: username + interest grid
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.parse(v.toString());
  }

  final username = TextEditingController();
  List<Map<String, dynamic>> allInterests = [];
  final selected = <String>{};
  bool loading = true;
  bool saving = false;
  String? error;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final rows = await supabase
          .from('interests')
          .select('id,name,icon,category')
          .order('category')
          .order('name');

      setState(() {
        allInterests = List<Map<String, dynamic>>.from(rows as List);
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> save() async {
    setState(() => error = null);

    final u = username.text.trim();
    if (u.isEmpty) {
      setState(() => error = 'Username required');
      return;
    }
    if (selected.isEmpty) {
      setState(() => error = 'Pick at least 1 interest');
      return;
    }

    setState(() => saving = true);

    try {
      final uid = supabase.auth.currentUser!.id;

      // 1) Update profile
      String candidate = u;
      for (int i = 0; i < 5; i++) {
        try {
          await supabase
              .from('profiles')
              .update({'username': candidate, 'display_name': candidate})
              .eq('id', uid);
          break; // success
        } on PostgrestException catch (e) {
          if (e.code == '23505') {
            candidate = '${u}${DateTime.now().millisecondsSinceEpoch % 10000}';
            continue;
          }
          rethrow;
        }
      }

      // 2) Replace interests
      await supabase.from('user_interests').delete().eq('user_id', uid);

      final inserts = selected
          .map((iid) => {'user_id': uid, 'interest_id': iid})
          .toList();
      await supabase.from('user_interests').insert(inserts);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeFeedPage()),
      );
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
    username.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (error != null && allInterests.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Onboarding')),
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

    return Scaffold(
      appBar: AppBar(title: const Text('Pick your interests')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: username,
              decoration: const InputDecoration(
                labelText: 'Username',
                helperText: 'This will be public',
              ),
            ),
            const SizedBox(height: 12),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 1.1,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: allInterests.length,
                itemBuilder: (_, i) {
                  final it = allInterests[i];
                  final id = it['id'].toString();
                  final name = it['name'] as String;
                  final isOn = selected.contains(id);

                  return InkWell(
                    onTap: saving
                        ? null
                        : () {
                            setState(() {
                              if (isOn) {
                                selected.remove(id);
                              } else {
                                selected.add(id);
                              }
                            });
                          },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          width: 2,
                          color: isOn ? Colors.blue : Colors.grey.shade300,
                        ),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Center(
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : save,
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(),
                      )
                    : const Text('Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeFeedPage extends StatefulWidget {
  const HomeFeedPage({super.key});

  @override
  State<HomeFeedPage> createState() => _HomeFeedPageState();
}

class _HomeFeedPageState extends State<HomeFeedPage> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> plans = [];

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final rows = await supabase
          .from('v_plan_feed')
          .select('id,title,location_name,start_time,match_count')
          .order('match_count', ascending: false)
          .order('start_time', ascending: true)
          .limit(50);

      setState(() {
        plans = List<Map<String, dynamic>>.from(rows as List);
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plans'),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const GroupsPage()));
            },
            icon: const Icon(Icons.groups),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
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
            )
          : plans.isEmpty
          ? const Center(
              child: Text('No public plans yet. Create the first one!'),
            )
          : ListView.separated(
              itemCount: plans.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = plans[i];
                final mc = p['match_count'] ?? 0;

                return ListTile(
                  title: Text(p['title'] ?? ''),
                  subtitle: Text(
                    '${p['location_name'] ?? 'Unknown location'} • '
                    '${p['start_time'] ?? ''}'
                    '${mc > 0 ? ' • matches: $mc' : ''}',
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            PlanDetailPage(planId: p['id'] as String),
                      ),
                    );
                  },
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CreatePlanPage()));
          load();
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class CreatePlanPage extends StatefulWidget {
  const CreatePlanPage({super.key});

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

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    locationName.dispose();
    super.dispose();
  }

  Future<void> create() async {
    setState(() => error = null);
    final t = title.text.trim();
    if (t.isEmpty) {
      setState(() => error = 'Title required');
      return;
    }

    setState(() => saving = true);
    try {
      final uid = supabase.auth.currentUser!.id;

      final inserted = await supabase
          .from('plans')
          .insert({
            'creator_id': uid,
            'title': t,
            'description': description.text.trim(),
            'location_name': locationName.text.trim(),
            'start_time': start.toUtc().toIso8601String(),
            'end_time': start
                .add(const Duration(hours: 2))
                .toUtc()
                .toIso8601String(),
            'visibility': 'public',
            'status': 'active',
          })
          .select('id')
          .single();

      final planId = inserted['id'] as String;

      // Add creator as attendee (role=creator)
      await supabase.from('plan_attendees').upsert({
        'plan_id': planId,
        'user_id': uid,
        'role': 'creator',
      });

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create plan')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: description,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            TextField(
              controller: locationName,
              decoration: const InputDecoration(labelText: 'Location name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Start: ${start.toString()}')),
                TextButton(
                  onPressed: saving ? null : pickStart,
                  child: const Text('Pick'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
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
    );
  }
}

class PlanDetailPage extends StatefulWidget {
  final String planId;
  const PlanDetailPage({super.key, required this.planId});

  @override
  State<PlanDetailPage> createState() => _PlanDetailPageState();
}

class _PlanDetailPageState extends State<PlanDetailPage> {
  bool loading = true;
  String? error;

  Map<String, dynamic>? plan;
  List<Map<String, dynamic>> attendees = [];
  bool isAttendee = false;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      final p = await supabase
          .from('plans')
          .select(
            'id,title,description,location_name,start_time,creator_id,visibility,status',
          )
          .eq('id', widget.planId)
          .single();

      final a = await supabase
          .from('plan_attendees')
          .select('user_id,role,joined_at')
          .eq('plan_id', widget.planId)
          .order('joined_at', ascending: true);

      final aList = List<Map<String, dynamic>>.from(a as List);
      final joined = aList.any((x) => x['user_id'] == uid);

      setState(() {
        plan = Map<String, dynamic>.from(p);
        attendees = aList;
        isAttendee = joined;
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> join() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      await supabase.from('plan_attendees').upsert({
        'plan_id': widget.planId,
        'user_id': uid,
        'role': 'attendee',
      });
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
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(title: const Text('Plan')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: error != null
            ? Column(
                children: [
                  Text(error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: load, child: const Text('Retry')),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan?['title'] ?? '',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(plan?['location_name'] ?? 'Unknown location'),
                  const SizedBox(height: 6),
                  Text('Start: ${plan?['start_time'] ?? ''}'),
                  const SizedBox(height: 12),
                  Text(plan?['description'] ?? ''),
                  const SizedBox(height: 16),
                  Text(
                    'Attendees (${attendees.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: attendees.length,
                      itemBuilder: (_, i) {
                        final a = attendees[i];
                        return ListTile(
                          dense: true,
                          title: Text(a['user_id']),
                          subtitle: Text(a['role'] ?? ''),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isAttendee ? null : join,
                          child: const Text('Join'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isAttendee ? leave : null,
                          child: const Text('Leave'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isAttendee
                          ? () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ChatPage(planId: widget.planId),
                                ),
                              );
                            }
                          : null,
                      child: const Text('Open chat'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  final String planId;
  const ChatPage({super.key, required this.planId});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> messages = [];
  final text = TextEditingController();
  bool sending = false;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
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
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> send() async {
    final msg = text.text.trim();
    if (msg.isEmpty) return;

    setState(() => sending = true);
    try {
      final uid = supabase.auth.currentUser!.id;
      await supabase.from('plan_messages').insert({
        'plan_id': widget.planId,
        'user_id': uid,
        'message': msg,
      });
      text.clear();
      await load();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                ? Center(
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                : ListView.builder(
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final m = messages[i];
                      return ListTile(
                        title: Text(m['message'] ?? ''),
                        subtitle: Text(m['user_id'] ?? ''),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    decoration: const InputDecoration(
                      hintText: 'Message…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: sending ? null : send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> groups = [];

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await supabase
          .from('groups')
          .select('id,name,owner_id,is_private,created_at')
          .order('created_at', ascending: false);
      setState(() {
        groups = List<Map<String, dynamic>>.from(rows as List);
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups'),
        actions: [
          IconButton(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CreateGroupPage()),
              );
              load();
            },
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            )
          : groups.isEmpty
          ? const Center(child: Text('No groups yet. Create one!'))
          : ListView.separated(
              itemCount: groups.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final g = groups[i];
                return ListTile(
                  title: Text(g['name'] ?? ''),
                  subtitle: Text(
                    (g['is_private'] == true) ? 'Private' : 'Public',
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            GroupDetailPage(groupId: g['id'] as String),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({super.key});

  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final name = TextEditingController();
  bool isPrivate = true;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> create() async {
    debugPrint('---------   session=${supabase.auth.currentSession}');
    debugPrint('---------   user=${supabase.auth.currentUser}');

    setState(() => error = null);
    final n = name.text.trim();
    if (n.isEmpty) {
      setState(() => error = 'Group name required');
      return;
    }

    setState(() => saving = true);
    try {
      final uid = supabase.auth.currentUser!.id;
      debugPrint('----------   uid=${supabase.auth.currentUser?.id}');

      final payload = {'name': n, 'is_private': isPrivate};
      debugPrint('----------    groups insert payload=$payload');

      // owner_id is set automatically by DB default (auth.uid())
      final g = await supabase
          .from('groups')
          .insert({'name': n, 'is_private': isPrivate})
          .select('id')
          .single();

      final groupId = g['id'] as String;

      // ensure owner is a member
      await supabase.from('group_members').upsert({
        'group_id': groupId,
        'user_id': uid,
        'role': 'owner',
      });

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create group')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Group name'),
            ),
            SwitchListTile(
              value: isPrivate,
              onChanged: saving ? null : (v) => setState(() => isPrivate = v),
              title: const Text('Private group'),
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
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
    );
  }
}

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
  List<Map<String, dynamic>> members = [];
  List<Map<String, dynamic>> plans = [];

  bool isOwner = false;

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uid = supabase.auth.currentUser!.id;

      final g = await supabase
          .from('groups')
          .select('id,name,owner_id,is_private,created_at')
          .eq('id', widget.groupId)
          .single();

      final m = await supabase
          .from('group_members')
          .select('user_id,role,created_at')
          .eq('group_id', widget.groupId)
          .order('created_at', ascending: true);

      final gp = await supabase
          .from('group_plans')
          .select('plan_id,created_at')
          .eq('group_id', widget.groupId)
          .order('created_at', ascending: false);

      // fetch plan details for those plan_ids
      final planIds = (gp as List).map((x) => x['plan_id'] as String).toList();
      List<Map<String, dynamic>> planRows = [];
      if (planIds.isNotEmpty) {
        final pr = await supabase
            .from('plans')
            .select('id,title,location_name,start_time,status,visibility')
            .inFilter('id', planIds);
        planRows = List<Map<String, dynamic>>.from(pr as List);
        // keep order same as group_plans list
        planRows.sort(
          (a, b) =>
              planIds.indexOf(a['id']).compareTo(planIds.indexOf(b['id'])),
        );
      }

      setState(() {
        group = Map<String, dynamic>.from(g);
        members = List<Map<String, dynamic>>.from(m as List);
        plans = planRows;
        isOwner = (g['owner_id'] as String) == uid;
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
  Widget build(BuildContext context) {
    if (loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: Text(group?['name'] ?? 'Group'),
        actions: [
          if (isOwner)
            IconButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => InviteToGroupPage(groupId: widget.groupId),
                  ),
                );
                load();
              },
              icon: const Icon(Icons.person_add),
            ),
          if (isOwner)
            IconButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        CreateGroupPlanPage(groupId: widget.groupId),
                  ),
                );
                load();
              },
              icon: const Icon(Icons.add_box),
            ),
        ],
      ),
      body: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Members (${members.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 120,
                    child: ListView.builder(
                      itemCount: members.length,
                      itemBuilder: (_, i) {
                        final m = members[i];
                        return ListTile(
                          dense: true,
                          title: Text(m['user_id']),
                          subtitle: Text(m['role'] ?? ''),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Group plans (${plans.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: plans.isEmpty
                        ? const Center(child: Text('No group plans yet.'))
                        : ListView.separated(
                            itemCount: plans.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final p = plans[i];
                              return ListTile(
                                title: Text(p['title'] ?? ''),
                                subtitle: Text(
                                  '${p['location_name'] ?? ''} • ${p['start_time'] ?? ''}',
                                ),
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => PlanDetailPage(
                                        planId: p['id'] as String,
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

class InviteToGroupPage extends StatefulWidget {
  final String groupId;
  const InviteToGroupPage({super.key, required this.groupId});

  @override
  State<InviteToGroupPage> createState() => _InviteToGroupPageState();
}

class _InviteToGroupPageState extends State<InviteToGroupPage> {
  final username = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    super.dispose();
  }

  Future<void> invite() async {
    setState(() => error = null);
    final u = username.text.trim();
    if (u.isEmpty) {
      setState(() => error = 'Username required');
      return;
    }

    setState(() => saving = true);
    try {
      final prof = await supabase
          .from('profiles')
          .select('id')
          .eq('username', u)
          .maybeSingle();

      if (prof == null) {
        setState(() => error = 'User not found');
        return;
      }

      final userId = prof['id'] as String;

      await supabase.from('group_members').upsert({
        'group_id': widget.groupId,
        'user_id': userId,
        'role': 'member',
      });

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invite to group')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: username,
              decoration: const InputDecoration(labelText: 'Username'),
            ),
            const SizedBox(height: 12),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : invite,
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(),
                      )
                    : const Text('Invite'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CreateGroupPlanPage extends StatefulWidget {
  final String groupId;
  const CreateGroupPlanPage({super.key, required this.groupId});

  @override
  State<CreateGroupPlanPage> createState() => _CreateGroupPlanPageState();
}

class _CreateGroupPlanPageState extends State<CreateGroupPlanPage> {
  final title = TextEditingController();
  final description = TextEditingController();
  final locationName = TextEditingController(text: 'Ulaanbaatar');
  DateTime start = DateTime.now().add(const Duration(hours: 2));

  bool loadingInterests = true;
  List<Map<String, dynamic>> interests = [];
  final selected = <String>{}; // uuid strings

  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _loadInterests();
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

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    locationName.dispose();
    super.dispose();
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

  Future<void> create() async {
    setState(() => error = null);
    final t = title.text.trim();
    if (t.isEmpty) {
      setState(() => error = 'Title required');
      return;
    }
    if (selected.isEmpty) {
      setState(() => error = 'Pick at least 1 interest');
      return;
    }

    setState(() => saving = true);
    try {
      final uid = supabase.auth.currentUser!.id;

      final inserted = await supabase
          .from('plans')
          .insert({
            'creator_id': uid,
            'title': t,
            'description': description.text.trim(),
            'location_name': locationName.text.trim(),
            'start_time': start.toUtc().toIso8601String(),
            'end_time': start
                .add(const Duration(hours: 2))
                .toUtc()
                .toIso8601String(),
            'visibility': 'group',
            'status': 'active',
          })
          .select('id')
          .single();

      final planId = inserted['id'] as String;

      await supabase.from('plan_attendees').upsert({
        'plan_id': planId,
        'user_id': uid,
        'role': 'creator',
      });

      await supabase.from('group_plans').insert({
        'group_id': widget.groupId,
        'plan_id': planId,
      });

      final rows = selected
          .map((iid) => {'plan_id': planId, 'interest_id': iid})
          .toList();
      await supabase.from('plan_interests').insert(rows);

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create group plan')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: description,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            TextField(
              controller: locationName,
              decoration: const InputDecoration(labelText: 'Location name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Start: ${start.toString()}')),
                TextButton(
                  onPressed: saving ? null : pickStart,
                  child: const Text('Pick'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Interests',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            if (loadingInterests)
              const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              )
            else
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 1.1,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: interests.length,
                  itemBuilder: (_, i) {
                    final it = interests[i];
                    final id = it['id'].toString();
                    final name = (it['name'] ?? '').toString();
                    final isOn = selected.contains(id);

                    return InkWell(
                      onTap: saving
                          ? null
                          : () {
                              setState(() {
                                if (isOn) {
                                  selected.remove(id);
                                } else {
                                  selected.add(id);
                                }
                              });
                            },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            width: 2,
                            color: isOn ? Colors.blue : Colors.grey.shade300,
                          ),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: Center(
                          child: Text(
                            name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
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
            SizedBox(
              width: double.infinity,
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
    );
  }
}
