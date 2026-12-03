-- =====================================================================
-- PureFit: katalog makanan global awal
--
-- PERHATIAN: nilai gizi di bawah adalah PERKIRAAN umum (gabungan referensi
-- USDA FoodData Central & resep rumahan Indonesia), dibuat sebagai data
-- awal. Karena itu is_verified = false. Sebelum rilis, cocokkan dengan
-- Tabel Komposisi Pangan Indonesia (TKPI, panganku.org) lalu set
-- is_verified = true lewat migration baru.
--
-- Nilai gizi = per satu porsi (serving_size serving_unit / serving_label).
-- =====================================================================

insert into public.foods
  (name, category, serving_size, serving_unit, serving_label, calories, protein_g, carbs_g, fat_g)
values
  -- Makanan pokok
  ('Nasi putih',                   'makanan_pokok', 100, 'g',  '1/2 piring',     130,  2.7, 28.2,  0.3),
  ('Nasi merah',                   'makanan_pokok', 100, 'g',  '1/2 piring',     110,  2.6, 23.0,  0.9),
  ('Kentang rebus',                'makanan_pokok', 100, 'g',  '1 buah sedang',   87,  1.9, 20.1,  0.1),
  ('Ubi jalar rebus',              'makanan_pokok', 100, 'g',  '1 buah sedang',   86,  1.6, 20.1,  0.1),
  ('Jagung rebus',                 'makanan_pokok', 100, 'g',  '1 tongkol',       96,  3.4, 21.0,  1.5),
  ('Roti tawar',                   'makanan_pokok',  25, 'g',  '1 lembar',        66,  2.3, 12.3,  0.8),
  ('Oatmeal (kering)',             'makanan_pokok',  40, 'g',  '4 sdm',          152,  5.3, 27.0,  2.6),
  ('Mi instan goreng',             'makanan_pokok',  85, 'g',  '1 bungkus',      380,  8.0, 54.0, 15.0),

  -- Hidangan
  ('Nasi goreng',                  'hidangan',      200, 'g',  '1 piring',       330,  9.0, 42.0, 14.0),
  ('Mie goreng',                   'hidangan',      200, 'g',  '1 piring',       400, 10.0, 55.0, 16.0),
  ('Gado-gado',                    'hidangan',      250, 'g',  '1 porsi',        330, 13.0, 25.0, 20.0),
  ('Soto ayam (tanpa nasi)',       'hidangan',      300, 'g',  '1 mangkuk',      180, 15.0,  8.0, 10.0),
  ('Bakso (tanpa mie)',            'hidangan',      250, 'g',  '1 mangkuk',      215, 14.0, 15.0, 11.0),

  -- Lauk
  ('Telur ayam rebus',             'lauk',           50, 'g',  '1 butir',         78,  6.3,  0.6,  5.3),
  ('Telur dadar',                  'lauk',           60, 'g',  '1 butir',        120,  7.0,  1.0, 10.0),
  ('Tempe (mentah)',               'lauk',          100, 'g',  '4 potong',       192, 20.3,  7.6, 10.8),
  ('Tempe goreng',                 'lauk',           25, 'g',  '1 potong',        88,  5.0,  3.0,  6.5),
  ('Tahu (mentah)',                'lauk',          100, 'g',  '1 buah besar',    76,  8.1,  1.9,  4.8),
  ('Tahu goreng',                  'lauk',           40, 'g',  '1 potong',       110,  7.0,  3.0,  8.0),
  ('Dada ayam panggang tanpa kulit','lauk',         100, 'g',  '1 potong',       165, 31.0,  0.0,  3.6),
  ('Ayam goreng (paha)',           'lauk',          100, 'g',  '1 potong',       255, 26.0,  4.0, 15.0),
  ('Rendang sapi',                 'lauk',           70, 'g',  '1 potong',       190, 16.0,  4.0, 12.0),
  ('Daging sapi tanpa lemak (masak)','lauk',        100, 'g',  '1 potong',       217, 26.1,  0.0, 11.8),
  ('Ikan nila bakar',              'lauk',          100, 'g',  '1 potong',       128, 26.2,  0.0,  2.7),
  ('Lele goreng',                  'lauk',          100, 'g',  '1 ekor',         236, 18.0,  5.0, 16.0),
  ('Salmon (masak)',               'lauk',          100, 'g',  '1 potong',       208, 20.0,  0.0, 13.0),
  ('Tuna kaleng dalam air',        'lauk',          100, 'g',  '1 kaleng kecil', 116, 25.5,  0.0,  0.8),

  -- Sayur
  ('Sayur bayam bening',           'sayur',         150, 'g',  '1 mangkuk',       35,  2.5,  5.0,  0.5),
  ('Tumis kangkung',               'sayur',         100, 'g',  '1 porsi',         95,  3.0,  5.0,  7.0),
  ('Brokoli rebus',                'sayur',         100, 'g',  '1 mangkuk',       35,  2.4,  7.2,  0.4),

  -- Buah
  ('Pisang',                       'buah',          100, 'g',  '1 buah',          89,  1.1, 22.8,  0.3),
  ('Apel',                         'buah',          150, 'g',  '1 buah',          78,  0.4, 20.7,  0.3),
  ('Jeruk',                        'buah',          130, 'g',  '1 buah',          61,  1.2, 15.4,  0.2),
  ('Pepaya',                       'buah',          100, 'g',  '1 potong',        43,  0.5, 10.8,  0.3),
  ('Alpukat',                      'buah',          100, 'g',  '1/2 buah',       160,  2.0,  8.5, 14.7),

  -- Camilan
  ('Pisang goreng',                'camilan',        60, 'g',  '1 buah',         152,  1.5, 22.0,  6.5),
  ('Bakwan / bala-bala',           'camilan',        40, 'g',  '1 buah',         119,  2.0, 12.0,  7.0),
  ('Kerupuk',                      'camilan',        10, 'g',  '1 keping',        51,  0.5,  6.0,  2.8),
  ('Martabak manis',               'camilan',        75, 'g',  '1 potong',       268,  5.0, 35.0, 12.0),
  ('Kacang tanah sangrai',         'camilan',        30, 'g',  '1 genggam',      170,  7.7,  4.8, 14.8),
  ('Yogurt plain',                 'camilan',       100, 'g',  '1 cup kecil',     61,  3.5,  4.7,  3.3),

  -- Minuman
  ('Susu sapi full cream',         'minuman',       250, 'ml', '1 gelas',        152,  8.0, 12.0,  8.0),
  ('Teh manis',                    'minuman',       250, 'ml', '1 gelas',         88,  0.0, 22.0,  0.0),
  ('Kopi hitam tanpa gula',        'minuman',       200, 'ml', '1 cangkir',        2,  0.3,  0.0,  0.0),
  ('Air putih',                    'minuman',       250, 'ml', '1 gelas',          0,  0.0,  0.0,  0.0);
