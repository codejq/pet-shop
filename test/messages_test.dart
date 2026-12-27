import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pet_shop_manager/booking.dart';
import 'package:pet_shop_manager/care.dart';
import 'package:pet_shop_manager/models.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('booking confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      petName: 'Max',
      note: 'bath and nails',
      staffName: 'Sami',
      jobId: 42,
      kind: 'grooming',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, contains('Max'));
      expect(m, isNot(contains('{')));
      expect(m, isNot(contains('ak_')));
    }
    expect(confirm, contains('bath and nails'));
    expect(confirm, isNot(remind));
  });

  test('a booking without a pet or note leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(contains('  ')));
    expect(m, isNot(endsWith(' ')));
  });

  Job job() => Job(
        id: 42,
        date: DateTime(2026, 12, 9, 10),
        kind: 'grooming',
        partyName: 'Huda',
        petName: 'Luna',
        promisedAt: DateTime(2026, 12, 9, 12),
        items: [
          JobItem(name: 'Full grooming', kind: 'service', price: 150),
          JobItem(name: 'Flea bath', kind: 'service', price: 80, approved: false),
        ],
      );

  test('service order messages fill every field', () {
    final j = job();
    for (final key in ['received_msg', 'ready_msg', 'estimate_msg', 'thanks_msg']) {
      final m = jobMessage(j, key: key);
      expect(m, contains('Huda'), reason: key);
      expect(m, contains('Luna'), reason: key);
      expect(m, isNot(contains('{')), reason: key);
    }
    expect(jobMessage(j, key: 'received_msg'), contains('00042'));
    expect(jobMessage(j, due: 100), contains('100'));
    final est = estimateText(j);
    expect(est, contains('Full grooming'));
    expect(est, contains('Flea bath'), reason: 'the estimate lists every line');
    expect(est, contains('230'));
  });

  test('a follow-up visit is free in its messages', () {
    final j = job()..followUpOf = 7;
    expect(j.followUp, isTrue);
    expect(jobMessage(j), isNot(contains('150')));
  });

  test('reminders for vaccines, visits, birthdays and boarding fill every field', () {
    final v = Pet(name: 'Luna', partyName: 'Huda', nextDate: DateTime(2027, 3, 1), birthDate: DateTime(2023, 12, 20));
    final due = petDueMessage(v);
    expect(due, contains('Luna'));
    expect(due, contains('2027/03/01'));
    expect(due, isNot(contains('{')));
    final x = Vaccination(
        petId: 1,
        petName: 'Luna',
        partyName: 'Huda',
        name: 'Rabies',
        given: DateTime(2026, 3, 1),
        nextDue: DateTime(2027, 3, 1));
    final vm = vaccineDueMessage(x);
    expect(vm, contains('Rabies'));
    expect(vm, contains('2027/03/01'));
    expect(vm, isNot(contains('{')));
    final b = birthdayMessage(v, DateTime(2026, 12, 20));
    expect(b, contains('3'), reason: 'turns 3 today');
    expect(b, isNot(contains('{')));
    final s = Stay(
        petName: 'Luna',
        partyName: 'Huda',
        kennelName: 'Cat suite 1',
        checkIn: DateTime(2026, 12, 1, 10),
        checkOutPlan: DateTime(2026, 12, 4, 12),
        rate: 60);
    for (final key in ['boarding_in_msg', 'boarding_update_msg', 'boarding_out_msg']) {
      final m = stayMessage(s, key: key, update: 'ate well');
      expect(m, contains('Luna'), reason: key);
      expect(m, isNot(contains('{')), reason: key);
    }
    expect(stayMessage(s, key: 'boarding_out_msg'), contains('180'));
    expect(stayMessage(s, key: 'boarding_update_msg', update: 'ate well'), contains('ate well'));
  });

  test('a booking round trips through the database map', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        jobId: 4,
        petId: 9,
        address: 'Olaya',
        reminded: true,
        kind: 'delivery');
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    expect(a.trip, isTrue);
    final b = Appointment.fromMap({...a.toMap(), 'id': 5, 'staff_name': 'Sami', 'pet_name': 'Max'});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffName, 'Sami');
    expect(b.jobId, 4);
    expect(b.petId, 9);
    expect(b.petName, 'Max');
    expect(b.reminded, isTrue);
    expect(b.kind, 'delivery');
    expect(b.open, isTrue);
    expect(Appointment.fromMap({'start': '2026-01-01T08:00:00.000'}).kind, 'grooming');
    expect(Appointment(start: DateTime(2026), name: '', kind: 'vet').jobKind, 'vet');
    expect(Appointment(start: DateTime(2026), name: '', kind: 'boarding').jobKind, 'grooming');
    expect(Appointment(start: DateTime(2026), name: '').trip, isFalse);
  });

  test('invoice and order lines keep kind, note, staff, commission and guarantee', () {
    final it = SaleItem(
        name: 'Budgerigar',
        qty: 1,
        price: 60,
        cost: 35,
        kind: 'animal',
        note: 'Ring 14',
        staffId: 3,
        commissionPct: 5,
        guaranteeDays: 7);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.kind, 'animal');
    expect(back.isAnimal, isTrue);
    expect(back.note, 'Ring 14');
    expect(back.staffId, 3);
    expect(back.commissionPct, 5);
    expect(back.staffName, 'Sara');
    expect(back.guaranteeDays, 7);
    final j = JobItem(name: 'Flea bath', kind: 'service', price: 80, approved: false, staffId: 2, staffName: 'Ali');
    final jb = JobItem.fromMap({...j.toMap(), 'staff_name': 'Ali'});
    expect(jb.approved, isFalse);
    expect(jb.kind, 'service');
    expect(j.copy().staffName, 'Ali');
    expect(j.toSaleItem().kind, 'service');
  });

  test('a price list item round trips', () {
    final p = Product(
        name: 'Cat food',
        kind: 'product',
        barcode: '6281000100011',
        brand: 'Royal Canin',
        species: 'cat',
        price: 95,
        expiry: DateTime(2027, 6, 1));
    final back = Product.fromMap({...p.toMap(), 'id': 1});
    expect(back.kind, 'product');
    expect(back.brand, 'Royal Canin');
    expect(back.species, 'cat');
    expect(back.expiry, DateTime(2027, 6, 1));
    expect(Product(name: 'Grooming', kind: 'service').isService, isTrue);
    expect(Product(name: 'Rabbit', kind: 'animal', guaranteeDays: 14).isAnimal, isTrue);
  });

  test('the service order moves through the shop', () {
    Job j(String st) => Job(date: DateTime(2026), status: st);
    expect(j('received').nextStatus, 'diagnosis');
    expect(j('diagnosis').nextStatus, 'approval');
    expect(j('approval').nextStatus, 'repair');
    expect(j('parts').nextStatus, 'repair');
    expect(j('repair').nextStatus, 'ready');
    expect(j('ready').nextStatus, 'delivered');
    expect(j('delivered').nextStatus, isNull);
    expect(Job(date: DateTime(2026), voided: true).nextStatus, isNull);
    final late = Job(date: DateTime(2026), promisedAt: DateTime(2026, 1, 2));
    expect(late.isLate(DateTime(2026, 1, 3)), isTrue);
    expect(late.isLate(DateTime(2026, 1, 1)), isFalse);
    expect(Job(date: DateTime(2026), status: 'ready', promisedAt: DateTime(2026, 1, 2)).isLate(DateTime(2026, 2)),
        isFalse);
    expect(Job(id: 7, date: DateTime(2026)).ticket, '00007');
  });

  test('a service order round trips with its health check, vitals and medicines', () {
    final j = Job(
        date: DateTime(2026, 12, 9),
        kind: 'vet',
        partyId: 1,
        petId: 2,
        weight: 4.5,
        temp: 38.6,
        heart: 120,
        resp: 24,
        inspection: {'ears': 'now', 'coat': 'soon'},
        urgent: true,
        followUpOf: 5,
        nextDate: DateTime(2026, 12, 23),
        meds: [Med(drug: 'Otomax', dose: '4 drops', frequency: 'twice a day', duration: '7 days', route: 'ear')]);
    final b = Job.fromMap({...j.toMap(), 'id': 9, 'pet_name': 'Luna', 'pet_species': 'cat'});
    expect(b.kind, 'vet');
    expect(b.isVet, isTrue);
    expect(b.inspection, {'ears': 'now', 'coat': 'soon'});
    expect(b.findings, ['coat', 'ears'], reason: 'in the checklist order');
    expect(b.weight, 4.5);
    expect(b.temp, 38.6);
    expect(b.heart, 120);
    expect(b.resp, 24);
    expect(b.urgent, isTrue);
    expect(b.followUp, isTrue);
    expect(b.nextDate, DateTime(2026, 12, 23));
    expect(b.petName, 'Luna');
    expect(b.meds.single.drug, 'Otomax');
    expect(b.meds.single.route, 'ear');
    expect(Job.decodeInspection('not json'), isEmpty);
  });

  test('a pet: chip key, label and what is due', () {
    final v = Pet(
        name: 'Luna',
        species: 'cat',
        breed: 'Persian',
        microchip: '682 0941 0012 3456',
        nextDate: DateTime(2026, 5, 1));
    expect(Pet.chipKey(' 682-0941 0012 3456 '), '682094100123456');
    expect(v.due(DateTime(2026, 4, 1)), isFalse);
    expect(v.due(DateTime(2026, 5, 2)), isTrue);
    final back = Pet.fromMap({...v.toMap(), 'id': 3});
    expect(back.name, 'Luna');
    expect(back.breed, 'Persian');
    expect(v.toMap()['chip_key'], '682094100123456');
    expect(Pet(name: 'X', species: 'dog').breedOr((k) => k), 'sp_dog');
  });

  test('a stay: nights, total and overdue', () {
    final s = Stay(checkIn: DateTime(2026, 12, 1, 18), checkOutPlan: DateTime(2026, 12, 4, 10), rate: 90, status: 'in');
    expect(s.nights(), 3);
    expect(s.total(), 270);
    expect(s.overdue(DateTime(2026, 12, 4, 20)), isFalse);
    expect(s.overdue(DateTime(2026, 12, 5, 9)), isTrue);
    expect(Stay(checkIn: DateTime(2026, 12, 1, 8), checkOutPlan: DateTime(2026, 12, 1, 18)).nights(), 1,
        reason: 'daycare counts one');
    final back = Stay.fromMap({...s.toMap(), 'id': 2});
    expect(back.nights(), 3);
    expect(back.staying, isTrue);
  });

  test('a vaccine is due inside the reminder window', () {
    final x = Vaccination(petId: 1, name: 'Rabies', given: DateTime(2026, 1, 1), nextDue: DateTime(2026, 12, 10));
    expect(x.due(DateTime(2026, 12, 1)), isFalse);
    expect(x.due(DateTime(2026, 12, 1), 14), isTrue);
    expect(Vaccination.fromMap({...x.toMap(), 'id': 1}).name, 'Rabies');
  });
}
