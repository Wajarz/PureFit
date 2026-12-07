import 'package:flutter/material.dart';
import 'package:purefit/core/widgets/confirm_delete.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

/// SnackBar setelah menambah makanan. Jika catatan digabung, tampil
/// "Digabung: Nasi putih ×2" dengan tombol "Batalkan".
void showFoodAddedSnackBar(
  BuildContext context, {
  required FoodAddResult result,
  required String addedMessage,
  required VoidCallback onUndoMerge,
}) {
  if (result.merged) {
    showUndoSnackBar(
      context,
      message: 'Digabung: ${result.entry.name} ×${result.entry.servings}',
      onUndo: onUndoMerge,
    );
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(addedMessage), duration: const Duration(seconds: 2)));
}
