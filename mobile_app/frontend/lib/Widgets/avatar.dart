import 'package:flutter/material.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Circular avatar with the brand gradient ring and a soft pink glow.
class Avatar extends StatelessWidget {
  final String? imageUrl;
  final double size;
  const Avatar({super.key, this.imageUrl, this.size = 60});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.045),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppGradients.heroText,
        boxShadow: [
          BoxShadow(
            color: AppColors.brandPink.withValues(alpha: 0.35),
            blurRadius: 18,
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
          border: Border.all(color: Colors.black, width: size * 0.03),
          image: DecorationImage(
            image:
                imageUrl != null
                    ? NetworkImage(imageUrl!)
                    : const AssetImage("assets/images/logo.png")
                        as ImageProvider,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
