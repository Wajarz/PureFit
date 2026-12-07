import 'package:flutter/material.dart';

/// Dialog konfirmasi hapus yang seragam: "Batal" (default) dan "Hapus" merah.
/// Sebutkan apa yang dihapus di [title] supaya pengguna yakin.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  String? detail,
  String confirmLabel = 'Hapus',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: detail == null ? null : Text(detail),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Lama SnackBar "Batalkan".
const undoDuration = Duration(seconds: 5);

/// SnackBar dengan tombol "Batalkan". [onUndo] dipanggil jika ditekan,
/// [onTimeout] jika SnackBar hilang tanpa dibatalkan.
Future<void> showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
  Future<void> Function()? onTimeout,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // Menutup SnackBar sebelumnya juga menuntaskan aksinya (alasan: hide).
  messenger.hideCurrentSnackBar();
  final controller = messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: undoDuration,
      // Default Flutter: SnackBar beraksi tidak hilang sendiri.
      persist: false,
      action: SnackBarAction(label: 'Batalkan', onPressed: () {}),
    ),
  );
  final reason = await controller.closed;
  if (reason == SnackBarClosedReason.action) {
    onUndo();
  } else {
    await onTimeout?.call();
  }
}

/// Hapus yang bisa dibatalkan: [hide] menyembunyikan dari tampilan, lalu
/// [commit] menghapus di server hanya jika "Batalkan" tidak ditekan.
Future<void> deleteWithUndo<T>(
  BuildContext context, {
  required T? Function() hide,
  required void Function(T item) restore,
  required Future<void> Function(T item) commit,
  String message = 'Catatan dihapus',
}) async {
  final item = hide();
  if (item == null) return;
  await showUndoSnackBar(
    context,
    message: message,
    onUndo: () => restore(item),
    onTimeout: () => commit(item),
  );
}
