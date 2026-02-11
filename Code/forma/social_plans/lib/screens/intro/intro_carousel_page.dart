import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/supabase.dart';
import '../auth/auth_gate.dart';

class IntroCarouselPage extends StatefulWidget {
  const IntroCarouselPage({super.key});

  static const introDoneKey = 'intro_done';

  static Future<bool> isDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(introDoneKey) ?? false;
  }

  static Future<void> setDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(introDoneKey, true);
  }

  @override
  State<IntroCarouselPage> createState() => _IntroCarouselPageState();
}

class _IntroCarouselPageState extends State<IntroCarouselPage> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await IntroCarouselPage.setDone();
    if (!mounted) return;

    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const AuthGate()));
  }

  Future<void> _goNext() async {
    if (_page < 2) {
      await _controller.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      await _finish();
    }
  }

  Future<void> _goBack() async {
    if (_page > 0) {
      await _controller.previousPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == 2;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Top row: logo + skip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  // If you have an svg/logo asset, swap this to Image.asset(...)
                  const Text(
                    'tribe',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF2F66FF),
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: _finish,
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      side: BorderSide(color: Colors.grey.shade300),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    child: const Text(
                      'Алгасах',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),

            // Progress bars
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _ProgressBar(active: _page >= 0),
                  const SizedBox(width: 10),
                  _ProgressBar(active: _page >= 1),
                  const SizedBox(width: 10),
                  _ProgressBar(active: _page >= 2),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Slides
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: const [
                  _IntroSlide(
                    imagePath: 'assets/intro/1.png',
                    title: 'Discover\nCommunities',
                  ),
                  _IntroSlide(
                    imagePath: 'assets/intro/2.png',
                    title: 'Join\nactivity',
                  ),
                  _IntroSlide(
                    imagePath: 'assets/intro/3.png',
                    title: 'Connect with Like\nMinded People',
                  ),
                ],
              ),
            ),

            // Bottom controls
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  // Back button only on slide 2 & 3
                  if (_page >= 1) ...[
                    SizedBox(
                      height: 52,
                      width: 56,
                      child: OutlinedButton(
                        onPressed: _goBack,
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: const Icon(Icons.arrow_back),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],

                  // Primary button
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _goNext,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2F66FF),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              isLast ? 'Эхлэх' : 'Дараа',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final bool active;
  const _ProgressBar({required this.active});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 6,
        decoration: BoxDecoration(
          color: active ? const Color(0xFF2F66FF) : const Color(0xFFB9C0CC),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

class _IntroSlide extends StatelessWidget {
  final String imagePath;
  final String title;

  const _IntroSlide({required this.imagePath, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Image (Figma cube illustration)
          SizedBox(
            height: 250,
            child: Image.asset(
              imagePath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) {
                // If you haven't added assets yet, this prevents crashing
                return Container(
                  height: 240,
                  width: 240,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Center(child: Icon(Icons.image, size: 48)),
                );
              },
            ),
          ),
          const SizedBox(height: 22),

          // Title
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 34,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Color(0xFF202124),
            ),
          ),

          const SizedBox(height: 90),
        ],
      ),
    );
  }
}
