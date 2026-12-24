import 'package:flutter/material.dart';
import '../services/user_session_service.dart';

class DashboardWelcomeHeader extends StatelessWidget {
  final String name;
  final String fallbackName;
  final String subtitle;
  final String? initials;
  final String fallbackInitials;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showActiveIndicator;

  const DashboardWelcomeHeader({
    super.key,
    required this.name,
    this.fallbackName = 'User',
    required this.subtitle,
    this.initials,
    this.fallbackInitials = 'U',
    this.onTap,
    this.trailing,
    this.showActiveIndicator = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanName = name.trim();
    final displayName = cleanName.isNotEmpty ? cleanName : fallbackName;
    final cleanInitials = (initials ?? '').trim();
    final displayInitials = cleanInitials.isNotEmpty
        ? cleanInitials
        : (cleanName.isNotEmpty
            ? UserSessionService.getInitials(
                cleanName,
                fallback: fallbackInitials,
              )
            : fallbackInitials);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.shade900.withAlpha(8),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: isDark
                      ? Colors.blue.shade900.withValues(alpha: 0.45)
                      : Colors.blue.shade100,
                  child: Text(
                    displayInitials,
                    style: TextStyle(
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
                if (showActiveIndicator)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.cyan,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? Theme.of(context).cardColor : Colors.white,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back, $displayName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: isDark ? Colors.lightBlue.shade100 : Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.blue.shade900.withValues(alpha: 0.35)
                          : Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade700,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
