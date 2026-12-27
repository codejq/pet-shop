import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/escpos.dart';
import 'package:pet_shop_manager/models.dart';
import 'package:pet_shop_manager/print_docs.dart';
import 'package:pet_shop_manager/receipt.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // In the app, Flutter's localizations load the date formats.
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.createTempSync('pdf').path}/pdf.db';
  });

  // No customer id: the PDF is built without touching the database.
  Sale sale(int lines) => Sale(
        id: 42,
        date: DateTime(2026, 12, 7, 10, 30),
        partyName: 'Huda Al-Harbi',
        partyPhone: '0551234567',
        subtotal: 100,
        discount: 5,
        tax: 14.25,
        total: 109.25,
        paid: 50,
        method: 'cash',
        note: 'Next grooming in 6 weeks',
        jobId: 7,
        petName: 'Luna',
        petSpecies: 'cat',
        items: [
          for (var i = 0; i < lines; i++)
            SaleItem(
                name: 'Item ${i + 1} — طعام قطط',
                qty: 2,
                price: 10,
                cost: 0,
                kind: i.isEven ? 'product' : 'service',
                note: i.isEven ? '6281000100011' : null,
                guaranteeDays: i.isEven ? 30 : 0),
          SaleItem(name: 'Pet taxi', qty: 1, price: 5, cost: 0, kind: 'other'),
        ],
      );

  Job job() => Job(
        id: 7,
        date: DateTime(2026, 12, 7, 9),
        kind: 'grooming',
        partyName: 'Huda Al-Harbi',
        petName: 'Luna',
        petSpecies: 'cat',
        petBreed: 'Persian',
        petAllergies: 'Chicken',
        weight: 4.2,
        bay: 'Table 2',
        urgent: true,
        promisedAt: DateTime(2026, 12, 7, 12),
        complaint: 'Full grooming, nails',
        inspection: {'coat': 'now', 'nails': 'soon', 'eyes': 'ok'},
        items: [
          JobItem(name: 'Full grooming, cat', kind: 'service', qty: 1, price: 150),
          JobItem(name: 'De-matting (per 15 min)', kind: 'service', qty: 2, price: 40),
          JobItem(name: 'Pet shampoo', kind: 'product', qty: 1, price: 35, approved: false),
        ],
      );

  bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

  // The receipt paper is unset in tests, so this is the 80 mm roll.
  test('A4 invoice, the receipt and the pet tag all build', () async {
    expect(isPdf(await invoiceA4Pdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3), copies: 2)), isTrue);
    expect(isPdf(await keyTagPdf(job())), isTrue);
  });

  test('labels and the 58 mm roll build too', () async {
    await app.set('tag_paper', 'label');
    expect(isPdf(await keyTagPdf(job())), isTrue);
    await app.set('paper', '58');
    expect(isPdf(await receiptPdf(sale(2))), isTrue);
    await app.set('paper', '80');
    await app.set('tag_paper', 'roll');
  });

  test('a line reads item, code and guarantee', () {
    final t = itemText(SaleItem(
        name: 'Budgerigar', qty: 1, price: 60, cost: 0, kind: 'animal', note: 'Ring 2026-14', guaranteeDays: 7));
    expect(t, contains('Budgerigar'));
    expect(t, contains('Ring 2026-14'));
    expect(t, contains('7'));
    expect(itemText(SaleItem(name: 'Vet consultation', qty: 1, price: 150, cost: 0)), 'Vet consultation');
    expect(jobCode(42), 'JOB42');
    expect(invoiceCode(42), 'INV42');
  });

  for (final lang in ['en', 'ar']) {
    test('passport, ID card, records, certificates, care card and prescription build ($lang)', () async {
      await app.set('print_lang', lang);
      expect(isPdf(await invoiceA4Pdf(sale(3))), isTrue);
      expect(isPdf(await receiptPdf(sale(3))), isTrue);
      expect(isPdf(await keyTagPdf(job())), isTrue);
      final owner = Party(kind: 'C', name: 'Huda Al-Harbi', phone: '0551234567', idNo: '1012345678');
      await Db.saveParty(owner);
      final v = Pet(
          partyId: owner.id,
          name: 'Luna',
          species: 'cat',
          breed: 'Persian',
          sex: 'female',
          birthDate: DateTime(2022, 3, 1),
          color: 'White',
          microchip: '682094100123456',
          chipDate: DateTime(2022, 6, 1),
          passportNo: 'PP-2026-00001',
          allergies: 'Chicken');
      await Db.savePet(v);
      await Db.saveVaccination(Vaccination(
          petId: v.id!, name: 'Rabies', given: DateTime(2026, 1, 10), nextDue: DateTime(2027, 1, 10), batch: 'RB-221'));
      await Db.saveVaccination(Vaccination(petId: v.id!, name: 'Drontal', kind: 'deworm', given: DateTime(2026, 9, 1)));
      final cert = Certificate(
          petId: v.id!, kind: 'travel', issued: DateTime(2026, 12, 1), destination: 'Cairo', findings: 'Fit to travel');
      await Db.saveCertificate(cert);
      expect(cert.no, startsWith('TC-'));
      expect(isPdf(await passportPdf(v)), isTrue);
      expect(isPdf(await petCardPdf(v)), isTrue);
      expect(isPdf(await vaccinationRecordPdf(v)), isTrue);
      expect(isPdf(await petHistoryPdf(v)), isTrue);
      expect(isPdf(await certificatePdf(cert, v)), isTrue);
      final own = Certificate(petId: v.id!, kind: 'ownership', issued: DateTime(2026, 12, 2), newOwnerId: owner.id);
      await Db.saveCertificate(own);
      expect(isPdf(await certificatePdf(own, v)), isTrue);
      final st = Stay(
          petId: v.id,
          partyId: owner.id,
          checkIn: DateTime(2026, 12, 10, 10),
          checkOutPlan: DateTime(2026, 12, 14, 12),
          rate: 60,
          feeding: 'Own food twice a day');
      expect(isPdf(await stayCardPdf(st, v)), isTrue);
      final j = job()
        ..id = null
        ..kind = 'vet'
        ..petId = v.id
        ..partyId = owner.id
        ..diagnosis = 'Ear infection'
        ..meds = [Med(drug: 'Otomax', dose: '4 drops', frequency: 'twice a day', duration: '7 days', route: 'ear')];
      await Db.saveJob(j);
      expect(isPdf(await prescriptionPdf(j)), isTrue);
      expect(isPdf(await jobCardPdf(j)), isTrue);
      expect(isPdf(await jobCardPdf(j, estimate: true)), isTrue);
      await app.set('print_lang', '');
    });
  }

  // 120 lines need several pages: MultiPage throws if a row cannot be placed.
  test('A long A4 invoice builds', () async {
    final many = await invoiceA4Pdf(sale(120));
    expect(isPdf(many), isTrue);
    expect(many.length, greaterThan((await invoiceA4Pdf(sale(3))).length));
  });

  test('ESC/POS raster: black pixels become bits, in bands', () {
    // A 16 x 2 image: the first pixel black, the rest white.
    final rgba = List<int>.filled(16 * 2 * 4, 255);
    rgba[0] = rgba[1] = rgba[2] = 0;
    final out = EscPos.raster(Uint8List.fromList(rgba), 16, 2, 16);
    expect(out.sublist(0, 4), [0x1D, 0x76, 0x30, 0x00]);
    expect(out[4], 2, reason: '2 bytes a row');
    expect(out[6], 2, reason: '2 rows');
    expect(out[8], 0x80, reason: 'first pixel black');
    expect(out.sublist(9).every((b) => b == 0), isTrue);
  });
}
