import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../../../../core/theme/paw_colors.dart';

/// Carte blanche arrondie avec une ombre douce (écrans Weight, Health…).
class PawCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const PawCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Message centré : icône, titre, texte et une action facultative
/// (liste vide, erreur de chargement…).
class PawMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  const PawMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: PawColors.caramel),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: PawColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}

/// Bouton "Réessayer" aux couleurs de l'appli.
class PawRetryButton extends StatelessWidget {
  final VoidCallback onPressed;

  const PawRetryButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.refresh, size: 18),
      label: const Text('Réessayer'),
      style: FilledButton.styleFrom(backgroundColor: PawColors.caramel),
    );
  }
}

/// Fond rouge avec une poubelle, montré quand on glisse un élément
/// vers la gauche pour le supprimer.
class DeleteSwipeBackground extends StatelessWidget {
  const DeleteSwipeBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      decoration: BoxDecoration(
        color: PawColors.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.delete_outline, color: PawColors.error),
    );
  }
}

/// Demande "Supprimer ?" ; renvoie true si l'utilisateur confirme.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String content,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: PawColors.cream,
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: PawColors.error),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// SnackBar flottante sombre, utilisée partout dans l'appli.
void showPawSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: PawColors.textDark,
      duration: const Duration(seconds: 2),
    ),
  );
}

/// Bandeau "hors ligne" : visible quand [offline] vaut true, c'est-à-dire
/// quand l'écran montre les dernières données gardées sur le téléphone.
/// Un tap relance le chargement ([onRetry]).
class OfflineBanner extends StatelessWidget {
  final ValueListenable<bool> offline;
  final VoidCallback? onRetry;

  const OfflineBanner({super.key, required this.offline, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: offline,
      builder: (context, isOffline, _) => AnimatedSize(
        duration: const Duration(milliseconds: 200),
        child: !isOffline
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  key: const ValueKey('offline_banner'),
                  color: PawColors.textDark,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onRetry,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Offline · showing saved data',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (onRetry != null)
                            const Text(
                              'Retry',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: PawColors.caramel,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
