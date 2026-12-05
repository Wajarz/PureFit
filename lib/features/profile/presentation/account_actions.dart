import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purefit/features/profile/data/account_repository.dart';
import 'package:share_plus/share_plus.dart';

/// Tombol ekspor data dan hapus akun. Di Mode Demo (tanpa login) hanya teks info.
class AccountActions extends ConsumerStatefulWidget {
  const AccountActions({super.key});

  @override
  ConsumerState<AccountActions> createState() => _AccountActionsState();
}

class _AccountActionsState extends ConsumerState<AccountActions> {
  bool _busy = false;

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _export(AccountRepository repo) async {
    setState(() => _busy = true);
    try {
      final data = await repo.exportData();
      final now = DateTime.now();
      final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/purefit-data-$stamp.json');
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: 'Data PureFit'),
      );
    } catch (_) {
      if (mounted) _snack('Data belum bisa diekspor. Cek koneksi internetmu.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(AccountRepository repo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (confirmed != true || !mounted) return;
    // Messenger diambil dulu: widget ini bisa hilang saat app kembali ke layar login.
    final messenger = ScaffoldMessenger.of(context);
    String message;
    setState(() => _busy = true);
    try {
      await repo.deleteAccount();
      message = 'Akunmu sudah dihapus.';
    } on AccountDeletionUnavailable {
      message = 'Hapus akun belum aktif di server. Coba lagi nanti.';
    } catch (_) {
      message = 'Akun belum bisa dihapus. Cek koneksi internetmu lalu coba lagi.';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(accountRepositoryProvider);
    if (repo == null) {
      return const Text(
        'Ekspor dan hapus akun tersedia setelah login.',
        style: TextStyle(fontSize: 11),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _export(repo),
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.download_outlined),
          label: const Text('Ekspor data (JSON)'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : () => _delete(repo),
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          child: const Text('Hapus akun'),
        ),
      ],
    );
  }
}

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Hapus akun?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Semua datamu akan dihapus permanen: profil, catatan makan, berat badan, olahraga, '
            'chat AI, dan makanan buatanmu. Ini tidak bisa dibatalkan. '
            'Ekspor datamu dulu jika ingin menyimpannya.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Ketik HAPUS untuk konfirmasi'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _controller.text.trim() == 'HAPUS' ? () => Navigator.of(context).pop(true) : null,
          style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
          child: const Text('Hapus akun'),
        ),
      ],
    );
  }
}
