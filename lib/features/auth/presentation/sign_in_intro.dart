import 'package:flutter/material.dart';

import '../../../utils/ui/brand_colors.dart';
import '../../../utils/ui/public_video_page.dart';

/// Matches the existing web sign-in introduction, using the same public art.
class SignInIntro extends StatelessWidget {
  const SignInIntro({super.key, required this.wide});

  final bool wide;

  static const heroAsset = 'assets/images/asset-signin-hero.webp';
  static const mobileBanner = 'assets/images/seven-for-two-signup-mobile.webp';
  static const wideBanner = 'assets/images/seven-for-two-signup.webp';
  static const bannerDescription =
      'Seven for Two. Fine dining for two. Be one of our first 1,000 members '
      'for a chance to win. Sign up now to claim your spot. Terms apply.';

  static Uri videoSource(Size size) => Uri.https(
    'dateline-bb0ff.web.app',
    '/assets/videos/dateline-intro-${size.height > size.width ? 'portrait' : 'landscape'}.mp4',
  );

  void _openVideo(BuildContext context) {
    final uri = videoSource(MediaQuery.sizeOf(context));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PublicVideoPage(
          title: 'See how Dateline works',
          source: uri,
          captionAsset: 'assets/videos/dateline-intro-en.vtt',
        ),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: wide ? 390 : 320),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    heroAsset,
                    key: const Key('auth-hero-photo'),
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -.16),
                    excludeFromSemantics: true,
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x660f0007),
                          Colors.transparent,
                          Color(0xe81a0308),
                        ],
                        stops: [0, .35, 1],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(wide ? 28 : 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/images/dateline-reverse.png',
                          width: 164,
                          semanticLabel: 'Dateline',
                        ),
                      ),
                      SizedBox(height: wide ? 126 : 72),
                      Text.rich(
                        TextSpan(
                          text: 'Real dates.\nReal times. ',
                          children: [
                            TextSpan(
                              text: 'Real places.',
                              style: TextStyle(
                                color: BrandColors.champagne,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: wide ? 39 : 30,
                          fontFamily: 'serif',
                          height: 1.08,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const Key('auth-intro-video'),
                        onPressed: () => _openVideo(context),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('See how Dateline works'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: const Color(0x66340013),
                          side: const BorderSide(color: BrandColors.champagne),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            wide ? wideBanner : mobileBanner,
            key: const Key('auth-signup-promotion'),
            semanticLabel: bannerDescription,
            fit: BoxFit.fitWidth,
          ),
        ),
      ],
    );
  }
}
