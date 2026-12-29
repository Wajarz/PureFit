import 'package:flutter/material.dart';
import 'package:purefit/core/utils/weight_prediction.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

/// Minta konfirmasi bila berat baru melonjak tak wajar dari timbangan terakhir.
Future<bool> confirmWeightJump(
  BuildContext context, {
  required WeightEntry? previous,
  required double newWeightKg,
}) async {
  if (previous == null) return true;
  final now = DateTime.now();
  final d = previous.date;
  // UTC agar selisih hari tidak terpengaruh pergantian jam (DST).
  final daysApart = (DateTime.utc(now.year, now.month, now.day)
          .difference(DateTime.utc(d.year, d.month, d.day))
          .inDays)
      .clamp(0, 100000);
  if (!WeightPredictionModel.isImplausibleJump(previous.weightKg, newWeightKg, daysApart)) {
    return true;
  }
  final diff = newWeightKg - previous.weightKg;
  final sign = diff >= 0 ? '+' : '';
  final when = daysApart == 0
      ? 'hari ini'
      : daysApart == 1
          ? 'kemarin'
          : '$daysApart hari lalu';
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Yakin ${formatDecimal(newWeightKg, 1)} kg?'),
      content: Text(
        'Ini berubah $sign${formatDecimal(diff, 1)} kg dari timbangan terakhir '
        '(${formatDecimal(previous.weightKg, 1)} kg, $when). Perubahan sebesar ini '
        'dalam waktu singkat biasanya karena salah ketik atau timbangan yang berbeda.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Ubah')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Ya, simpan')),
      ],
    ),
  );
  return result == true;
}
