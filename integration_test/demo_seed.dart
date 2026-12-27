// A demo pet shop for the store and website screenshots: customers and
// their pets with ID and vaccines, grooming and vet orders in every step,
// pets boarding in the kennels, bookings, certificates, invoices and sent
// messages. Used by store_screens_test.dart (emulator) and
// tool/screenshots/shots_test.dart (rendered on the desktop).
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/care.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/models.dart';
import 'package:pet_shop_manager/samples.dart';

/// What the screenshots open.
class Demo {
  late int jobShown, vetShown, petShown, stayShown, certShown;
}

Future<Demo> seedDemo(String lang) async {
  final ar = lang == 'ar';
  String s(String en, String a) => ar ? a : en;
  final demo = Demo();
  await app.set('lang', lang);
  await app.set('store_name', s('Happy Paws Pet Shop', 'متجر الكفوف السعيدة'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('tax_mode', 'exclusive');
  await app.set('tax_rate', '15');
  await app.set('sound', '0');
  await app.set('multi_staff', '1');
  await app.set('vet_name', s('Dr. Sami Al-Qahtani', 'د. سامي القحطاني'));
  await addSamplePriceList();
  final products = await Db.products();
  Product p(String en, String a) => products.firstWhere((x) => x.name == s(en, a));

  final me = Staff(name: s('Huda Al-Harbi', 'هدى الحربي'), role: 'reception');
  final vet = Staff(name: s('Dr. Sami Al-Qahtani', 'د. سامي القحطاني'), role: 'vet', licence: 'VET-12345');
  final groomer = Staff(name: s('Lina Haddad', 'لينا حداد'), role: 'groomer', commission: 10);
  final keeper = Staff(name: s('Rafiq Islam', 'رفيق إسلام'), role: 'keeper');
  final driver = Staff(name: s('Sami Ahmed', 'سامي أحمد'), role: 'driver');
  for (final st in [me, vet, groomer, keeper, driver]) {
    await Db.saveStaff(st);
  }
  await app.set('main_staff_id', '${me.id}');

  final clients = <Party>[];
  for (final (name, phone) in [
    (s('Omar Al-Qahtani', 'عمر القحطاني'), '0551234567'),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), '0559876543'),
    (s('Khalid Al-Shehri', 'خالد الشهري'), '0541122334'),
    (s('Noura Al-Otaibi', 'نورة العتيبي'), '0567788990'),
    (s('Sara Al-Mutairi', 'سارة المطيري'), '0533445566'),
  ]) {
    final c = Party(kind: 'C', name: name, phone: phone, idNo: '10${phone.substring(2)}');
    await Db.saveParty(c);
    clients.add(c);
  }
  await Db.topUp(clients[3].id!, 500, 50);
  await Db.saveParty(Party(kind: 'S', name: s('Gulf Pet Supplies', 'الخليج لمستلزمات الحيوانات')));

  final now = DateTime.now();
  final pets = <Pet>[];
  for (final (c, name, species, breed, sex, years, color, chip, allergies) in [
    (
      0,
      s('Luna', 'لونا'),
      'cat',
      s('Persian', 'شيرازي'),
      'female',
      3,
      s('White', 'أبيض'),
      '682094100123456',
      s('Chicken', 'الدجاج')
    ),
    (
      0,
      s('Max', 'ماكس'),
      'dog',
      s('Golden Retriever', 'جولدن ريتريفر'),
      'male',
      5,
      s('Golden', 'ذهبي'),
      '682094100654321',
      ''
    ),
    (
      1,
      s('Simba', 'سيمبا'),
      'cat',
      s('British Shorthair', 'بريتيش شورت هير'),
      'male',
      2,
      s('Grey', 'رمادي'),
      '682094100777001',
      ''
    ),
    (
      2,
      s('Rocky', 'روكي'),
      'dog',
      s('German Shepherd', 'جيرمن شيبرد'),
      'male',
      4,
      s('Black and tan', 'أسود وبني'),
      '985112003456789',
      ''
    ),
    (
      3,
      s('Bella', 'بيلا'),
      'dog',
      s('Pomeranian', 'بومرينيان'),
      'female',
      1,
      s('Orange', 'برتقالي'),
      '682094100888002',
      ''
    ),
    (3, s('Kiwi', 'كيوي'), 'bird', s('Cockatiel', 'كوكاتيل'), 'male', 2, s('Grey and yellow', 'رمادي وأصفر'), '', ''),
    (4, s('Coco', 'كوكو'), 'rabbit', s('Holland Lop', 'هولندي'), 'female', 1, s('Brown', 'بني'), '', ''),
    (
      1,
      s('Mishmish', 'مشمش'),
      'cat',
      s('Scottish Fold', 'سكوتش فولد'),
      'female',
      6,
      s('Cream', 'كريمي'),
      '682094100999003',
      ''
    ),
  ]) {
    final v = Pet(
      partyId: clients[c].id,
      name: name,
      species: species,
      breed: breed,
      sex: sex,
      neutered: years > 1,
      birthDate: DateTime(now.year - years, (now.month + c * 2) % 12 + 1, 10),
      color: color,
      weight: switch (species) { 'dog' => 8.0 + years * 5, 'cat' => 4.2, 'rabbit' => 1.8, _ => 0.1 },
      microchip: chip.isEmpty ? null : chip,
      chipDate: chip.isEmpty ? null : DateTime(now.year - years + 1, 3, 1),
      chipSite: chip.isEmpty ? null : s('Left side of the neck', 'الجانب الأيسر من الرقبة'),
      tagNo: 'T-${1000 + pets.length}',
      allergies: allergies.isEmpty ? null : allergies,
      behavior: species == 'dog' && years > 3 ? s('Nervous with dryers', 'يتوتر من المجفف') : null,
      nextDate: pets.length.isEven ? now.add(Duration(days: pets.length)) : null,
    );
    if (pets.length < 2) v.passportNo = await Db.nextPassportNo();
    await Db.savePet(v);
    pets.add(v);
  }
  demo.petShown = pets[0].id!;

  // Vaccines: some given, a few due this week.
  for (final (i, v) in pets.indexed) {
    if (v.species != 'dog' && v.species != 'cat') continue;
    await Db.saveVaccination(Vaccination(
        petId: v.id!,
        name: s('Rabies', 'السعار'),
        maker: 'Nobivac',
        batch: 'RB-${220 + i}',
        vet: vet.name,
        given: now.subtract(Duration(days: 360 - i)),
        nextDue: now.add(Duration(days: 5 + i * 3))));
    await Db.saveVaccination(Vaccination(
        petId: v.id!,
        name: v.species == 'cat' ? s('Tricat', 'الثلاثي للقطط') : s('DHPPi', 'الخماسي للكلاب'),
        maker: 'MSD',
        batch: 'CV-${410 + i}',
        vet: vet.name,
        given: now.subtract(const Duration(days: 60)),
        nextDue: now.add(const Duration(days: 305))));
    await Db.saveVaccination(Vaccination(
        petId: v.id!,
        kind: 'deworm',
        name: 'Drontal',
        given: now.subtract(const Duration(days: 30)),
        nextDue: now.add(const Duration(days: 60))));
  }

  JobItem line(Product pr, {Staff? by, bool ok = true}) => lineFrom(pr, staff: by)..approved = ok;
  final orders = [
    (
      0,
      'grooming',
      'repair',
      true,
      s('Full grooming and nails', 'تجميل كامل وقص الأظافر'),
      s('Matted coat behind the ears', 'فرو متشابك خلف الأذنين'),
      [
        line(p('Full grooming, cat', 'تجميل كامل للقطط'), by: groomer),
        line(p('De-matting (per 15 min)', 'فك التشابك (لكل 15 دقيقة)'), by: groomer)..qty = 2,
        line(p('Nail trimming', 'قص الأظافر'), by: groomer),
      ]
    ),
    (
      1,
      'vet',
      'approval',
      false,
      s('Itching and scratching ears', 'حكة وحك الأذنين'),
      s('Ear mites, mild skin redness', 'عث الأذن واحمرار خفيف في الجلد'),
      [
        line(p('Vet consultation', 'كشف بيطري'), by: vet),
        line(p('Flea and tick drops (3 doses)', 'قطرات البراغيث والقراد (3 جرعات)')),
        line(p('Ear cleaning', 'تنظيف الأذنين'), by: vet),
      ]
    ),
    (2, 'grooming', 'received', false, s('Bath and blow-dry', 'استحمام وتجفيف'), null, <JobItem>[]),
    (
      3,
      'training',
      'repair',
      false,
      s('Leash walking', 'المشي بالمقود'),
      null,
      [
        line(p('Obedience training session', 'جلسة تدريب طاعة')),
      ]
    ),
    (
      4,
      'grooming',
      'ready',
      false,
      s('Haircut and bath', 'قص الشعر واستحمام'),
      null,
      [
        line(p('Full grooming, small dog', 'تجميل كامل للكلاب الصغيرة'), by: groomer),
        line(p('Pet shampoo (250 ml)', 'شامبو للحيوانات (250 مل)')),
      ]
    ),
    (7, 'vet', 'diagnosis', true, s('Not eating since yesterday', 'لا تأكل منذ الأمس'), null, <JobItem>[]),
  ];
  for (final (i, (pi, kind, status, urgent, complaint, diagnosis, items)) in orders.indexed) {
    final v = pets[pi];
    final j = Job(
      date: now.subtract(Duration(hours: 5 - i)),
      kind: kind,
      partyId: v.partyId,
      petId: v.id,
      weight: v.weight,
      temp: kind == 'vet' ? 38.9 : null,
      heart: kind == 'vet' ? (v.species == 'cat' ? 160 : 110) : null,
      resp: kind == 'vet' ? 28 : null,
      status: status,
      urgent: urgent,
      bay: kind == 'vet' ? s('Exam room 1', 'غرفة الكشف 1') : s('Table ${i % 2 + 1}', 'طاولة ${i % 2 + 1}'),
      staffId: me.id,
      handlerId: kind == 'vet' ? vet.id : groomer.id,
      promisedAt: now.add(Duration(minutes: urgent ? 45 : 90 + i * 30)),
      complaint: complaint,
      diagnosis: diagnosis,
      treatment: kind == 'vet' && diagnosis != null
          ? s('Ear drops for 7 days, re-check in 2 weeks', 'قطرة أذن لمدة 7 أيام ومراجعة بعد أسبوعين')
          : null,
      meds: kind == 'vet' && diagnosis != null
          ? [
              Med(
                  drug: 'Otomax',
                  dose: s('4 drops', '4 قطرات'),
                  frequency: s('twice a day', 'مرتين يومياً'),
                  duration: s('7 days', '7 أيام'),
                  route: 'ear'),
              Med(
                  drug: 'Apoquel 5.4 mg',
                  dose: s('1 tablet', 'قرص واحد'),
                  frequency: s('once a day', 'مرة يومياً'),
                  duration: s('14 days', '14 يوماً'),
                  route: 'oral'),
            ]
          : const [],
      inspection: {
        for (final pt in inspectionPoints) pt: 'ok',
        'coat': i == 0 ? 'now' : 'ok',
        'ears': kind == 'vet' ? 'now' : 'soon',
        'nails': 'soon',
      },
      bodyNotes: s('Red collar and leash', 'طوق ومقود أحمر'),
      items: items,
    );
    await Db.saveJob(j);
    if (status == 'repair' || status == 'ready') {
      await Db.setJob(j.id!, {'approved_at': now.subtract(const Duration(hours: 1)).toIso8601String()});
    }
    if (i == 0) demo.jobShown = j.id!;
    if (i == 1) demo.vetShown = j.id!;
    if (status == 'ready') {
      final (tax, total) = app.applyTax(j.approvedTotal);
      await Db.saveSale(Sale(
        date: now.subtract(const Duration(minutes: 30)),
        partyId: v.partyId,
        staffId: me.id,
        subtotal: j.approvedTotal,
        tax: tax,
        total: total,
        paid: total,
        method: 'card',
        jobId: j.id,
        petId: v.id,
        items: [for (final it in j.approvedItems) it.toSaleItem()],
      ));
    }
  }

  // Shop sales of food and accessories.
  for (final (c, items) in [
    (
      1,
      [
        (p('Dry cat food, adult (2 kg)', 'طعام قطط جاف للبالغين (2 كجم)'), 2.0),
        (p('Cat litter, clumping (10 L)', 'رمل قطط متكتل (10 لتر)'), 1.0)
      ]
    ),
    (
      2,
      [
        (p('Dry dog food, adult (3 kg)', 'طعام كلاب جاف للبالغين (3 كجم)'), 1.0),
        (p('Dog dental chews (7 pcs)', 'عظام أسنان للكلاب (7 قطع)'), 3.0)
      ]
    ),
    (4, [(p('Holland lop rabbit', 'أرنب هولندي'), 1.0), (p('Pet carrier (medium)', 'حقيبة نقل حيوانات (وسط)'), 1.0)]),
  ]) {
    final lines = [
      for (final (pr, q) in items)
        SaleItem(
            productId: pr.id,
            name: pr.name,
            qty: q,
            price: pr.price,
            cost: pr.cost,
            kind: pr.kind,
            guaranteeDays: pr.guaranteeDays)
    ];
    final sub = lines.fold(0.0, (a, l) => a + l.total);
    final (tax, total) = app.applyTax(sub);
    await Db.saveSale(Sale(
        date: now.subtract(Duration(hours: 2 + c)),
        partyId: clients[c].id,
        staffId: me.id,
        subtotal: sub,
        tax: tax,
        total: total,
        paid: total,
        method: c.isEven ? 'cash' : 'card',
        items: lines));
  }

  // Boarding: three pets staying, one arriving tomorrow.
  final kennels = await Db.kennels();
  Kennel k(String kind, int n) => kennels.where((x) => x.kind == kind).elementAt(n);
  final day = DateTime(now.year, now.month, now.day);
  for (final (pi, kennel, from, to, status) in [
    (3, k('dog', 0), -2, 2, 'in'),
    (2, k('cat', 0), -1, 0, 'in'),
    (5, k('bird', 0), -3, 4, 'in'),
    (1, k('dog', 1), 1, 5, 'booked'),
  ]) {
    final v = pets[pi];
    final st = Stay(
        partyId: v.partyId,
        petId: v.id,
        kennelId: kennel.id,
        checkIn: day.add(Duration(days: from, hours: 10)),
        checkOutPlan: day.add(Duration(days: to, hours: 12)),
        rate: kennel.rate,
        status: status,
        vaccinesOk: true,
        feeding: s('Own food, twice a day', 'طعامه الخاص، مرتين يومياً'),
        medication: pi == 3 ? s('Joint supplement with breakfast', 'مكمل للمفاصل مع الفطور') : null,
        belongings: s('Bed and favourite toy', 'سرير ولعبته المفضلة'),
        emergencyName: s('Ahmed', 'أحمد'),
        emergencyPhone: '0500000002');
    await Db.saveStay(st);
    if (pi == 3) demo.stayShown = st.id!;
    if (status == 'in') {
      for (final (h, kind, note) in [
        (8, 'fed', s('Ate all of it', 'أكل كل الوجبة')),
        (9, 'walk', s('20 minutes, happy', '20 دقيقة، سعيد')),
        (13, 'play', s('Played with the ball', 'لعب بالكرة')),
      ]) {
        await Db.addStayLog(
            StayLog(stayId: st.id!, at: day.add(Duration(hours: h)), kind: kind, note: note, staffId: keeper.id));
      }
    }
  }

  // Certificates.
  demo.certShown = await Db.saveCertificate(Certificate(
      petId: pets[0].id!,
      kind: 'travel',
      issued: now.subtract(const Duration(days: 1)),
      validUntil: now.add(const Duration(days: 9)),
      destination: s('Cairo, Egypt', 'القاهرة، مصر'),
      issuer: vet.name,
      findings: s('• Clinically healthy and fit to travel\n• Rabies vaccination valid\n• Identified by microchip',
          '• سليم سريرياً ولائق للسفر\n• تطعيم السعار ساري المفعول\n• معرّف بشريحة إلكترونية')));
  await Db.saveCertificate(
      Certificate(petId: pets[1].id!, kind: 'health', issued: now.subtract(const Duration(days: 3)), issuer: vet.name));
  await Db.saveCertificate(Certificate(
      petId: pets[6].id!, kind: 'ownership', issued: now.subtract(const Duration(days: 2)), newOwnerId: clients[4].id));

  // Bookings today.
  for (final (h, c, pi, kind, staff, note) in [
    (9, 1, 7, 'vet', vet, s('Check-up and vaccine', 'فحص عام وتطعيم')),
    (11, 0, 1, 'grooming', groomer, s('Full grooming', 'تجميل كامل')),
    (14, 3, 4, 'pickup', driver, s('Pet taxi from home', 'نقل من المنزل')),
    (17, 2, 3, 'training', groomer, s('Obedience', 'الطاعة')),
  ]) {
    await Db.saveAppointment(Appointment(
        start: day.add(Duration(hours: h)),
        name: clients[c].name,
        phone: clients[c].phone,
        partyId: clients[c].id,
        petId: pets[pi].id,
        staffId: staff.id,
        kind: kind,
        note: note,
        address: kind == 'pickup' ? s('Olaya, Riyadh', 'العليا، الرياض') : null));
  }

  // Messages already sent.
  for (final (c, pi, channel, topic, text) in [
    (
      0,
      0,
      'whatsapp',
      'received',
      s('Hello Omar, Luna is checked in for grooming.', 'مرحباً عمر، تم استلام لونا للتجميل.')
    ),
    (
      2,
      3,
      'whatsapp',
      'boarding',
      s('Hello Khalid, Rocky ate well and enjoyed his walk.', 'مرحباً خالد، أكل روكي جيداً واستمتع بنزهته.')
    ),
    (
      3,
      4,
      'sms',
      'reminder',
      s('Reminder: Bella\'s grooming is today at 2 PM.', 'تذكير: موعد تجميل بيلا اليوم الساعة 2 ظهراً.')
    ),
  ]) {
    await Db.logMessage(MessageLog(
        at: now.subtract(Duration(hours: c + 1)),
        partyId: clients[c].id,
        petId: pets[pi].id,
        channel: channel,
        topic: topic,
        to: clients[c].phone!,
        text: text));
  }
  await Db.saveExpense(
      Expense(date: now.subtract(const Duration(days: 1)), category: s('Rent', 'إيجار'), amount: 6000));
  await app.set('onboarded', '1');
  return demo;
}
