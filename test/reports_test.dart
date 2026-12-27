import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/models.dart';
import 'package:pet_shop_manager/receipt.dart';
import 'package:pet_shop_manager/reports_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Every report runs its SQL against a real SQLite file with a little data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final from = DateTime(now.year, now.month);
  final to = DateTime(now.year, now.month + 1);

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final f = File(await Db.path());
    if (f.existsSync()) f.deleteSync();
    await app.set('lang', 'en');

    await Db.saveProduct(Product(name: 'Full grooming', category: 'Grooming', kind: 'service', price: 150));
    await Db.saveProduct(
        Product(name: 'Cat food', kind: 'product', price: 10, cost: 6, stock: 2, lowStock: 5, trackStock: true));
    await Db.saveProduct(
        Product(name: 'Budgerigar', kind: 'animal', species: 'bird', price: 60, cost: 35, stock: 4, trackStock: true));
    final ali = await Db.saveParty(Party(kind: 'C', name: 'Ali', phone: '0500000000'));
    final supplier = await Db.saveParty(Party(kind: 'S', name: 'Gulf Pet Supplies'));
    final staff = await Db.saveStaff(Staff(name: 'Sara', role: 'groomer', commission: 10, salary: 3000));
    final pet = await Db.savePet(
        Pet(partyId: ali, name: 'Max', species: 'dog', breed: 'Labrador', microchip: '682094100123456'));
    final day = DateTime(now.year, now.month, 1, 10);
    final job = Job(
      date: day,
      kind: 'grooming',
      partyId: ali,
      petId: pet,
      weight: 30,
      handlerId: staff,
      promisedAt: day.add(const Duration(hours: 2)),
      items: [JobItem(name: 'Full grooming', kind: 'service', qty: 2, price: 30, staffId: staff, commissionPct: 10)],
    );
    final jobId = await Db.saveJob(job);
    // Tax inclusive at 15 %: 115 total of which 15 tax; Ali pays 100 and owes 15.
    await Db.saveSale(Sale(
      date: day,
      partyId: ali,
      staffId: staff,
      subtotal: 115,
      tax: 15,
      total: 115,
      paid: 100,
      method: 'card',
      jobId: jobId,
      petId: pet,
      items: [
        SaleItem(
            productId: 1,
            name: 'Full grooming',
            qty: 10,
            price: 6,
            cost: 0,
            kind: 'service',
            staffId: staff,
            commissionPct: 10),
        SaleItem(productId: 1, name: 'Full grooming', qty: 3, price: 12, cost: 0, kind: 'service'),
        SaleItem(productId: 2, name: 'Cat food', qty: 1, price: 14, cost: 6, kind: 'product'),
        SaleItem(name: 'Pet taxi', qty: 1, price: 5, cost: 0, kind: 'other'),
      ],
    ));
    await Db.setJobStatus(jobId, 'ready');
    final voided = await Db.saveSale(Sale(date: day, subtotal: 10, total: 10, paid: 10, items: [
      SaleItem(productId: 2, name: 'Cat food', qty: 1, price: 10, cost: 6, kind: 'product'),
    ]));
    await Db.voidSale(voided);
    await Db.saveSale(Sale(date: day, subtotal: 60, total: 60, paid: 60, items: [
      SaleItem(productId: 3, name: 'Budgerigar', qty: 1, price: 60, cost: 35, kind: 'animal', guaranteeDays: 7),
    ]));
    await Db.topUp(ali, 50, 10);
    await Db.saveAppointment(Appointment(start: day, name: 'Ali', kind: 'grooming', status: 'done', staffId: staff));
    final kennel = await Db.saveKennel(Kennel(name: 'Dog run 1', kind: 'dog', rate: 90));
    await Db.saveStay(Stay(
        partyId: ali,
        petId: pet,
        kennelId: kennel,
        checkIn: day,
        checkOutPlan: day.add(const Duration(days: 3)),
        checkOut: day.add(const Duration(days: 3)),
        rate: 90,
        status: 'out'));
    await Db.saveVaccination(
        Vaccination(petId: pet, name: 'Rabies', given: day, nextDue: day.add(const Duration(days: 365))));
    await Db.saveCertificate(Certificate(petId: pet, kind: 'health', issued: day));
    await Db.saveExpense(Expense(date: day, category: 'Rent', amount: 50, note: 'Shop'));
    await Db.savePurchase(
        Purchase(
            date: day,
            partyId: supplier,
            total: 40,
            paid: 30,
            items: [PurchaseItem(productId: 2, name: 'Cat food', qty: 1, cost: 4)]),
        updateCost: false);
  });

  Map<String, String> rows(List<Section> sections) => {
        for (final s in sections)
          for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
      };

  test('every report builds, with a PDF', () async {
    for (final kind in ['financial_summary', ...reportKinds]) {
      final s = await reportSections(kind, from, to);
      expect(s, isNotEmpty, reason: kind);
      final pdf = await reportPdf(reportTitle(kind, from, to), s);
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-', reason: kind);
    }
  });

  test('sales report leaves out voided invoices', () async {
    final r = rows(await reportSections('sales_report', from, to));
    expect(r['${tr('sales')}/${tr('invoices_count')}'], '2');
    expect(r['${tr('sales')}/${tr('due')}'], contains('15'));
    expect(r.keys, contains('${tr('by_method')}/${tr('card')} (1)'));
    expect(r.keys, contains('${tr('by_customer')}/Ali (1)'));
    expect(r['${tr('voided')}/${tr('invoices_count')}'], '1');
  });

  test('service orders, sales mix, staff, pets, boarding, vaccines and animals', () async {
    final j = rows(await reportSections('jobs_report', from, to));
    expect(j['${tr('jobs_report')}/${tr('jobs_opened')}'], '1');
    expect(j['${tr('jobs_report')}/${tr('job_invoices')}'], contains('1'));
    expect(j['${tr('by_service')}/${tr('jk_grooming')}'], '1');
    expect(j.keys.any((k) => k.startsWith('${tr('not_collected')}/#') && k.contains('Max')), isTrue);
    final w = rows(await reportSections('work_report', from, to));
    expect(w.keys.any((k) => k.startsWith('${tr('work_report')}/${tr('kind_service')} (2)')), isTrue);
    expect(w.keys.any((k) => k.startsWith('${tr('top_products')}/Cat food')), isTrue);
    expect(w.keys.any((k) => k.startsWith('${tr('top_services')}/Full grooming')), isTrue);
    final m = rows(await reportSections('handlers_report', from, to));
    expect(m.keys.any((k) => k.startsWith('${tr('services_by_handler')}/Sara')), isTrue);
    expect(m.keys.any((k) => k.startsWith('${tr('orders_by_handler')}/Sara')), isTrue);
    final v = rows(await reportSections('pets_report', from, to));
    expect(v['${tr('pets')}/${tr('pets_served')}'], '1');
    expect(v['${tr('pets')}/${tr('chipped')}'], startsWith('1'));
    expect(v.keys.any((k) => k.startsWith('${tr('by_breed')}/Labrador')), isTrue);
    expect(v.keys.any((k) => k.startsWith('${tr('top_pets')}/Max')), isTrue);
    expect(v['${tr('certificates')}/${tr('cert_health')}'], '1');
    final b = rows(await reportSections('boarding_report', from, to));
    expect(b['${tr('boarding_report')}/${tr('stays')}'], '1');
    expect(b['${tr('boarding_report')}/${tr('nights_sold')}'], '3');
    expect(b['${tr('by_kennel')}/Dog run 1'], '1');
    final x = rows(await reportSections('vaccinations_report', from, to));
    expect(x.keys.any((k) => k.startsWith('${tr('vaccinations_given')}/Rabies')), isTrue);
    final an = rows(await reportSections('animals_report', from, to));
    expect(an.keys.any((k) => k.startsWith('${tr('animals_sold')}/Budgerigar')), isTrue);
    expect(an.keys.any((k) => k.startsWith('${tr('animals_in_stock')}/Budgerigar')), isTrue);
    final c = rows(await reportSections('clients_report', from, to));
    expect(c['${tr('clients')}/${tr('topups')}'], contains('50'));
    expect(c['${tr('clients')}/${tr('bonus_given')}'], contains('10'));
  });

  test('tax, balances, expenses, purchases and stock', () async {
    final tax = rows(await reportSections('tax_report', from, to));
    expect(tax.values, contains(contains('15')));
    // Ali owed 15 and then prepaid 60: no longer a receivable.
    final recv = rows(await reportSections('receivables', from, to));
    expect(recv.keys.any((k) => k.contains('Ali')), isFalse);
    final pay = rows(await reportSections('payables', from, to));
    expect(pay.keys.any((k) => k.contains('Gulf Pet Supplies')), isTrue);
    final exp = rows(await reportSections('expense_report', from, to));
    expect(exp.keys.any((k) => k.contains('/Rent (1)')), isTrue);
    final pur = rows(await reportSections('purchase_report', from, to));
    expect(pur.keys.any((k) => k.contains('Gulf Pet Supplies (1)')), isTrue);
    final inv = rows(await reportSections('inventory_report', from, to));
    expect(inv.keys.any((k) => k.endsWith('/Cat food')), isTrue, reason: 'low stock');
  });
}
