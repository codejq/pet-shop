import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/care.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/models.dart';
import 'package:pet_shop_manager/print_docs.dart';
import 'package:pet_shop_manager/samples.dart';
import 'package:pet_shop_manager/screens/sell.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A pet's life at the shop on a real SQLite file: its file and ID, a
/// grooming visit from check-in to hand-over, a vet visit with medicines,
/// vaccines and reminders, boarding, certificates and ownership, prepaid
/// credit, the board and cancelling.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Party huda;
  late Pet luna;

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('care');
    Db.overridePath = '${dir.path}/care.db';
    await app.load();
    await app.set('lang', 'en');
    await app.set('sound', '0');
    await addSamplePriceList();
    huda = Party(kind: 'C', name: 'Huda', phone: '0551234567', address: 'Al Malqa', idNo: '1012345678');
    await Db.saveParty(huda);
    luna = Pet(
        partyId: huda.id,
        name: 'Luna',
        species: 'cat',
        breed: 'Persian',
        sex: 'female',
        birthDate: DateTime(2022, 3, 1),
        microchip: '682 094 100 123 456',
        tagNo: 'T-77',
        allergies: 'Chicken');
    await Db.savePet(luna);
  });

  Future<Party> customer() async => (await Db.party(huda.id!))!;
  Future<Product> item(String name) async => (await Db.products(q: name)).first;

  /// A pet checked in for [kind] with a request and its health check.
  Future<Job> checkIn({String kind = 'grooming', DateTime? promised, Pet? pet}) async {
    final v = pet ?? luna;
    final j = Job(
      date: DateTime.now(),
      kind: kind,
      partyId: v.partyId,
      petId: v.id,
      weight: 4.2,
      complaint: kind == 'vet' ? 'Scratching ears' : 'Full grooming',
      inspection: {'coat': 'now', 'ears': 'soon', 'eyes': 'ok'},
      promisedAt: promised ?? promisedAt(DateTime.now(), kind: kind),
      bay: 'Table 2',
    );
    await Db.saveJob(j);
    return (await Db.job(j.id))!;
  }

  test('the sample price list has products, services, animals and kennels', () async {
    final all = await Db.products();
    expect(all.where((p) => p.isService).length, greaterThan(15));
    final products = await Db.products(kind: 'product');
    expect(products.every((p) => p.trackStock && (p.barcode ?? '').isNotEmpty), isTrue);
    expect(products.where((p) => p.expiry != null), isNotEmpty);
    final animals = await Db.products(kind: 'animal');
    expect(animals.every((p) => p.guaranteeDays > 0 && p.species != null), isTrue);
    expect(await Db.categories(), contains('Grooming'));
    expect((await Db.kennels()).length, 7);
    // Found by barcode and brand too.
    expect((await Db.products(q: '6281000100011')).single.name, contains('cat food'));
    expect((await Db.products(q: 'Royal Canin')).length, 2);
    final line = lineFrom(await item('Full grooming, cat'));
    expect(line.price, 150);
    expect(line.kind, 'service');
  });

  test('a pet is found by chip, tag, name or owner however it is typed', () async {
    expect((await Db.petByCode('682094100123456'))?.id, luna.id);
    expect((await Db.petByCode('682-0941-0012-3456'))?.id, luna.id);
    expect((await Db.petByCode('T-77'))?.id, luna.id);
    expect((await Db.petByCode('PET${luna.id}'))?.id, luna.id);
    expect(await Db.petByCode('682094100123456', except: luna.id), isNull);
    expect((await Db.pets(q: 'lun')).single.id, luna.id);
    expect((await Db.pets(q: 'Huda')).single.id, luna.id);
    expect((await Db.pets(partyId: huda.id)).length, 1);
    final v = (await Db.pet(luna.id))!;
    expect(v.partyName, 'Huda');
    expect(v.hasAllergies, isTrue);
    expect(validMicrochip(v.microchip!), isTrue);
    expect(validMicrochip('12345'), isFalse);
    expect(chipOrigin(v.microchip), ('country', '682'));
    expect(chipOrigin('985112003456789')?.$1, 'maker');
    expect(ageText(DateTime(2022, 3, 1), DateTime(2026, 12, 1)), '4 ${tr('years')}');
    expect(ageText(DateTime(2026, 5, 10), DateTime(2026, 12, 20)), '7 ${tr('months')}');
    expect((await Db.parties('C', q: 'Luna')).map((p) => p.id), contains(huda.id),
        reason: 'owners are found by pet name');
  });

  test('passport numbers count up in the year', () async {
    final year = DateTime.now().year;
    expect(await Db.nextPassportNo(), 'PP-$year-00001');
    luna.passportNo = await Db.nextPassportNo();
    await Db.savePet(luna);
    expect(await Db.nextPassportNo(), 'PP-$year-00002');
    expect((await Db.petByCode('PP-$year-00001'))?.id, luna.id);
  });

  test('a grooming visit: check-in, estimate, approval, invoice, payment and hand-over', () async {
    final shampoo = await item('Pet shampoo');
    final stock = shampoo.stock;
    var j = await checkIn();
    expect(j.status, 'received');
    expect(j.petName, 'Luna');
    expect(j.petAllergies, 'Chicken');
    expect(j.findings, ['coat', 'ears']);
    expect((await Db.jobByCode('682094100123456'))?.id, j.id, reason: 'a chip opens its pet\'s open order');

    await Db.setJobStatus(j.id!, 'diagnosis');
    j = (await Db.job(j.id))!;
    j.diagnosis = 'Matted coat behind the ears';
    j.items.addAll([
      lineFrom(await item('Full grooming, cat')),
      lineFrom(await item('De-matting'), qty: 2),
      lineFrom(shampoo),
    ]);
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'approval');
    j = (await Db.job(j.id))!;
    expect(j.items.length, 3);
    expect(j.estimate, 150 + 80 + 35);
    expect(j.nextStatus, 'repair');

    // The owner says no to the extra de-matting.
    j.items[1].approved = false;
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'repair');
    j = (await Db.job(j.id))!;
    expect(j.approvedAt, isNotNull);
    expect(j.approvedTotal, 185);
    expect(j.servicesTotal, 150);
    expect(j.productsTotal, 35);
    expect(j.hasDeclined, isTrue);
    await Db.setJobStatus(j.id!, 'ready');
    j = (await Db.job(j.id))!;
    expect(j.readyAt, isNotNull);

    // The invoice: the approved lines only, part paid now.
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final cart = Cart()
      ..setCustomer(await customer())
      ..fromJob(j);
    expect(cart.lines.length, 2);
    expect(cart.total, r2(185 * 1.15));
    final id = await Db.saveSale(Sale(
      date: DateTime.now(),
      partyId: huda.id,
      subtotal: cart.subtotal,
      tax: cart.tax,
      total: cart.total,
      paid: 100,
      method: 'cash',
      items: cart.items(),
      jobId: j.id,
      petId: j.petId,
    ));
    j = (await Db.job(j.id))!;
    expect(j.saleId, id);
    final s = (await Db.sale(id))!;
    expect(s.petName, 'Luna');
    expect((await customer()).balance, r2(s.total - 100));
    expect((await Db.products(q: 'Pet shampoo')).first.stock, stock - 1, reason: 'products leave stock');
    expect(await Db.voidJob(j.id!), isFalse, reason: 'an invoiced order stays');

    // The rest is paid, and the pet goes home with its next grooming set.
    await Db.payInvoice(id, 1000, 'card');
    expect((await customer()).balance, 0);
    await Db.setJob(j.id!, {'next_date': DateTime(2027, 2, 1).toIso8601String()});
    await Db.setJobStatus(j.id!, 'delivered');
    j = (await Db.job(j.id))!;
    expect(j.open, isFalse);
    expect(j.deliveredAt, isNotNull);
    final v = (await Db.pet(luna.id))!;
    expect(v.nextDate, DateTime(2027, 2, 1));
    expect((await Db.petsDue(by: DateTime(2027, 2, 2))).map((x) => x.id), contains(luna.id));
    expect((await Db.petsDue(by: DateTime(2027, 1, 1))).map((x) => x.id), isNot(contains(luna.id)));
    await app.set('tax_mode', 'none');
    expect((await Db.jobs(petId: luna.id)).map((x) => x.id), contains(j.id));
  });

  test('a vet visit with medicines, a vaccine and a free follow-up', () async {
    final vet = Staff(name: 'Dr. Sami', role: 'vet', licence: 'VET-123');
    await Db.saveStaff(vet);
    expect((await Db.vets()).single.name, 'Dr. Sami');
    expect((await Db.handlers()).map((s) => s.id), contains(vet.id));
    var j = await checkIn(kind: 'vet');
    j
      ..handlerId = vet.id
      ..temp = 38.9
      ..heart = 140
      ..diagnosis = 'Ear mites'
      ..meds = [Med(drug: 'Otomax', dose: '4 drops', frequency: 'twice a day', duration: '7 days', route: 'ear')]
      ..items.add(lineFrom(await item('Vet consultation')));
    await Db.saveJob(j);
    j = (await Db.job(j.id))!;
    expect(j.handlerName, 'Dr. Sami');
    expect(j.meds.single.line(tr), contains('Otomax'));
    expect(prescriptionText(j), contains('Otomax'));
    await Db.saveVaccination(Vaccination(
        petId: luna.id!,
        name: 'Rabies',
        given: DateTime.now(),
        nextDue: DateTime.now().add(const Duration(days: 5)),
        jobId: j.id,
        vet: 'Dr. Sami'));
    final due = await Db.vaccinesDue(by: DateTime.now().add(const Duration(days: 7)));
    expect(due.single.petName, 'Luna');
    expect(due.single.partyPhone, '0551234567');
    expect(vaccineDueMessage(due.single), contains('Rabies'));
    // A newer dose of the same vaccine replaces the one due.
    await Db.saveVaccination(Vaccination(
        petId: luna.id!,
        name: 'Rabies',
        given: DateTime.now(),
        nextDue: DateTime.now().add(const Duration(days: 365))));
    expect(await Db.vaccinesDue(by: DateTime.now().add(const Duration(days: 7))), isEmpty);
    expect((await Db.vaccinations(luna.id!)).length, 2);

    final follow = await checkIn(kind: 'vet');
    follow
      ..followUpOf = j.id
      ..items.add(lineFrom(await item('Follow-up visit')));
    await Db.saveJob(follow);
    final back = (await Db.job(follow.id))!;
    expect(back.followUp, isTrue);
    final cart = Cart()..fromJob(back);
    expect(cart.total, 0);
    await Db.voidJob(follow.id!);
    await Db.voidJob(j.id!);
  });

  test('boarding: book, clash, check in, log, extend, check out and invoice', () async {
    final kennels = await Db.kennels();
    final suite = kennels.firstWhere((k) => k.kind == 'cat');
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day, 10);
    final st = Stay(
        partyId: huda.id,
        petId: luna.id,
        kennelId: suite.id,
        checkIn: day,
        checkOutPlan: day.add(const Duration(days: 3)),
        rate: suite.rate,
        feeding: 'Own food twice a day');
    await Db.saveStay(st);
    final other = Pet(partyId: huda.id, name: 'Milo', species: 'cat');
    await Db.savePet(other);
    final clash = Stay(
        petId: other.id,
        kennelId: suite.id,
        checkIn: day.add(const Duration(days: 1)),
        checkOutPlan: day.add(const Duration(days: 5)));
    expect((await Db.kennelClash(clash))?.petName, 'Luna');
    clash.kennelId = kennels.firstWhere((k) => k.kind == 'cat' && k.id != suite.id).id;
    expect(await Db.kennelClash(clash), isNull);

    await Db.setStay(st.id!, {'status': 'in'});
    var s = (await Db.stay(st.id))!;
    expect(s.staying, isTrue);
    expect(s.kennelName, suite.name);
    expect((await Db.occupancy())[suite.id]?.id, st.id);
    expect((await Db.board()).boarding, greaterThanOrEqualTo(1));
    await Db.addStayLog(StayLog(stayId: st.id!, at: DateTime.now(), kind: 'fed', note: 'ate all'));
    await Db.addStayLog(StayLog(stayId: st.id!, at: DateTime.now(), kind: 'play'));
    expect((await Db.stayLogs(st.id!)).length, 2);
    expect(stayMessage(s, key: 'boarding_update_msg', update: 'ate all'), contains('ate all'));

    // One more night, then checked out after lunch on the last day.
    await Db.setStay(st.id!, {'check_out_plan': day.add(const Duration(days: 4)).toIso8601String()});
    s = (await Db.stay(st.id))!;
    expect(s.nights(), 4);
    final out = day.add(const Duration(days: 4, hours: 3));
    final cart = Cart()
      ..setCustomer(await customer())
      ..fromStay(s, at: out);
    expect(cart.lines.single.qty, 4);
    expect(cart.total, 4 * suite.rate);
    final id = await Db.saveSale(Sale(
        date: out,
        partyId: huda.id,
        subtotal: cart.subtotal,
        total: cart.total,
        paid: cart.total,
        items: cart.items(),
        stayId: s.id,
        petId: s.petId));
    await Db.setStay(st.id!, {'status': 'out', 'check_out': out.toIso8601String()});
    s = (await Db.stay(st.id))!;
    expect(s.saleId, id);
    expect(s.open, isFalse);
    expect((await Db.stays(petId: luna.id)).single.id, st.id);
    expect((await Db.occupancy())[suite.id], isNull);
  });

  test('certificates are numbered and an ownership transfer moves the pet', () async {
    final year = DateTime.now().year;
    final hc = Certificate(petId: luna.id!, kind: 'health', issued: DateTime.now(), findings: 'Healthy');
    await Db.saveCertificate(hc);
    expect(hc.no, 'HC-$year-00001');
    final hc2 = Certificate(petId: luna.id!, kind: 'health', issued: DateTime.now());
    await Db.saveCertificate(hc2);
    expect(hc2.no, 'HC-$year-00002');
    final omar = Party(kind: 'C', name: 'Omar', phone: '0559999999');
    await Db.saveParty(omar);
    final bird = Pet(partyId: huda.id, name: 'Kiwi', species: 'bird');
    await Db.savePet(bird);
    final oc = Certificate(petId: bird.id!, kind: 'ownership', issued: DateTime.now(), newOwnerId: omar.id);
    await Db.saveCertificate(oc);
    expect(oc.no, startsWith('OC-'));
    expect((await Db.pet(bird.id))!.partyId, omar.id);
    expect((await Db.certificates(petId: bird.id)).single.no, oc.no);
    await Db.voidCertificate(hc2.id!);
    expect((await Db.certificate(hc2.id!))!.voided, isTrue);
  });

  test('cancelling an invoice frees its order', () async {
    final j = await checkIn();
    j.items.add(JobItem(name: 'Nail trimming', kind: 'service', price: 30));
    await Db.saveJob(j);
    final id = await Db.saveSale(Sale(
        date: DateTime.now(),
        partyId: huda.id,
        subtotal: 30,
        total: 30,
        paid: 0,
        method: 'credit',
        items: [for (final i in j.items) i.toSaleItem()],
        jobId: j.id,
        petId: j.petId));
    expect((await customer()).balance, 30);
    await Db.voidSale(id);
    expect((await customer()).balance, 0);
    expect((await Db.job(j.id))!.saleId, isNull);
    expect(await Db.voidJob(j.id!), isTrue);
    expect((await Db.job(j.id))!.voided, isTrue);
  });

  test('prepaid credit pays invoices and the bonus is credit too', () async {
    await Db.topUp(huda.id!, 100, 20);
    expect((await customer()).credit, 120);
    Sale sale(double total, {double paid = 0, String method = 'credit'}) => Sale(
        date: DateTime.now(),
        partyId: huda.id,
        subtotal: total,
        total: total,
        paid: paid,
        method: method,
        items: [SaleItem(name: 'Bath and blow-dry', qty: 1, price: total, cost: 0, kind: 'service')]);
    final a = await Db.saveSale(sale(30, paid: 30, method: 'wallet'));
    expect((await Db.sale(a))!.due, 0);
    expect((await customer()).credit, 90);
    final b = await Db.saveSale(sale(40));
    expect((await customer()).credit, 50, reason: 'the debt nets against the credit');
    await Db.voidSale(a);
    expect((await customer()).credit, 80);
    await Db.voidSale(b);
    expect((await customer()).credit, 120);
    final ledger = await Db.partyLedger(await customer());
    expect(ledger.where((r) => r['type'] == 'topup').length, 1);
    expect(ledger.where((r) => r['type'] == 'bonus').length, 1);
  });

  test('the board counts and finds orders', () async {
    final max = Pet(partyId: huda.id, name: 'Max', species: 'dog', microchip: '985112003456789');
    await Db.savePet(max);
    final late = await checkIn(pet: max, promised: DateTime.now().subtract(const Duration(hours: 2)));
    final ready = await checkIn();
    await Db.setJobStatus(ready.id!, 'ready');
    final waiting = await checkIn(kind: 'vet');
    await Db.setJobStatus(waiting.id!, 'approval');
    final b = await Db.board();
    expect(b.late, greaterThanOrEqualTo(1));
    expect(b.ready, greaterThanOrEqualTo(1));
    expect(b.approval, greaterThanOrEqualTo(1));
    expect(b.received, greaterThanOrEqualTo(1));
    expect(b.inShop, b.received + b.approval + b.repair + b.ready);
    final inShop = await Db.jobs(statuses: ['received', 'diagnosis', 'approval', 'repair', 'parts']);
    expect(inShop.first.id, late.id, reason: 'late orders first');
    expect((await Db.jobs(q: 'Max')).single.id, late.id);
    expect((await Db.jobs(kind: 'vet')).map((x) => x.id), contains(waiting.id));
    expect((await Db.jobs(q: '0551234567')).length, greaterThanOrEqualTo(3));
    expect((await Db.jobByCode('JOB${ready.id}'))?.id, ready.id);
    expect((await Db.jobByCode(ticketOf(ready.id)))?.id, ready.id);
    expect((await Db.jobByCode('985112003456789'))?.id, late.id);
    expect(await Db.jobByCode('nothing'), isNull);
  });

  test('a pet taxi booking follows its order and is cancelled with it', () async {
    final j = await checkIn();
    await Db.saveAppointment(
        Appointment(start: DateTime.now(), name: 'Huda', kind: 'delivery', jobId: j.id, petId: luna.id));
    final trips = await Db.jobAppointments(j.id!);
    expect(trips.single.petName, 'Luna');
    await Db.voidJob(j.id!);
    expect((await Db.jobAppointments(j.id!)).single.status, 'cancelled');
  });

  test('a customer is found by phone, whatever its format', () async {
    expect((await Db.customerByPhone('+966 55 123 4567'))?.id, huda.id);
    expect(await Db.customerByPhone('+966 55 123 4567', except: huda.id), isNull);
    expect(await Db.deleteParty(huda.id!), isFalse, reason: 'she has pets and orders');
  });

  test('the shop sale cart: lines, discount and tax', () async {
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final food = Product(id: 901, name: 'Cat food', price: 35, kind: 'product', trackStock: true, stock: 10);
    final bath = Product(id: 902, name: 'Bath', price: 30, kind: 'service');
    final c = Cart();
    c.add(food, qty: 4);
    c.add(food);
    c.add(bath);
    expect(c.lines.length, 2, reason: 'the same product merges');
    expect(c.lines.first.qty, 5);
    expect(c.itemsTotal, 35 * 5 + 30);
    c.discountPct = true;
    c.discountValue = 10;
    expect(c.discount, 20.5);
    expect(c.total, r2((205 - 20.5) * 1.15));
    expect(c.items().fold(0.0, (a, i) => a + i.total), c.subtotal);
    await app.set('tax_mode', 'none');
  });

  test('ready time: rounded up to the quarter hour, urgent sooner, daycare all day', () async {
    await app.set('ready_minutes', '120');
    await app.set('urgent_minutes', '45');
    final t = DateTime(2026, 12, 7, 10, 20);
    expect(promisedAt(t), DateTime(2026, 12, 7, 12, 30));
    expect(promisedAt(t, urgent: true), DateTime(2026, 12, 7, 11, 15));
    expect(promisedAt(DateTime(2026, 12, 7, 10)), DateTime(2026, 12, 7, 12));
    expect(promisedAt(DateTime(2026, 12, 7, 8), kind: 'daycare'), DateTime(2026, 12, 7, 16));
  });

  test('the order, estimate, prescription, pet history and statement build', () async {
    final j = await checkIn(kind: 'vet');
    j.items.add(JobItem(name: 'Vet consultation', kind: 'service', price: 150));
    j.items.add(JobItem(name: 'Flea and tick drops', kind: 'product', price: 95, approved: false));
    j.meds = [Med(drug: 'Otomax', dose: '4 drops', frequency: 'twice a day')];
    await Db.saveJob(j);
    final full = (await Db.job(j.id))!;
    for (final pdf in [
      await jobCardPdf(full),
      await jobCardPdf(full, estimate: true),
      await prescriptionPdf(full),
      await petHistoryPdf((await Db.pet(luna.id))!),
      await passportPdf((await Db.pet(luna.id))!),
      await statementPdf(await customer()),
    ]) {
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    }
  });
}
