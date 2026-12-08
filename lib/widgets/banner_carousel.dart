import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// Home-screen banners: swipeable, auto-advancing every 5 seconds, with dots.
/// Shows nothing when there are no banners.
class BannerCarousel extends StatefulWidget {
  final List<PromoBanner> banners;
  final void Function(PromoBanner banner) onTap;
  const BannerCarousel({super.key, required this.banners, required this.onTap});

  /// Width : height of banner images (staff are told to upload 1200 x 525).
  static const aspectRatio = 16 / 7;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant BannerCarousel old) {
    super.didUpdateWidget(old);
    if (_page >= widget.banners.length) _page = 0;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.banners.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_page + 1) % widget.banners.length;
      _controller.animateToPage(next,
          duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        AspectRatio(
          aspectRatio: BannerCarousel.aspectRatio,
          child: PageView.builder(
            controller: _controller,
            itemCount: banners.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _BannerTile(banner: banners[i], onTap: widget.onTap),
            ),
          ),
        ),
        if (banners.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < banners.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page ? SatColors.evergreen : SatColors.line,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BannerTile extends StatelessWidget {
  final PromoBanner banner;
  final void Function(PromoBanner) onTap;
  const _BannerTile({required this.banner, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: SatColors.mint,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Text(banner.title ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontFamily: SatFonts.display,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: SatColors.evergreen)),
    );
    return Semantics(
      button: banner.categoryId != null,
      label: banner.title ?? 'Offer',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: SatColors.mint,
          child: InkWell(
            onTap: banner.categoryId == null ? null : () => onTap(banner),
            child: Image.network(
              banner.imageUrl,
              fit: BoxFit.cover,
              width: double.infinity,
              loadingBuilder: (_, child, progress) =>
                  progress == null ? child : Container(color: SatColors.mint),
              errorBuilder: (_, __, ___) => fallback,
            ),
          ),
        ),
      ),
    );
  }
}
