import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../widgets/common/centered_page_content.dart';

/// Staff, Student and public entry. Tutors sign in under Staff.
class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      body: SafeArea(
        child: CenteredPageContent(
          maxWidth: 560,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: Image.asset(
                  'assets/icons/app_icon.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Rakai Community School of Nursing logo',
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Continue as',
                textAlign: TextAlign.center,
                style: AppTypography.heading2(context).copyWith(color: Colors.white),
              ),
              const SizedBox(height: 40),
              _RoleButton(
                label: 'Staff',
                icon: Icons.admin_panel_settings,
                // push, so back returns here.
                onTap: () => context.push(AppRoutes.staffLogin),
              ),
              const SizedBox(height: 16),
              _RoleButton(
                label: 'Student',
                icon: Icons.person,
                onTap: () => context.push(AppRoutes.studentStart),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () => context.push(AppRoutes.publicHome),
                  icon: const Icon(Icons.public),
                  label: Text(
                    'Public',
                    style: AppTypography.button(context).copyWith(
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _RoleButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Matches the welcome button.
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 18),
        ),
        onPressed: onTap,
        icon: Icon(icon, color: AppColors.primary),
        label: Text(
          label,
          style: AppTypography.button(context).copyWith(
            fontSize: 16,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
