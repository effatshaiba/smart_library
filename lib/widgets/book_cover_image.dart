import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Fast, cached book cover renderer supporting both network URLs and Base64 data URIs.
class BookCoverImage extends StatelessWidget {
  final String? coverImageUrl;
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final double placeholderIconSize;

  static final Map<String, Uint8List> _base64Cache = {};

  const BookCoverImage({
    super.key,
    required this.coverImageUrl,
    this.width = 60,
    this.height = 80,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.placeholderIconSize = 28,
  });

  static Uint8List? _decodeCached(String dataUri) {
    final cached = _base64Cache[dataUri];
    if (cached != null) return cached;

    try {
      final commaIndex = dataUri.indexOf(',');
      final base64Data =
          commaIndex != -1 ? dataUri.substring(commaIndex + 1) : dataUri;
      final bytes = base64Decode(base64Data);
      if (_base64Cache.length >= 150) {
        _base64Cache.remove(_base64Cache.keys.first);
      }
      _base64Cache[dataUri] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = (coverImageUrl ?? '').trim();
    final targetCacheWidth = (width * 2).round().clamp(80, 600);

    if (url.isNotEmpty) {
      if (url.startsWith('http://') || url.startsWith('https://')) {
        return ClipRRect(
          borderRadius: borderRadius,
          child: Image.network(
            url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            cacheWidth: targetCacheWidth,
            gaplessPlayback: true,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return _buildPlaceholder();
            },
            errorBuilder: (_, __, ___) => _buildPlaceholder(),
          ),
        );
      }

      if (url.startsWith('data:image')) {
        final bytes = _decodeCached(url);
        if (bytes != null) {
          return ClipRRect(
            borderRadius: borderRadius,
            child: Image.memory(
              bytes,
              width: width,
              height: height,
              fit: BoxFit.cover,
              cacheWidth: targetCacheWidth,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _buildPlaceholder(),
            ),
          );
        }
      }
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.blue.shade100.withAlpha(100),
        borderRadius: borderRadius,
      ),
      child: Icon(
        Icons.menu_book_rounded,
        color: Colors.blue.shade700,
        size: placeholderIconSize,
      ),
    );
  }
}
