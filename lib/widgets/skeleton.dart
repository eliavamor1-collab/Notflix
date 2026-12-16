import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shimmer placeholder used while the catalog loads.
///
/// Pass the same [animation] to every box in a screen so a whole skeleton
/// shares a single ticker instead of starting one controller per tile.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = 8,
    this.animation,
  });

  final double? width;
  final double? height;
  final double radius;
  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    final animation = this.animation;
    final Widget box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (animation == null) return box;

    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.35,
        end: 0.8,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
      child: box,
    );
  }
}

/// Full-page skeleton mirroring the home layout, driven by one ticker.
class HomeSkeleton extends StatefulWidget {
  const HomeSkeleton({super.key});

  @override
  State<HomeSkeleton> createState() => _HomeSkeletonState();
}

class _HomeSkeletonState extends State<HomeSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shimmer = _controller.view;

    Widget box({double? width, double? height}) =>
        SkeletonBox(width: width, height: height, animation: shimmer);

    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 120),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              box(width: 210, height: 34),
              const SizedBox(height: 12),
              box(width: 150, height: 12),
              const SizedBox(height: 20),
              Row(
                children: <Widget>[
                  Expanded(child: box(height: 44)),
                  const SizedBox(width: 8),
                  Expanded(child: box(height: 44)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 34),
        for (int row = 0; row < 3; row++) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
            ),
            child: box(width: 150, height: 18),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              itemCount: 3,
              separatorBuilder: (context, index) => const SizedBox(width: 9),
              itemBuilder: (context, index) => box(width: 178, height: 100),
            ),
          ),
          const SizedBox(height: 26),
        ],
      ],
    );
  }
}
