import 'package:flutter/material.dart';

import '../../../../core/api_exception.dart';
import '../../../../core/theme/paw_colors.dart';
import '../../service/living_api.dart';

/// Enregistre un arrosage aujourd'hui, en un tap, avec "Undo" dans la
/// SnackBar. [onChanged] est appelé après l'arrosage et après un Undo.
/// Renvoie true si l'arrosage a été enregistré.
Future<bool> waterNow(
  BuildContext context, {
  required LivingApi api,
  required int livingId,
  required String name,
  VoidCallback? onChanged,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final now = DateTime.now();
  try {
    final watering = await api.addWatering(
      livingId,
      DateTime(now.year, now.month, now.day),
    );
    onChanged?.call();
    messenger.showSnackBar(
      SnackBar(
        content: Text('$name watered'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: PawColors.textDark,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          textColor: PawColors.caramel,
          onPressed: () async {
            try {
              await api.deleteWatering(livingId, watering.id);
              onChanged?.call();
            } on ApiException catch (e) {
              messenger.showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
    return true;
  } on ApiException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(e.message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: PawColors.textDark,
      ),
    );
    return false;
  }
}
