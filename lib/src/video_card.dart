import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'models.dart';

class VideoCard extends StatelessWidget {
  const VideoCard({
    super.key,
    required this.video,
    required this.onTap,
    this.onOwnerTap,
  });

  final VideoSummary video;
  final VoidCallback onTap;
  final VoidCallback? onOwnerTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF6B7280);

    return Semantics(
      button: true,
      label: '${video.title}，${video.ownerName}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: isDark
                          ? const Color(0xFF171B25)
                          : const Color(0xFFE5E7EB),
                      child: video.coverUrl.isEmpty
                          ? Icon(
                              Icons.smart_display_rounded,
                              color: isDark
                                  ? const Color(0x55FFFFFF)
                                  : const Color(0x55000000),
                              size: 42,
                            )
                          : CachedNetworkImage(
                              imageUrl: video.coverUrl,
                              fit: BoxFit.cover,
                              httpHeaders: const {
                                'Referer': 'https://www.bilibili.com/',
                              },
                              errorWidget: (_, _, _) => Icon(
                                Icons.broken_image_outlined,
                                color: isDark
                                    ? const Color(0x55FFFFFF)
                                    : const Color(0x55000000),
                              ),
                              placeholder: (_, _) => const SizedBox.shrink(),
                              memCacheWidth: 480,
                            ),
                    ),

                    Positioned(
                      right: 7,
                      bottom: 7,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xCC05070A),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          child: Text(
                            formatDuration(video.duration),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (video.promotionBadge != null)
                      Positioned(
                        left: 7,
                        top: 7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xCCE05A2D),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            child: Text(
                              video.promotionBadge!,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              video.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(Icons.person_outline_rounded, size: 14, color: mutedColor),
                const SizedBox(width: 4),
                Expanded(
                  child: GestureDetector(
                    onTap: onOwnerTap,
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      video.ownerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mutedColor, fontSize: 11),
                    ),
                  ),
                ),
                Icon(Icons.play_arrow_rounded, size: 16, color: mutedColor),
                Text(
                  formatCount(video.viewCount),
                  style: TextStyle(color: mutedColor, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
