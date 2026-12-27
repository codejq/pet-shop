import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A pet shop's usual price list, in the app's language: food, accessories
/// and care products in stock, grooming, vet and boarding services, a few
/// animals for sale, and the shop's kennels. Prices are a starting point
/// for a shop in Saudi riyals.
Future<void> addSamplePriceList() async {
  final ar = app.rtl;
  String s(String en, String a) => ar ? a : en;
  final food = s('Food', 'الطعام');
  final treats = s('Treats', 'المكافآت');
  final accessories = s('Accessories', 'الإكسسوارات');
  final litter = s('Litter & hygiene', 'الرمل والنظافة');
  final health = s('Health care', 'الرعاية الصحية');
  final aquarium = s('Aquarium & birds', 'الأحواض والطيور');
  final grooming = s('Grooming', 'التجميل');
  final vet = s('Vet clinic', 'العيادة البيطرية');
  final boarding = s('Boarding & daycare', 'الإيواء والرعاية النهارية');
  final training = s('Training', 'التدريب');
  final animals = s('Animals', 'الحيوانات');

  // Products: (name, category, barcode, brand, species, price, cost, stock, unit, guarantee days, months to expiry)
  final products = [
    (
      s('Dry cat food, adult (2 kg)', 'طعام قطط جاف للبالغين (2 كجم)'),
      food,
      '6281000100011',
      'Royal Canin',
      'cat',
      95.0,
      68.0,
      20.0,
      s('bag', 'كيس'),
      0,
      12
    ),
    (
      s('Dry cat food, kitten (2 kg)', 'طعام قطط جاف للصغار (2 كجم)'),
      food,
      '6281000100028',
      'Royal Canin',
      'cat',
      105.0,
      75.0,
      12.0,
      s('bag', 'كيس'),
      0,
      12
    ),
    (
      s('Wet cat food pouch (85 g)', 'طعام قطط رطب (85 جم)'),
      food,
      '6281000100035',
      'Whiskas',
      'cat',
      5.0,
      3.2,
      120.0,
      s('pouch', 'كيس'),
      0,
      18
    ),
    (
      s('Dry dog food, adult (3 kg)', 'طعام كلاب جاف للبالغين (3 كجم)'),
      food,
      '6281000100042',
      'Pro Plan',
      'dog',
      140.0,
      100.0,
      10.0,
      s('bag', 'كيس'),
      0,
      12
    ),
    (
      s('Puppy food (3 kg)', 'طعام جراء (3 كجم)'),
      food,
      '6281000100059',
      'Pro Plan',
      'dog',
      150.0,
      108.0,
      8.0,
      s('bag', 'كيس'),
      0,
      12
    ),
    (
      s('Bird seed mix (1 kg)', 'خليط حبوب للطيور (1 كجم)'),
      food,
      '6281000100066',
      'Versele-Laga',
      'bird',
      25.0,
      15.0,
      30.0,
      s('bag', 'كيس'),
      0,
      12
    ),
    (
      s('Fish flakes (100 g)', 'طعام أسماك رقائق (100 جم)'),
      food,
      '6281000100073',
      'Tetra',
      'fish',
      22.0,
      13.0,
      25.0,
      null,
      0,
      18
    ),
    (
      s('Cat treats (60 g)', 'مكافآت قطط (60 جم)'),
      treats,
      '6281000100080',
      'Temptations',
      'cat',
      12.0,
      7.0,
      40.0,
      null,
      0,
      12
    ),
    (
      s('Dog dental chews (7 pcs)', 'عظام أسنان للكلاب (7 قطع)'),
      treats,
      '6281000100097',
      'Pedigree',
      'dog',
      28.0,
      18.0,
      25.0,
      s('pack', 'علبة'),
      0,
      12
    ),
    (
      s('Cat litter, clumping (10 L)', 'رمل قطط متكتل (10 لتر)'),
      litter,
      '6281000100103',
      'Catsan',
      'cat',
      45.0,
      30.0,
      30.0,
      s('bag', 'كيس'),
      0,
      0
    ),
    (
      s('Litter box with lid', 'صندوق رمل مغطى'),
      litter,
      '6281000100110',
      'Ferplast',
      'cat',
      85.0,
      55.0,
      6.0,
      null,
      90,
      0
    ),
    (
      s('Pet shampoo (250 ml)', 'شامبو للحيوانات (250 مل)'),
      litter,
      '6281000100127',
      'Beaphar',
      null,
      35.0,
      20.0,
      15.0,
      null,
      0,
      24
    ),
    (
      s('Collar with name tag', 'طوق مع بطاقة اسم'),
      accessories,
      '6281000100134',
      'Trixie',
      null,
      30.0,
      15.0,
      25.0,
      null,
      30,
      0
    ),
    (s('Leash (1.5 m)', 'مقود (1.5 م)'), accessories, '6281000100141', 'Flexi', 'dog', 45.0, 25.0, 15.0, null, 90, 0),
    (
      s('Pet carrier (medium)', 'حقيبة نقل حيوانات (وسط)'),
      accessories,
      '6281000100158',
      'Ferplast',
      null,
      160.0,
      105.0,
      5.0,
      null,
      180,
      0
    ),
    (
      s('Cat scratching post', 'عمود خدش للقطط'),
      accessories,
      '6281000100165',
      'Trixie',
      'cat',
      120.0,
      75.0,
      4.0,
      null,
      90,
      0
    ),
    (
      s('Pet bed (medium)', 'سرير حيوانات (وسط)'),
      accessories,
      '6281000100172',
      'Trixie',
      null,
      140.0,
      85.0,
      6.0,
      null,
      90,
      0
    ),
    (
      s('Flea and tick drops (3 doses)', 'قطرات البراغيث والقراد (3 جرعات)'),
      health,
      '6281000100189',
      'Frontline',
      null,
      95.0,
      65.0,
      12.0,
      s('pack', 'علبة'),
      0,
      24
    ),
    (
      s('Deworming tablets (2 tabs)', 'أقراص ديدان (قرصان)'),
      health,
      '6281000100196',
      'Drontal',
      null,
      40.0,
      25.0,
      20.0,
      s('pack', 'علبة'),
      0,
      24
    ),
    (
      s('Vitamin paste (100 g)', 'معجون فيتامينات (100 جم)'),
      health,
      '6281000100202',
      'Gimcat',
      'cat',
      38.0,
      22.0,
      10.0,
      null,
      0,
      18
    ),
    (
      s('Aquarium 60 L with filter', 'حوض أسماك 60 لتر مع فلتر'),
      aquarium,
      '6281000100219',
      'Juwel',
      'fish',
      450.0,
      320.0,
      3.0,
      null,
      365,
      0
    ),
    (
      s('Bird cage (medium)', 'قفص طيور (وسط)'),
      aquarium,
      '6281000100226',
      'Ferplast',
      'bird',
      220.0,
      150.0,
      3.0,
      null,
      180,
      0
    ),
  ];
  final now = DateTime.now();
  for (final p in products) {
    await Db.saveProduct(Product(
      name: p.$1,
      category: p.$2,
      kind: 'product',
      barcode: p.$3,
      brand: p.$4,
      species: p.$5,
      price: p.$6,
      cost: p.$7,
      stock: p.$8,
      unit: p.$9,
      lowStock: 3,
      trackStock: true,
      guaranteeDays: p.$10,
      expiry: p.$11 == 0 ? null : DateTime(now.year, now.month + p.$11, 1),
    ));
  }

  // Services: (name, category, species, price)
  final services = [
    (s('Full grooming, cat', 'تجميل كامل للقطط'), grooming, 'cat', 150.0),
    (s('Full grooming, small dog', 'تجميل كامل للكلاب الصغيرة'), grooming, 'dog', 180.0),
    (s('Full grooming, large dog', 'تجميل كامل للكلاب الكبيرة'), grooming, 'dog', 260.0),
    (s('Bath and blow-dry', 'استحمام وتجفيف'), grooming, null, 80.0),
    (s('Nail trimming', 'قص الأظافر'), grooming, null, 30.0),
    (s('Ear cleaning', 'تنظيف الأذنين'), grooming, null, 30.0),
    (s('De-matting (per 15 min)', 'فك التشابك (لكل 15 دقيقة)'), grooming, null, 40.0),
    (s('Vet consultation', 'كشف بيطري'), vet, null, 150.0),
    (s('Follow-up visit', 'زيارة متابعة'), vet, null, 75.0),
    (s('Rabies vaccine', 'تطعيم السعار'), vet, null, 120.0),
    (s('Combined vaccine (cat, tricat)', 'تطعيم ثلاثي للقطط'), vet, 'cat', 150.0),
    (s('Combined vaccine (dog, DHPPi)', 'تطعيم خماسي للكلاب'), vet, 'dog', 170.0),
    (s('Microchip implant and registration', 'زرع شريحة إلكترونية وتسجيلها'), vet, null, 150.0),
    (s('Pet passport issue', 'إصدار جواز سفر للحيوان'), vet, null, 100.0),
    (s('Health certificate', 'شهادة صحية'), vet, null, 120.0),
    (s('Travel certificate', 'شهادة سفر'), vet, null, 250.0),
    (s('Neutering, cat', 'تعقيم القطط'), vet, 'cat', 450.0),
    (s('Boarding night, cat', 'ليلة إيواء للقطط'), boarding, 'cat', 60.0),
    (s('Boarding night, dog', 'ليلة إيواء للكلاب'), boarding, 'dog', 90.0),
    (s('Daycare (one day)', 'رعاية نهارية (يوم)'), boarding, null, 70.0),
    (s('Pick-up and drop-off', 'توصيل واستلام'), boarding, null, 50.0),
    (s('Obedience training session', 'جلسة تدريب طاعة'), training, 'dog', 200.0),
  ];
  for (final v in services) {
    await Db.saveProduct(Product(name: v.$1, category: v.$2, kind: 'service', species: v.$3, price: v.$4));
  }

  // Animals for sale: (name, species, price, cost, stock, guarantee days)
  final forSale = [
    (s('Budgerigar', 'طائر البادجي'), 'bird', 60.0, 35.0, 10.0, 7),
    (s('Lovebird pair', 'زوج طيور الحب'), 'bird', 250.0, 160.0, 4.0, 7),
    (s('Goldfish', 'سمكة ذهبية'), 'fish', 10.0, 4.0, 40.0, 3),
    (s('Holland lop rabbit', 'أرنب هولندي'), 'rabbit', 180.0, 110.0, 3.0, 14),
    (s('Syrian hamster', 'هامستر سوري'), 'hamster', 60.0, 30.0, 6.0, 7),
  ];
  for (final a in forSale) {
    await Db.saveProduct(Product(
        name: a.$1,
        category: animals,
        kind: 'animal',
        species: a.$2,
        price: a.$3,
        cost: a.$4,
        stock: a.$5,
        trackStock: true,
        guaranteeDays: a.$6));
  }

  // Kennels: (name, kind, size, nightly rate)
  final kennels = [
    (s('Cat suite 1', 'جناح قطط 1'), 'cat', 'M', 60.0),
    (s('Cat suite 2', 'جناح قطط 2'), 'cat', 'M', 60.0),
    (s('Cat suite 3', 'جناح قطط 3'), 'cat', 'L', 75.0),
    (s('Dog run 1', 'غرفة كلاب 1'), 'dog', 'M', 90.0),
    (s('Dog run 2', 'غرفة كلاب 2'), 'dog', 'L', 110.0),
    (s('Small pets cage', 'قفص الحيوانات الصغيرة'), 'small', 'S', 35.0),
    (s('Bird room', 'غرفة الطيور'), 'bird', 'S', 30.0),
  ];
  for (final k in kennels) {
    await Db.saveKennel(Kennel(name: k.$1, kind: k.$2, size: k.$3, rate: k.$4));
  }
  await Db.saveParty(
      Party(kind: 'S', name: s('Pet supplies trading co. (sample)', 'شركة مستلزمات الحيوانات الأليفة (مثال)')));
}
