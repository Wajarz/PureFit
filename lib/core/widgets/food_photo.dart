import 'package:flutter/material.dart';

const _dir = 'assets/images/food';

/// Foto per nama makanan/menu. Kredit & lisensi: assets/images/CREDITS.txt.
const _photos = {
  'bubur ayam': 'bubur_ayam',
  'oatmeal pisang': 'oatmeal_pisang',
  'roti gandum + telur rebus': 'roti_telur',
  'nasi uduk': 'nasi_uduk',
  'nasi uduk + telur': 'nasi_uduk',
  'ayam bakar': 'ayam_panggang',
  'nasi merah + ayam panggang + sayur bening': 'ayam_panggang',
  'nasi + ikan kembung + tumis kangkung': 'ikan',
  'gado-gado': 'gado_gado',
  'tempe orek': 'tempe_orek',
  'nasi + tempe orek + sayur asem': 'tempe_orek',
  'nasi + pepes ikan + sayur': 'pepes_ikan',
  'sup ayam + nasi': 'sup_ayam',
  'tahu goreng': 'tahu_bacem',
  'nasi + tahu bacem + tumis bayam': 'tahu_bacem',
  'salad ayam + kentang': 'salad_ayam',
  'pisang + yogurt': 'pisang_yogurt',
  'apel': 'apel',
  'kacang almond': 'almond',
  'tempe goreng': 'tempe_goreng',
};

/// Aset foto untuk [name], atau null bila belum ada fotonya.
String? foodPhoto(String name) {
  final file = _photos[name.trim().toLowerCase()];
  return file == null ? null : '$_dir/$file.webp';
}

/// Foto hiasan (nama makanan selalu tertulis di sampingnya).
class FoodPhoto extends StatelessWidget {
  final String asset;
  final double? width;
  final double? height;
  final double radius;

  const FoodPhoto({super.key, required this.asset, this.width, this.height, this.radius = 0});

  const FoodPhoto.square({super.key, required this.asset, required double size, this.radius = 14})
    : width = size,
      height = size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.asset(
      asset,
      width: width ?? double.infinity,
      height: height,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      // Gagal dimuat (mis. versi web saat internet putus): ikon, bukan kotak galat.
      errorBuilder: (context, _, _) => Container(
        width: width ?? double.infinity,
        height: height,
        alignment: Alignment.center,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Icon(
          Icons.restaurant_rounded,
          size: 22,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      // Foto kecil: simpan di memori seukuran tampilannya saja.
      cacheWidth: width == null
          ? null
          : (width! * MediaQuery.devicePixelRatioOf(context) * 1.34).round(),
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
