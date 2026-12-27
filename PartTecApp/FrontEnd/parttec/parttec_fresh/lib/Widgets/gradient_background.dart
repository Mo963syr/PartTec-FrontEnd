import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.bgGradientA,
            AppColors.bgGradientB,
            AppColors.bgGradientC,
          ],
          stops: [0.0, 0.45, 1.0],
        ),
      ),
    );
  }
}
