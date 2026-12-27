import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/device.dart';
import 'package:pet_shop_manager/models.dart';
import 'package:pet_shop_manager/samples.dart';
import 'package:pet_shop_manager/screens/appointments.dart';
import 'package:pet_shop_manager/screens/boarding.dart';
import 'package:pet_shop_manager/screens/certificates.dart';
import 'package:pet_shop_manager/screens/clients.dart';
import 'package:pet_shop_manager/screens/expenses.dart';
import 'package:pet_shop_manager/screens/home.dart';
import 'package:pet_shop_manager/screens/invoice.dart';
import 'package:pet_shop_manager/screens/invoices.dart';
import 'package:pet_shop_manager/screens/job_form.dart';
import 'package:pet_shop_manager/screens/jobs.dart';
import 'package:pet_shop_manager/screens/onboarding.dart';
import 'package:pet_shop_manager/screens/parties.dart';
import 'package:pet_shop_manager/screens/pets.dart';
import 'package:pet_shop_manager/screens/products.dart';
import 'package:pet_shop_manager/screens/purchases.dart';
import 'package:pet_shop_manager/screens/reminders.dart';
import 'package:pet_shop_manager/screens/reports.dart';
import 'package:pet_shop_manager/screens/sell.dart';
import 'package:pet_shop_manager/screens/server.dart';
import 'package:pet_shop_manager/screens/settings.dart';
import 'package:pet_shop_manager/screens/staff.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party client;
  late Staff driver;
  late Pet pet;
  late int jobId, readyId, vetId, invoiceId, stayId, certId;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Pet Shop',
        packageName: 'pet_shop_manager',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await app.set('lang', 'en');
    await app.set('store_name', 'Happy Paws Pet Shop, Grooming and Veterinary Clinic');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_staff', '1');
    await addSamplePriceList();
    final me = Staff(name: 'Huda Alharbi', role: 'reception', commission: 5);
    await Db.saveStaff(me);
    final groomer = Staff(name: 'Khalid the groomer', role: 'groomer', commission: 10);
    await Db.saveStaff(groomer);
    final vet = Staff(name: 'Dr. Sami Alqahtani', role: 'vet', licence: 'VET-12345');
    await Db.saveStaff(vet);
    driver = Staff(name: 'Sami the driver', role: 'driver');
    await Db.saveStaff(driver);
    await app.set('main_staff_id', '${me.id}');
    client = Party(
      kind: 'C',
      name: 'Al Noor Family Pets and Breeding Company',
      phone: '0500000001',
      crNo: '1010101010',
      vatNo: '300000000000003',
      idNo: '1012345678',
      contact: 'Omar Abdullah Alqahtani',
      address: 'King Fahd Road, Riyadh',
      note: 'Call before any extra service',
      discountPct: 10,
    );
    await Db.saveParty(client);
    await Db.topUp(client.id!, 200, 20);
    await Db.saveParty(Party(kind: 'S', name: 'Gulf Pet Supplies'));
    pet = Pet(
        partyId: client.id,
        name: 'Sultan the Golden Retriever',
        species: 'dog',
        breed: 'Golden Retriever',
        sex: 'male',
        neutered: true,
        birthDate: DateTime(2021, 4, 12),
        color: 'Golden',
        weight: 31.5,
        microchip: '682094100123456',
        chipDate: DateTime(2021, 7, 1),
        chipSite: 'Left side of the neck',
        tagNo: 'T-1001',
        passportNo: 'PP-2026-00001',
        allergies: 'Chicken and beef protein',
        conditions: 'Mild hip dysplasia',
        behavior: 'Nervous with dryers, friendly with dogs',
        nextDate: DateTime.now().add(const Duration(days: 3)));
    await Db.savePet(pet);
    await Db.saveVaccination(Vaccination(
        petId: pet.id!,
        name: 'Rabies',
        batch: 'RB-221',
        maker: 'Nobivac',
        given: DateTime(2026, 1, 10),
        nextDue: DateTime.now().add(const Duration(days: 4))));
    await Db.saveVaccination(Vaccination(petId: pet.id!, kind: 'deworm', name: 'Drontal', given: DateTime(2026, 9, 1)));
    final now = DateTime.now();
    Job j({String status = 'received', bool urgent = false, String kind = 'grooming'}) => Job(
          date: now,
          kind: kind,
          partyId: client.id,
          petId: pet.id,
          weight: 31.5,
          temp: kind == 'vet' ? 38.9 : null,
          heart: kind == 'vet' ? 110 : null,
          resp: kind == 'vet' ? 24 : null,
          status: status,
          urgent: urgent,
          bay: 'Grooming table 2',
          staffId: me.id,
          handlerId: kind == 'vet' ? vet.id : groomer.id,
          promisedAt: now.subtract(const Duration(hours: 1)),
          complaint: 'Full grooming with de-shedding, nails and ear cleaning, and check the itching on the back',
          diagnosis: 'Matted coat behind the ears, mild skin redness',
          treatment: kind == 'vet' ? 'Medicated bath and ear drops' : null,
          meds: kind == 'vet'
              ? [Med(drug: 'Otomax', dose: '4 drops', frequency: 'twice a day', duration: '7 days', route: 'ear')]
              : const [],
          inspection: {'coat': 'now', 'skin': 'soon', 'ears': 'soon', 'nails': 'ok', 'fleas': 'now'},
          bodyNotes: 'Red collar and leash',
          items: [
            JobItem(
                productId: 1,
                name: 'Full grooming, large dog',
                kind: 'service',
                qty: 1,
                price: 260,
                staffId: groomer.id,
                staffName: groomer.name),
            JobItem(name: 'Pet shampoo (250 ml)', kind: 'product', qty: 1, price: 35, note: '6281000100127'),
            JobItem(name: 'De-matting (per 15 min)', kind: 'service', qty: 2, price: 40, approved: false),
          ],
        );
    jobId = await Db.saveJob(j(urgent: true));
    readyId = await Db.saveJob(j(status: 'ready'));
    vetId = await Db.saveJob(j(status: 'repair', kind: 'vet'));
    await Db.saveJob(j(status: 'approval'));
    final ready = (await Db.job(readyId))!;
    invoiceId = await Db.saveSale(Sale(
      date: now,
      partyId: client.id,
      staffId: me.id,
      subtotal: 295,
      tax: 44.25,
      total: 339.25,
      paid: 200,
      method: 'cash',
      jobId: readyId,
      petId: pet.id,
      items: [for (final i in ready.approvedItems) i.toSaleItem()],
    ));
    final kennel = (await Db.kennels()).firstWhere((k) => k.kind == 'dog');
    stayId = await Db.saveStay(Stay(
        partyId: client.id,
        petId: pet.id,
        kennelId: kennel.id,
        checkIn: now.subtract(const Duration(days: 2)),
        checkOutPlan: now.add(const Duration(days: 2)),
        rate: kennel.rate,
        status: 'in',
        feeding: 'Own food, twice a day, 300 g',
        medication: 'Joint supplement with breakfast',
        belongings: 'Bed, blue ball',
        emergencyName: 'Omar',
        emergencyPhone: '0500000002'));
    await Db.addStayLog(StayLog(stayId: stayId, at: now, kind: 'fed', note: 'Ate all of it'));
    await Db.addStayLog(StayLog(stayId: stayId, at: now, kind: 'walk', note: '20 minutes, happy'));
    certId = await Db.saveCertificate(Certificate(
        petId: pet.id!,
        kind: 'travel',
        issued: now,
        destination: 'Cairo, Egypt',
        findings: 'Fit to travel',
        issuer: vet.name));
    await Db.saveAppointment(Appointment(
        start: now,
        name: client.name,
        partyId: client.id,
        staffId: driver.id,
        kind: 'delivery',
        jobId: readyId,
        petId: pet.id,
        address: 'Olaya'));
    await Db.saveAppointment(
        Appointment(start: now.add(const Duration(hours: 2)), name: 'Mona', kind: 'grooming', note: 'Bath and nails'));
    await Db.savePurchase(
        Purchase(
            date: now,
            total: 300,
            paid: 300,
            items: [PurchaseItem(name: 'Dry cat food, adult (2 kg)', qty: 4, cost: 68)]),
        updateCost: false);
    await Db.saveExpense(Expense(date: now, category: 'Electricity', amount: 900));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    cart.setCustomer(client);
    cart.setPet(pet);
    cart.add(Product(id: 1, name: 'Dry dog food, adult (3 kg)', price: 140, kind: 'product'), qty: 2);
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'check-in': () => JobForm(customer: client, pet: pet),
    'vet check-in': () => JobForm(customer: client, pet: pet, kind: 'vet'),
    'edit check-in': () => JobForm(job: Job(id: jobId, date: DateTime.now(), partyId: client.id, petId: pet.id)),
    'jobs': () => const JobsScreen(),
    'vet jobs': () => const JobsScreen(kind: 'vet'),
    'ready jobs': () => const JobsScreen(tab: 1),
    'job': () => JobScreen(id: jobId),
    'ready job': () => JobScreen(id: readyId),
    'vet visit': () => JobScreen(id: vetId),
    'just opened': () => JobScreen(id: jobId, justOpened: true),
    'pets': () => const PetsScreen(),
    'pets due': () => const PetsScreen(dueOnly: true),
    'pet': () => PetScreen(id: pet.id!),
    'pet form': () => PetForm(pet: pet),
    'new pet': () => const PetForm(),
    'boarding': () => const BoardingScreen(),
    'kennel grid': () => const BoardingScreen(tab: 2),
    'kennels': () => const KennelsScreen(),
    'stay form': () => StayForm(customer: client, pet: pet),
    'stay': () => StayScreen(id: stayId),
    'certificates': () => const CertificatesScreen(),
    'certificate form': () => CertificateForm(pet: pet, owner: client, kind: 'health'),
    'ownership form': () => CertificateForm(pet: pet, owner: client, kind: 'ownership'),
    'certificate': () => CertificateScreen(id: certId),
    'reminders': () => const RemindersScreen(),
    'counter sale': () => SellScreen(customer: client, pet: pet),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: invoiceId),
    'just invoiced': () => InvoiceScreen(id: invoiceId, justSold: true, change: 5),
    'invoices': () => const InvoicesScreen(),
    'clients': () => const ClientsScreen(),
    'client': () => ClientScreen(id: client.id!),
    'client form': () => ClientForm(client: client),
    'price list': () => const ProductsScreen(),
    'service form': () =>
        ProductForm(product: Product(name: 'Full grooming, large dog', kind: 'service', species: 'dog', price: 260)),
    'product form': () => ProductForm(
        product: Product(
            name: 'Dry cat food',
            kind: 'product',
            price: 95,
            trackStock: true,
            stock: 5,
            expiry: DateTime(2027, 6, 1))),
    'animal form': () =>
        ProductForm(product: Product(name: 'Budgerigar', kind: 'animal', species: 'bird', price: 60, guaranteeDays: 7)),
    'schedule': () => const AppointmentsScreen(),
    'booking form': () =>
        AppointmentForm(day: DateTime.now(), client: client, kind: 'delivery', jobId: readyId, petId: pet.id),
    'purchase form': () => const PurchaseForm(),
    'expenses': () => const ExpensesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: driver),
    'suppliers': () => const PartiesScreen(kind: 'S'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
    'shop server': () => const ServerScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  Future<void> openTabs(WidgetTester tester, Widget screen, int tabs) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: screen));
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    expect(find.byType(Tab), findsNWidgets(tabs));
    for (var tab = 1; tab < tabs; tab++) {
      await tester.ensureVisible(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byType(Tab).at(tab));
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  }

  testWidgets('the customer opens each tab', (tester) => openTabs(tester, ClientScreen(id: client.id!), 7));
  testWidgets('the order board opens each tab', (tester) => openTabs(tester, const JobsScreen(), 3));
  testWidgets('boarding opens each tab', (tester) => openTabs(tester, const BoardingScreen(), 4));
  testWidgets('reminders open each tab', (tester) => openTabs(tester, const RemindersScreen(), 2));

  test('every string has English and Arabic', () {
    for (final k in [
      'js_received',
      'insp_coat',
      'server',
      'top_up',
      'ready_msg',
      'kind_animal',
      'microchip',
      'cert_travel',
      'boarding_in_msg'
    ]) {
      expect(app.tIn('en', k), isNot(k));
      expect(app.tIn('ar', k), isNot(app.tIn('en', k)));
    }
  });
}
