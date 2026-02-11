import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_locale.dart';
import '../../core/supabase.dart';
import '../../widgets/lang_toggle_button.dart';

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

  String t(String en, String mn) => AppLocale.instance.t(en, mn);

  void snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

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
      await supabase.auth.signUp(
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

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  InputDecoration _fieldDec({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: const Color(0xFFF7F8FA),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF2F66FF), width: 1.4),
      ),
    );
  }

  Widget _socialButton({
    required Widget icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: SizedBox(
        height: 50,
        child: OutlinedButton(
          onPressed: loading ? null : onTap,
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            side: BorderSide(color: Colors.grey.shade300),
          ),
          child: icon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = t('Hi, Welcome Back', 'Сайн уу, тавтай морил');

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        title: const Text(''),
        actions: const [
          LangToggleButton(),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),

              // Logo
              Center(
                child: Column(
                  children: [
                    Image.asset(
                      'assets/Logo.png',
                      height: 44,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),

              const SizedBox(height: 6),

              Text(
                title,
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF111827),
                ),
              ),

              const SizedBox(height: 18),

              // Social row (Google / Facebook / Apple)
              Row(
                children: [
                  _socialButton(
                    icon: const Text('G',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    onTap: () => snack(t('Coming soon', 'Тун удахгүй')),
                  ),
                  const SizedBox(width: 12),
                  _socialButton(
                    icon: const Icon(Icons.facebook, color: Color(0xFF1877F2)),
                    onTap: () => snack(t('Coming soon', 'Тун удахгүй')),
                  ),
                  const SizedBox(width: 12),
                  _socialButton(
                    icon: const Icon(Icons.apple, color: Colors.black),
                    onTap: () => snack(t('Coming soon', 'Тун удахгүй')),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Divider with "ЭСВЭЛ"
              Row(
                children: [
                  Expanded(child: Divider(color: Colors.grey.shade300)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      t('OR', 'ЭСВЭЛ'),
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                  Expanded(child: Divider(color: Colors.grey.shade300)),
                ],
              ),

              const SizedBox(height: 16),

              // Email
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: _fieldDec(label: t('Email', 'И-мэйл'), icon: Icons.mail_outline),
              ),

              const SizedBox(height: 12),

              // Password
              TextField(
                controller: pass,
                obscureText: true,
                decoration:
                    _fieldDec(label: t('Password', 'Нууц үг'), icon: Icons.lock_outline),
              ),

              const SizedBox(height: 12),

              // Remember + forgot
              Row(
                children: [
                  Checkbox(value: false, onChanged: (_) {}),
                  Text(
                    t('Remember me', 'Намайг сануул'),
                    style: const TextStyle(color: Color(0xFF6B7280)),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => snack(t('Coming soon', 'Тун удахгүй')),
                    child: Text(
                      t('Forgot password?', 'Нууц үгээ мартсан?'),
                      style: const TextStyle(color: Color(0xFF2F66FF)),
                    ),
                  ),
                ],
              ),

              if (error != null) ...[
                const SizedBox(height: 6),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],

              const SizedBox(height: 10),

              // Sign in primary button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: loading ? null : signIn,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2F66FF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: loading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(),
                        )
                      : Text(
                          t('Sign in', 'Нэвтрэх'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                ),
              ),

              const SizedBox(height: 14),

              // Sign up link
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    t("Don't have an account?", 'Бүртгэл үүсгээгүй юу?'),
                    style: const TextStyle(color: Color(0xFF6B7280)),
                  ),
                  TextButton(
                    onPressed: loading ? null : signUp,
                    child: Text(
                      t('Sign up', 'Энд дар'),
                      style: const TextStyle(color: Color(0xFF2F66FF), fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
