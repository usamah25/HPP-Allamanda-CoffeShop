import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Displays an optional menu photo via private Storage signed URL with clean
/// editorial loading and fallback placeholders.
class ProductPhotoBox extends ConsumerWidget {
  const ProductPhotoBox({
    super.key,
    required this.photoPath,
    required this.width,
    required this.height,
    this.borderRadius = AppRadius.input,
  });

  final String? photoPath;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = photoPath?.trim();
    if (path == null || path.isEmpty) {
      return _PlaceholderBox(
        width: width,
        height: height,
        borderRadius: borderRadius,
        icon: Icons.local_cafe_outlined,
      );
    }

    final urlAsync = ref.watch(productSignedPhotoUrlProvider(path));
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: urlAsync.when(
          loading: () => Container(
            color: AppColors.surface,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            ),
          ),
          error: (_, _) => _PlaceholderBox(
            width: width,
            height: height,
            borderRadius: borderRadius,
            icon: Icons.broken_image_outlined,
          ),
          data: (url) => Image.network(
            url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _PlaceholderBox(
              width: width,
              height: height,
              borderRadius: borderRadius,
              icon: Icons.broken_image_outlined,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceholderBox extends StatelessWidget {
  const _PlaceholderBox({
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.icon,
  });

  final double width;
  final double height;
  final double borderRadius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AppColors.line),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 24, color: AppColors.muted),
    );
  }
}
