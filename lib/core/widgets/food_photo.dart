import 'package:flutter/material.dart';

const _dir = 'assets/images/food';

/// Foto untuk 16 menu rekomendasi (bukan tiap makanan di database).
/// Kredit & lisensi: assets/images/CREDITS.txt.
const _photos = {
  'bubur ayam': 'bubur_ayam',
  'oatmeal pisang': 'oatmeal_pisang',
  'roti gandum + telur rebus': 'roti_telur',
  'nasi uduk + telur': 'nasi_uduk',
  'nasi merah + ayam panggang + sayur bening': 'ayam_panggang',
  'nasi + ikan kembung + tumis kangkung': 'ikan',
  'gado-gado': 'gado_gado',
  'nasi + tempe orek + sayur asem': 'tempe_orek',
  'nasi + pepes ikan + sayur': 'pepes_ikan',
  'sup ayam + nasi': 'sup_ayam',
  'nasi + tahu bacem + tumis bayam': 'tahu_bacem',
  'salad ayam + kentang': 'salad_ayam',
  'pisang + yogurt': 'pisang_yogurt',
  'apel': 'apel',
  'kacang almond': 'almond',
  'tempe goreng': 'tempe_goreng',
};

/// Aset foto menu [name], atau null bila belum ada fotonya.
String? menuPhoto(String name) {
  final file = _photos[name.trim().toLowerCase()];
  return file == null ? null : '$_dir/$file.webp';
}

/// Foto hiasan selebar induknya (nama makanan selalu tertulis di sampingnya).
class FoodPhoto extends StatelessWidget {
  final String asset;
  final double height;

  const FoodPhoto({super.key, required this.asset, required this.height});

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: double.infinity,
    height: height,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    // Gagal dimuat (mis. versi web saat internet putus): ikon, bukan kotak galat.
    errorBuilder: (context, _, _) => Container(
      height: height,
      alignment: Alignment.center,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Icon(Icons.restaurant_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// Piring tanpa latar belakang, untuk layar masuk dan kuis.
class PlatePhoto extends StatelessWidget {
  final double size;
  final String _file;

  const PlatePhoto.nasi({super.key, required this.size}) : _file = 'plate_nasi';
  const PlatePhoto.bubur({super.key, required this.size}) : _file = 'plate_bubur';

  @override
  Widget build(BuildContext context) => Image.asset(
    '$_dir/$_file.webp',
    width: size,
    height: size,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
  );
}

/// Foto sebagai latar. Beri [scrim] di belakang teks putih agar tetap terbaca.
class PhotoBackdrop extends StatelessWidget {
  final String asset;
  final Widget child;

  const PhotoBackdrop({super.key, required this.asset, required this.child});

  static const campur = '$_dir/nasi_campur.webp';
  static const nasi = '$_dir/nasi_uduk.webp';
  static const panggang = '$_dir/ayam_panggang.webp';

  /// Gelap di [from], memudar ke arah [to]. Sisi gelapnya cukup pekat untuk teks putih
  /// di atas foto putih sekalipun (hitam 70% = kontras 8:1).
  static BoxDecoration scrim(Alignment from, Alignment to) => BoxDecoration(
    gradient: LinearGradient(
      begin: from,
      end: to,
      colors: const [Color(0xD9000000), Color(0xB3000000), Color(0x00000000)],
      stops: const [0, 0.6, 1],
    ),
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF3A423A), // terlihat bila fotonya gagal dimuat
      image: DecorationImage(image: AssetImage(asset), fit: BoxFit.cover, onError: (_, _) {}),
    ),
    child: child,
  );
}

/// Foto besar di atas layar yang memudar ke latar layar; [bottom] menimpa bagian pudarnya.
class PhotoHeader extends StatelessWidget {
  final String asset;
  final Widget top;
  final Widget bottom;

  const PhotoHeader({super.key, required this.asset, required this.top, required this.bottom});

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return PhotoBackdrop(
      asset: asset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 120),
            decoration: PhotoBackdrop.scrim(Alignment.topCenter, Alignment.bottomCenter),
            child: top,
          ),
          Container(
            // Ruang di atas isi = bagian foto yang memudar. Di baris pertama isi, latar sudah
            // cukup pekat (>= 75%) untuk angka besar; teks kecil berada di latar penuh.
            padding: const EdgeInsets.only(top: 72),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  background.withValues(alpha: 0),
                  background.withValues(alpha: 0.75),
                  background.withValues(alpha: 0.96),
                  background,
                ],
                stops: const [0, 0.36, 0.7, 1],
              ),
            ),
            child: bottom,
          ),
        ],
      ),
    );
  }
}
