import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'device.dart';
import 'models.dart';
import 'server/remote_db.dart';

double r2(num v) => (v * 100).roundToDouble() / 100;

/// All data lives in one SQLite file: on this device, or on the shop's PC
/// when this device is connected to its server (see lib/server/).
class Db {
  Db._();
  static Database? _db;
  static const _name = 'quantum_pet_shop.db';

  /// Set at start-up on Windows (lib/windows_data.dart) and in tests; null uses sqflite's folder.
  static String? overridePath;

  static Future<String> path() async => overridePath ?? p.join(await getDatabasesPath(), _name);

  static Future<Database> get db async => _db ??= await _open();

  /// True when the data is on another device's server.
  static bool get remote => Device.isClient;

  static Future<Database> _open() async {
    if (Device.isClient) return RemoteDatabase(Device.serverUrl, Device.serverToken);
    return openDatabase(await path(), version: 1, onCreate: (d, v) async {
      final b = d.batch();
      for (final sql in schema) {
        b.execute(sql);
      }
      await b.commit(noResult: true);
    });
  }

  /// The whole database, version 1.
  static const schema = [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    // The price list: products (in stock), services, animals for sale and other charges.
    '''CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, barcode TEXT, category TEXT,
        kind TEXT NOT NULL DEFAULT 'product', brand TEXT, price REAL NOT NULL DEFAULT 0,
        cost REAL NOT NULL DEFAULT 0, stock REAL NOT NULL DEFAULT 0, unit TEXT, low_stock REAL NOT NULL DEFAULT 0,
        track_stock INTEGER NOT NULL DEFAULT 0, species TEXT, guarantee_days INTEGER NOT NULL DEFAULT 0,
        expiry TEXT, active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    // Customers (C, pet owners) and suppliers (S).
    '''CREATE TABLE parties(
        id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, name TEXT NOT NULL,
        phone TEXT, email TEXT, address TEXT, note TEXT, balance REAL NOT NULL DEFAULT 0,
        code TEXT, cr_no TEXT, vat_no TEXT, contact TEXT, discount_pct REAL NOT NULL DEFAULT 0, id_no TEXT)''',
    'CREATE INDEX idx_parties_kind ON parties(kind, name)',
    'CREATE INDEX idx_parties_phone ON parties(phone)',
    // Pets, with how to identify them.
    '''CREATE TABLE pets(
        id INTEGER PRIMARY KEY AUTOINCREMENT, party_id INTEGER, name TEXT NOT NULL, species TEXT NOT NULL,
        breed TEXT, sex TEXT, neutered INTEGER NOT NULL DEFAULT 0, birth_date TEXT, color TEXT, markings TEXT,
        weight REAL NOT NULL DEFAULT 0, microchip TEXT, chip_key TEXT, chip_date TEXT, chip_site TEXT,
        tag_no TEXT, tattoo TEXT, passport_no TEXT, registration_no TEXT, photo TEXT, allergies TEXT,
        conditions TEXT, diet TEXT, behavior TEXT, vet_name TEXT, vet_phone TEXT, insurance TEXT,
        status TEXT NOT NULL DEFAULT 'active', next_date TEXT, note TEXT, active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_pets_chip ON pets(chip_key)',
    'CREATE INDEX idx_pets_party ON pets(party_id)',
    // Vaccines, deworming and flea treatments.
    '''CREATE TABLE vaccinations(
        id INTEGER PRIMARY KEY AUTOINCREMENT, pet_id INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT 'vaccine',
        name TEXT NOT NULL, batch TEXT, maker TEXT, given TEXT NOT NULL, next_due TEXT, vet TEXT,
        job_id INTEGER, note TEXT, reminded INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_vacc_pet ON vaccinations(pet_id)',
    'CREATE INDEX idx_vacc_due ON vaccinations(next_due)',
    // Service orders: a pet in for grooming, a vet visit, daycare or training.
    '''CREATE TABLE jobs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, kind TEXT NOT NULL DEFAULT 'grooming',
        party_id INTEGER, pet_id INTEGER, weight REAL NOT NULL DEFAULT 0, temp REAL, heart INTEGER, resp INTEGER,
        complaint TEXT, diagnosis TEXT, treatment TEXT, inspection TEXT, body_notes TEXT,
        status TEXT NOT NULL DEFAULT 'received', bay TEXT, staff_id INTEGER, handler_id INTEGER,
        promised_at TEXT, approved_at TEXT, ready_at TEXT, delivered_at TEXT, urgent INTEGER NOT NULL DEFAULT 0,
        follow_up_of INTEGER, sale_id INTEGER, voided INTEGER NOT NULL DEFAULT 0, note TEXT, next_date TEXT,
        meds TEXT)''',
    'CREATE INDEX idx_jobs_status ON jobs(status, promised_at)',
    'CREATE INDEX idx_jobs_pet ON jobs(pet_id)',
    'CREATE INDEX idx_jobs_party ON jobs(party_id)',
    '''CREATE TABLE job_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, job_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, kind TEXT NOT NULL DEFAULT 'service', qty REAL NOT NULL, price REAL NOT NULL,
        cost REAL NOT NULL DEFAULT 0, note TEXT, staff_id INTEGER, commission_pct REAL NOT NULL DEFAULT 0,
        approved INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_job_items_job ON job_items(job_id)',
    // Boarding: kennels, stays and each stay's daily log.
    '''CREATE TABLE kennels(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL DEFAULT 'dog',
        size TEXT NOT NULL DEFAULT 'M', rate REAL NOT NULL DEFAULT 0, note TEXT, active INTEGER NOT NULL DEFAULT 1)''',
    '''CREATE TABLE stays(
        id INTEGER PRIMARY KEY AUTOINCREMENT, party_id INTEGER, pet_id INTEGER, kennel_id INTEGER,
        check_in TEXT NOT NULL, check_out_plan TEXT NOT NULL, check_out TEXT, rate REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'booked', feeding TEXT, medication TEXT, belongings TEXT,
        emergency_name TEXT, emergency_phone TEXT, vaccines_ok INTEGER NOT NULL DEFAULT 0,
        deposit REAL NOT NULL DEFAULT 0, sale_id INTEGER, staff_id INTEGER, note TEXT)''',
    'CREATE INDEX idx_stays_dates ON stays(status, check_in)',
    'CREATE INDEX idx_stays_pet ON stays(pet_id)',
    '''CREATE TABLE stay_logs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, stay_id INTEGER NOT NULL, at TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'note', note TEXT, staff_id INTEGER)''',
    'CREATE INDEX idx_stay_logs ON stay_logs(stay_id)',
    // Certificates issued for pets.
    '''CREATE TABLE certificates(
        id INTEGER PRIMARY KEY AUTOINCREMENT, no TEXT NOT NULL, kind TEXT NOT NULL, pet_id INTEGER NOT NULL,
        party_id INTEGER, issued TEXT NOT NULL, valid_until TEXT, issuer TEXT, destination TEXT, findings TEXT,
        new_owner_id INTEGER, note TEXT, voided INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_certs_pet ON certificates(pet_id)',
    'CREATE UNIQUE INDEX idx_certs_no ON certificates(no)',
    // Messages sent to customers.
    '''CREATE TABLE messages(
        id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, party_id INTEGER, pet_id INTEGER,
        channel TEXT NOT NULL, topic TEXT NOT NULL DEFAULT 'other', to_addr TEXT, text TEXT)''',
    'CREATE INDEX idx_messages_party ON messages(party_id, at)',
    // Invoices: a service order's or a stay's bill, or a counter sale.
    '''CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        subtotal REAL NOT NULL, discount REAL NOT NULL DEFAULT 0, tax REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL, paid REAL NOT NULL, method TEXT, note TEXT,
        voided INTEGER NOT NULL DEFAULT 0, service REAL NOT NULL DEFAULT 0, staff_id INTEGER,
        job_id INTEGER, stay_id INTEGER, pet_id INTEGER)''',
    'CREATE INDEX idx_sales_date ON sales(date)',
    'CREATE INDEX idx_sales_party ON sales(party_id)',
    'CREATE INDEX idx_sales_pet ON sales(pet_id)',
    '''CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, price REAL NOT NULL, cost REAL NOT NULL,
        kind TEXT, note TEXT, staff_id INTEGER, commission_pct REAL NOT NULL DEFAULT 0,
        guarantee_days INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_items_sale ON sale_items(sale_id)',
    // Signed ZATCA documents: the invoice (388) of a sale, and the credit
    // note (381) issued when a signed sale is voided.
    '''CREATE TABLE zatca_docs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, type TEXT NOT NULL,
        uuid TEXT NOT NULL, icv INTEGER NOT NULL, hash TEXT NOT NULL, qr TEXT NOT NULL,
        xml TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', message TEXT, created TEXT NOT NULL)''',
    '''CREATE TABLE staff(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT,
        commission REAL NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'groomer', salary REAL NOT NULL DEFAULT 0,
        days TEXT, hours_from TEXT, hours_to TEXT, licence TEXT)''',
    // Bookings, and pets collected or taken home by the pet taxi.
    '''CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, start TEXT NOT NULL, minutes INTEGER NOT NULL DEFAULT 60,
        party_id INTEGER, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, staff_id INTEGER,
        pet_id INTEGER, job_id INTEGER, status TEXT NOT NULL DEFAULT 'booked', note TEXT,
        reminded INTEGER NOT NULL DEFAULT 0, kind TEXT NOT NULL DEFAULT 'grooming')''',
    'CREATE INDEX idx_appointments_start ON appointments(start)',
    '''CREATE TABLE purchases(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        total REAL NOT NULL, paid REAL NOT NULL, note TEXT)''',
    '''CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, cost REAL NOT NULL)''',
    '''CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, category TEXT,
        amount REAL NOT NULL, note TEXT)''',
    // Money received from (or paid to) a party. sale_id: paid on that
    // invoice after it was made. kind: payment, or topup / bonus for prepaid credit.
    '''CREATE TABLE payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        amount REAL NOT NULL, note TEXT, sale_id INTEGER, method TEXT, kind TEXT NOT NULL DEFAULT 'payment')''',
  ];

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Opens the database again, e.g. after connecting to a server.
  static Future<void> reopen() async {
    await close();
    await db;
  }

  /// Replaces the database with [file] (a backup). Returns false if it is not one.
  static Future<bool> restore(String file) async {
    try {
      final test = await openReadOnlyDatabase(file);
      final t = await test.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('sales','sale_items','products','parties','jobs','pets','stays')");
      final cols = await test.rawQuery('PRAGMA table_info(jobs)');
      await test.close();
      if (t.length < 7 || !cols.any((c) => c['name'] == 'handler_id')) return false;
    } catch (_) {
      return false;
    }
    await close();
    await File(file).copy(await path());
    return true;
  }

  // ---------- settings ----------
  static Future<Map<String, String>> settings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- categories ----------
  static Future<List<String>> categories() async {
    final rows = await (await db).query('categories', orderBy: 'id');
    return rows.map((r) => r['name'] as String).toList();
  }

  static Future<void> addCategory(String name) async {
    await (await db).insert('categories', {'name': name}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<void> deleteCategory(String name) async {
    await (await db).delete('categories', where: 'name=?', whereArgs: [name]);
  }

  // ---------- products ----------
  /// The price list. [kind]: product, service, animal or other only;
  /// [supplies] true: stock items only.
  static Future<List<Product>> products(
      {String q = '', String? category, bool lowOnly = false, bool? supplies, String? kind}) async {
    final where = <String>['active=1'];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(name LIKE ? OR barcode LIKE ? OR brand LIKE ?)');
      args.addAll(['%$q%', '$q%', '%$q%']);
    }
    if (category != null) {
      where.add('category=?');
      args.add(category);
    }
    if (kind != null) {
      where.add('kind=?');
      args.add(kind);
    }
    if (supplies != null) where.add('track_stock=${supplies ? 1 : 0}');
    if (lowOnly) where.add('track_stock=1 AND stock<=low_stock');
    final rows = await (await db).query('products', where: where.join(' AND '), whereArgs: args, orderBy: 'id');
    return rows.map(Product.fromMap).toList();
  }

  static Future<Product?> productByBarcode(String code) async {
    final rows = await (await db).query('products', where: 'barcode=? AND active=1', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Ticks when products change outside the products screen.
  static final productsChanged = ValueNotifier<int>(0);

  static Future<void> saveProduct(Product pr) async {
    final d = await db;
    if (pr.id == null) {
      pr.id = await d.insert('products', pr.toMap());
    } else {
      await d.update('products', pr.toMap(), where: 'id=?', whereArgs: [pr.id]);
    }
    if ((pr.category ?? '').isNotEmpty) await addCategory(pr.category!);
  }

  /// Products are hidden, not deleted, so old invoices keep their lines.
  static Future<void> deleteProduct(int id) async {
    await (await db).update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> adjustStock(int id, double delta) async {
    await (await db).rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [delta, id]);
  }

  // ---------- parties (customers, suppliers) ----------
  /// Customers are found by name, phone, customer number, ID, CR or VAT
  /// number, or the name or microchip of one of their pets.
  static Future<List<Party>> parties(String kind, {String q = '', int limit = 500}) async {
    final rows = await (await db).rawQuery(
        'SELECT * FROM parties WHERE kind=?'
        '${q.isEmpty ? '' : ' AND (name LIKE ? OR phone LIKE ? OR code=? OR cr_no LIKE ? OR vat_no LIKE ? OR id_no LIKE ?'
            ' OR id IN (SELECT party_id FROM pets WHERE active=1 AND (name LIKE ? OR chip_key LIKE ?)))'}'
        ' ORDER BY name LIMIT $limit',
        q.isEmpty ? [kind] : [kind, '%$q%', '%$q%', q, '$q%', '$q%', '$q%', '%$q%', '%${Pet.chipKey(q)}%']);
    return rows.map(Party.fromMap).toList();
  }

  static Future<Party?> party(int id) async {
    final rows = await (await db).query('parties', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// A customer with this phone number (digits compared), if any.
  static Future<Party?> customerByPhone(String phone, {int? except}) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) return null;
    final tail = digits.substring(digits.length - 9 < 0 ? 0 : digits.length - 9);
    final rows = await (await db)
        .query('parties', where: "kind='C' AND phone LIKE ? AND id<>?", whereArgs: ['%$tail', except ?? -1], limit: 1);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// The next customer number: one more than the largest so far.
  static Future<String> nextClientNo() async {
    final r = (await (await db)
            .rawQuery("SELECT MAX(CAST(code AS INTEGER)) m FROM parties WHERE kind='C' AND code GLOB '[0-9]*'"))
        .first;
    return '${((r['m'] as num?)?.toInt() ?? 0) + 1}';
  }

  static Future<int> saveParty(Party pa) async {
    final d = await db;
    if (pa.isClient && (pa.code ?? '').trim().isEmpty) pa.code = await nextClientNo();
    final m = pa.toMap()..remove('balance');
    if (pa.id == null) return pa.id = await d.insert('parties', m);
    await d.update('parties', m, where: 'id=?', whereArgs: [pa.id]);
    return pa.id!;
  }

  /// Deletes a party with no balance and nothing recorded against it.
  static Future<bool> deleteParty(int id) async {
    final d = await db;
    final p = await party(id);
    if (p == null) return true;
    if (p.balance.abs() > 0.004) return false;
    for (final t in ['sales', 'purchases', 'payments', 'jobs', 'pets', 'stays']) {
      final n = await d.rawQuery('SELECT 1 FROM $t WHERE party_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
    }
    await d.delete('parties', where: 'id=?', whereArgs: [id]);
    return true;
  }

  /// A payment on account. Positive balance = the customer owes us / we owe
  /// a supplier.
  static Future<void> addPayment(int partyId, double amount, String note, {String method = 'cash'}) async {
    final d = await db;
    await d.transaction((t) async {
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': partyId,
        'amount': amount,
        'note': note,
        'method': method,
      });
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount, partyId]);
    });
  }

  /// Prepaid credit: the customer pays [amount] and gets [bonus] on top
  /// (e.g. pay 100, get 120 to spend). Their balance goes down by both.
  static Future<void> topUp(int partyId, double amount, double bonus, {String method = 'cash'}) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.transaction((t) async {
      await t.insert('payments',
          {'date': now, 'party_id': partyId, 'amount': amount, 'note': '', 'method': method, 'kind': 'topup'});
      if (bonus > 0) {
        await t.insert('payments',
            {'date': now, 'party_id': partyId, 'amount': bonus, 'note': '', 'method': 'bonus', 'kind': 'bonus'});
      }
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount + bonus, partyId]);
    });
  }

  /// A customer's or supplier's documents and payments, newest first.
  static Future<List<Map<String, Object?>>> partyLedger(Party pa) async {
    final d = await db;
    final docs = pa.kind == 'C'
        ? await d.rawQuery(
            "SELECT 'sale' AS type, id, date, total AS amount, paid, method FROM sales WHERE party_id=? AND voided=0",
            [pa.id])
        : await d.rawQuery(
            "SELECT 'purchase' AS type, id, date, total AS amount, paid FROM purchases WHERE party_id=?", [pa.id]);
    // Payments taken on an invoice are in that invoice's paid.
    final pays = await d.rawQuery(
        "SELECT kind AS type, id, date, amount, note, method FROM payments WHERE party_id=? AND sale_id IS NULL",
        [pa.id]);
    final all = [...docs, ...pays];
    all.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return all;
  }

  // ---------- invoices (sales) ----------
  /// What an invoice adds to its customer's balance: the unpaid part, and
  /// what was paid from prepaid credit (the credit is spent).
  static double _balanceEffect(Sale s) => r2(s.due + (s.method == 'wallet' ? s.paid : 0));

  /// Saves an invoice: products and animals leave stock, the customer's
  /// balance takes what is unpaid, and a service order or boarding stay it
  /// bills is linked to it.
  static Future<int> saveSale(Sale s) async {
    final d = await db;
    final id = await d.transaction((t) async {
      final id = await t.insert('sales', s.toMap()..remove('id'));
      for (final it in s.items) {
        await t.insert('sale_items', {...it.toMap(), 'sale_id': id});
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock-? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final effect = _balanceEffect(s);
      if (s.partyId != null && effect != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [effect, s.partyId]);
      }
      if (s.jobId != null) await t.update('jobs', {'sale_id': id}, where: 'id=?', whereArgs: [s.jobId]);
      if (s.stayId != null) await t.update('stays', {'sale_id': id}, where: 'id=?', whereArgs: [s.stayId]);
      return id;
    });
    jobsChanged.value++;
    staysChanged.value++;
    return id;
  }

  /// Voids an invoice: returns its products to stock, reverses its effect on
  /// the customer's balance, and frees its service order or stay to be
  /// invoiced again.
  static Future<void> voidSale(int id) async {
    final d = await db;
    final s = await sale(id);
    if (s == null || s.voided) return;
    final effect = await _currentEffect(s);
    await d.transaction((t) async {
      await t.update('sales', {'voided': 1}, where: 'id=?', whereArgs: [id]);
      for (final it in s.items) {
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      if (s.partyId != null && effect != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [effect, s.partyId]);
      }
      await t.update('jobs', {'sale_id': null}, where: 'sale_id=?', whereArgs: [id]);
      await t.update('stays', {'sale_id': null}, where: 'sale_id=?', whereArgs: [id]);
    });
    jobsChanged.value++;
    staysChanged.value++;
  }

  /// The sale's whole effect on the balance so far, with its later payments.
  static Future<double> _currentEffect(Sale s) async {
    final rows =
        await (await db).rawQuery("SELECT SUM(amount) a FROM payments WHERE sale_id=? AND method='wallet'", [s.id]);
    final fromWallet = (rows.first['a'] as num?)?.toDouble() ?? 0;
    return r2(s.due + (s.method == 'wallet' ? s.paid : fromWallet));
  }

  /// Takes a payment on invoice [id] after it was made. Paid from prepaid
  /// credit ([method] wallet), the customer's balance is unchanged: the debt
  /// and the credit cancel out.
  static Future<void> payInvoice(int id, double amount, String method) async {
    final s = await sale(id);
    if (s == null || amount <= 0) return;
    final pay = r2(amount > s.due ? s.due : amount);
    if (pay <= 0) return;
    final d = await db;
    await d.transaction((t) async {
      await t.rawUpdate('UPDATE sales SET paid=paid+? WHERE id=?', [pay, id]);
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': s.partyId ?? 0,
        'amount': pay,
        'note': '#${s.ticket}',
        'sale_id': id,
        'method': method,
      });
      if (s.partyId != null && method != 'wallet') {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [pay, s.partyId]);
      }
    });
    jobsChanged.value++;
  }

  static Future<Sale?> sale(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_saleSelect}WHERE s.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.rawQuery(
        'SELECT i.*, st.name AS staff_name FROM sale_items i LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE i.sale_id=? ORDER BY i.id',
        [id]);
    return Sale.fromMap(rows.first, items.map(SaleItem.fromMap).toList());
  }

  static const _saleSelect = 'SELECT s.*, p.name AS party_name, p.phone AS party_phone, st.name AS staff_name, '
      'v.name AS pet_name, v.species AS pet_species '
      'FROM sales s LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN staff st ON st.id=s.staff_id '
      'LEFT JOIN pets v ON v.id=s.pet_id ';

  static Future<List<Sale>> sales(DateTime from, DateTime to, {int? partyId, int? petId}) async {
    final rows = await (await db).rawQuery(
        '${_saleSelect}WHERE s.date>=? AND s.date<?${partyId == null ? '' : ' AND s.party_id=$partyId'}'
        '${petId == null ? '' : ' AND s.pet_id=$petId'}'
        ' ORDER BY s.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Sale.fromMap(r, const [])).toList();
  }

  /// A customer's invoices, newest first.
  static Future<List<Sale>> clientSales(int partyId) => sales(DateTime(2000), _tomorrow, partyId: partyId);

  static DateTime get _tomorrow => DateTime.now().add(const Duration(days: 1));

  /// SQL for a sale line's net value (sale_items i JOIN sales s): after the
  /// invoice discount, with its share of the service charge, without tax.
  static const netLine = 'i.qty*i.price'
      ' * (CASE WHEN s.subtotal>0 THEN (s.subtotal-s.discount)/s.subtotal ELSE 1 END)'
      ' * (CASE WHEN (s.subtotal-s.discount+s.service)>0'
      ' THEN (s.total-s.tax)/(s.subtotal-s.discount+s.service) ELSE 1 END)';

  // ---------- pets ----------
  static const _petSelect = 'SELECT v.*, p.name AS party_name, p.phone AS party_phone FROM pets v '
      'LEFT JOIN parties p ON p.id=v.party_id ';

  /// Pets found by name, microchip, tag, passport or registration number,
  /// breed or owner; [partyId]: one customer's.
  static Future<List<Pet>> pets(
      {String q = '', int? partyId, String? species, int limit = 300, bool all = false}) async {
    final where = <String>['v.active=1'];
    final args = <Object?>[];
    if (!all && partyId == null) where.add("v.status='active'");
    if (partyId != null) {
      where.add('v.party_id=?');
      args.add(partyId);
    }
    if (species != null) {
      where.add('v.species=?');
      args.add(species);
    }
    if (q.isNotEmpty) {
      where.add('(v.name LIKE ? OR v.chip_key LIKE ? OR v.tag_no LIKE ? OR v.passport_no LIKE ? '
          'OR v.registration_no LIKE ? OR v.breed LIKE ? OR p.name LIKE ? OR p.phone LIKE ?)');
      args.addAll(['%$q%', '%${Pet.chipKey(q)}%', '%$q%', '%$q%', '%$q%', '%$q%', '%$q%', '%$q%']);
    }
    final rows =
        await (await db).rawQuery('${_petSelect}WHERE ${where.join(' AND ')} ORDER BY v.id DESC LIMIT $limit', args);
    return rows.map(Pet.fromMap).toList();
  }

  static Future<Pet?> pet(int? id) async {
    if (id == null) return null;
    final rows = await (await db).rawQuery('${_petSelect}WHERE v.id=?', [id]);
    return rows.isEmpty ? null : Pet.fromMap(rows.first);
  }

  /// The pet with this microchip, tag, passport number or code, if any.
  static Future<Pet?> petByCode(String code, {int? except}) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    final key = Pet.chipKey(c);
    final rows = await (await db).rawQuery(
        '${_petSelect}WHERE v.active=1 AND v.id<>? AND (v.chip_key=? OR v.tag_no=? OR v.passport_no=? OR v.registration_no=?) LIMIT 1',
        [except ?? -1, key, c, c, c]);
    if (rows.isNotEmpty) return Pet.fromMap(rows.first);
    // The code printed on the pet's ID card: PET42.
    final m = RegExp(r'^PET(\d+)$', caseSensitive: false).firstMatch(c);
    return m == null ? null : pet(int.parse(m.group(1)!));
  }

  static Future<int> savePet(Pet v) async {
    final d = await db;
    if (v.id == null) {
      v.id = await d.insert('pets', v.toMap());
    } else {
      await d.update('pets', v.toMap(), where: 'id=?', whereArgs: [v.id]);
    }
    petsChanged.value++;
    return v.id!;
  }

  static Future<void> setPet(int id, Map<String, Object?> values) async {
    await (await db).update('pets', values, where: 'id=?', whereArgs: [id]);
    petsChanged.value++;
  }

  /// Pets are hidden, not deleted, so their history stays.
  static Future<void> deletePet(int id) async {
    await (await db).update('pets', {'active': 0}, where: 'id=?', whereArgs: [id]);
    petsChanged.value++;
  }

  /// Ticks when pets change.
  static final petsChanged = ValueNotifier<int>(0);

  /// Pets whose next grooming or visit is due before [by].
  static Future<List<Pet>> petsDue({DateTime? by}) async {
    final rows = await (await db).rawQuery(
        "${_petSelect}WHERE v.active=1 AND v.status='active' AND v.next_date IS NOT NULL AND v.next_date<? ORDER BY v.next_date",
        [(by ?? DateTime.now().add(const Duration(days: 7))).toIso8601String()]);
    return rows.map(Pet.fromMap).toList();
  }

  /// Pets with a birthday in the next [days] days (today included).
  static Future<List<Pet>> birthdays({int days = 7, DateTime? now}) async {
    final rows =
        await (await db).rawQuery("${_petSelect}WHERE v.active=1 AND v.status='active' AND v.birth_date IS NOT NULL");
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final out = <(Pet, int)>[];
    for (final r in rows) {
      final p = Pet.fromMap(r);
      final b = p.birthDate!;
      var next = DateTime(today.year, b.month, b.day);
      if (next.isBefore(today)) next = DateTime(today.year + 1, b.month, b.day);
      final inDays = next.difference(today).inDays;
      if (inDays < days) out.add((p, inDays));
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final o in out) o.$1];
  }

  /// The next passport number: `PP-<year>-00001`.
  static Future<String> nextPassportNo() async {
    final year = DateTime.now().year;
    final rows = await (await db).rawQuery("SELECT passport_no FROM pets WHERE passport_no LIKE 'PP-$year-%'");
    var max = 0;
    for (final r in rows) {
      final n = int.tryParse((r['passport_no'] as String).split('-').last) ?? 0;
      if (n > max) max = n;
    }
    return 'PP-$year-${'${max + 1}'.padLeft(5, '0')}';
  }

  // ---------- vaccinations ----------
  static const _vaccSelect = 'SELECT x.*, v.name AS pet_name, v.species AS pet_species, v.party_id, '
      'p.name AS party_name, p.phone AS party_phone FROM vaccinations x '
      'LEFT JOIN pets v ON v.id=x.pet_id LEFT JOIN parties p ON p.id=v.party_id ';

  /// A pet's vaccines and treatments, newest first.
  static Future<List<Vaccination>> vaccinations(int petId) async {
    final rows = await (await db).rawQuery('${_vaccSelect}WHERE x.pet_id=? ORDER BY x.given DESC, x.id DESC', [petId]);
    return rows.map(Vaccination.fromMap).toList();
  }

  /// The latest dose of each vaccine or treatment whose next dose is due
  /// before [by] (overdue ones too), for active pets.
  static Future<List<Vaccination>> vaccinesDue({DateTime? by, bool unremindedOnly = false}) async {
    final rows = await (await db).rawQuery(
        "${_vaccSelect}WHERE v.active=1 AND v.status='active' AND x.next_due IS NOT NULL AND x.next_due<? "
        '${unremindedOnly ? 'AND x.reminded=0 ' : ''}'
        // Only the newest record of each name per pet: a later dose replaces it.
        'AND NOT EXISTS (SELECT 1 FROM vaccinations y WHERE y.pet_id=x.pet_id AND y.name=x.name AND y.given>x.given) '
        'ORDER BY x.next_due',
        [(by ?? DateTime.now().add(const Duration(days: 14))).toIso8601String()]);
    return rows.map(Vaccination.fromMap).toList();
  }

  static Future<int> saveVaccination(Vaccination x) async {
    final d = await db;
    if (x.id == null) {
      x.id = await d.insert('vaccinations', x.toMap());
    } else {
      await d.update('vaccinations', x.toMap(), where: 'id=?', whereArgs: [x.id]);
    }
    petsChanged.value++;
    return x.id!;
  }

  static Future<void> deleteVaccination(int id) async {
    await (await db).delete('vaccinations', where: 'id=?', whereArgs: [id]);
    petsChanged.value++;
  }

  static Future<void> setVaccinationReminded(int id, [bool on = true]) async {
    await (await db).update('vaccinations', {'reminded': on ? 1 : 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Names of vaccines and treatments given before, most used first, to offer as you type.
  static Future<List<String>> vaccineNames() async {
    final rows =
        await (await db).rawQuery('SELECT name, COUNT(*) c FROM vaccinations GROUP BY name ORDER BY c DESC LIMIT 60');
    return [for (final r in rows) r['name'] as String];
  }

  // ---------- certificates ----------
  static const _certSelect = 'SELECT c.*, v.name AS pet_name, p.name AS party_name, n.name AS new_owner_name '
      'FROM certificates c LEFT JOIN pets v ON v.id=c.pet_id LEFT JOIN parties p ON p.id=c.party_id '
      'LEFT JOIN parties n ON n.id=c.new_owner_id ';

  static Future<List<Certificate>> certificates({int? petId, int limit = 300}) async {
    final rows = await (await db).rawQuery(
        '$_certSelect${petId == null ? '' : 'WHERE c.pet_id=$petId '}ORDER BY c.issued DESC, c.id DESC LIMIT $limit');
    return rows.map(Certificate.fromMap).toList();
  }

  static Future<Certificate?> certificate(int id) async {
    final rows = await (await db).rawQuery('${_certSelect}WHERE c.id=?', [id]);
    return rows.isEmpty ? null : Certificate.fromMap(rows.first);
  }

  /// The next number for a [kind] of certificate: `HC-<year>-00001`.
  static Future<String> nextCertificateNo(String kind, [DateTime? at]) async {
    final year = (at ?? DateTime.now()).year;
    final prefix = '${Certificate.prefixes[kind] ?? 'CT'}-$year-';
    final rows = await (await db).rawQuery('SELECT no FROM certificates WHERE no LIKE ?', ['$prefix%']);
    var max = 0;
    for (final r in rows) {
      final n = int.tryParse((r['no'] as String).substring(prefix.length)) ?? 0;
      if (n > max) max = n;
    }
    return '$prefix${'${max + 1}'.padLeft(5, '0')}';
  }

  /// Saves a certificate, numbering a new one. An ownership certificate
  /// moves the pet to its new owner.
  static Future<int> saveCertificate(Certificate c) async {
    final d = await db;
    if (c.no.isEmpty) c.no = await nextCertificateNo(c.kind, c.issued);
    if (c.id == null) {
      c.id = await d.insert('certificates', c.toMap());
    } else {
      await d.update('certificates', c.toMap(), where: 'id=?', whereArgs: [c.id]);
    }
    if ((c.kind == 'ownership' || c.kind == 'adoption') && c.newOwnerId != null && !c.voided) {
      await d.update('pets', {'party_id': c.newOwnerId}, where: 'id=?', whereArgs: [c.petId]);
      petsChanged.value++;
    }
    return c.id!;
  }

  static Future<void> voidCertificate(int id) async {
    await (await db).update('certificates', {'voided': 1}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- messages ----------
  static Future<void> logMessage(MessageLog m) async {
    await (await db).insert('messages', m.toMap());
  }

  static Future<List<MessageLog>> messages({int? partyId, int limit = 200}) async {
    final rows = await (await db)
        .rawQuery('SELECT m.*, p.name AS party_name FROM messages m LEFT JOIN parties p ON p.id=m.party_id '
            '${partyId == null ? '' : 'WHERE m.party_id=$partyId '}ORDER BY m.at DESC LIMIT $limit');
    return rows.map(MessageLog.fromMap).toList();
  }

  // ---------- boarding ----------
  static Future<List<Kennel>> kennels({bool all = false}) async {
    final rows = await (await db).query('kennels', where: all ? null : 'active=1', orderBy: 'kind, name');
    return rows.map(Kennel.fromMap).toList();
  }

  static Future<int> saveKennel(Kennel k) async {
    final d = await db;
    if (k.id == null) return k.id = await d.insert('kennels', k.toMap());
    await d.update('kennels', k.toMap(), where: 'id=?', whereArgs: [k.id]);
    return k.id!;
  }

  /// Kennels are hidden, not deleted, so past stays keep their names.
  static Future<void> deleteKennel(int id) async {
    await (await db).update('kennels', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static const _staySelect = 'SELECT s.*, p.name AS party_name, p.phone AS party_phone, v.name AS pet_name, '
      'v.species AS pet_species, v.photo AS pet_photo, v.allergies AS pet_allergies, k.name AS kennel_name '
      'FROM stays s LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN pets v ON v.id=s.pet_id '
      'LEFT JOIN kennels k ON k.id=s.kennel_id ';

  /// Stays by [statuses] (open ones when null), or one pet's or customer's,
  /// or those overlapping [from]..[to].
  static Future<List<Stay>> stays(
      {List<String>? statuses,
      int? petId,
      int? partyId,
      DateTime? from,
      DateTime? to,
      String q = '',
      int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (statuses != null) {
      where.add('s.status IN (${List.filled(statuses.length, '?').join(',')})');
      args.addAll(statuses);
    } else if (petId == null && partyId == null) {
      where.add("s.status IN ('booked','in')");
    }
    if (petId != null) {
      where.add('s.pet_id=?');
      args.add(petId);
    }
    if (partyId != null) {
      where.add('s.party_id=?');
      args.add(partyId);
    }
    if (from != null && to != null) {
      where.add('s.check_in<? AND COALESCE(s.check_out, s.check_out_plan)>=?');
      args.addAll([to.toIso8601String(), from.toIso8601String()]);
    }
    if (q.isNotEmpty) {
      where.add('(v.name LIKE ? OR p.name LIKE ? OR p.phone LIKE ? OR k.name LIKE ? OR v.chip_key LIKE ?)');
      args.addAll(['%$q%', '%$q%', '%$q%', '%$q%', '%${Pet.chipKey(q)}%']);
    }
    final rows = await (await db).rawQuery(
        '$_staySelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}'
        "ORDER BY CASE s.status WHEN 'in' THEN 0 WHEN 'booked' THEN 1 ELSE 2 END, "
        "CASE WHEN s.status IN ('out','cancelled') THEN s.check_in END DESC, s.check_out_plan, s.check_in LIMIT $limit",
        args);
    return rows.map(Stay.fromMap).toList();
  }

  static Future<Stay?> stay(int? id) async {
    if (id == null) return null;
    final rows = await (await db).rawQuery('${_staySelect}WHERE s.id=?', [id]);
    return rows.isEmpty ? null : Stay.fromMap(rows.first);
  }

  static Future<int> saveStay(Stay st) async {
    final d = await db;
    if (st.id == null) {
      st.id = await d.insert('stays', st.toMap());
    } else {
      await d.update('stays', st.toMap(), where: 'id=?', whereArgs: [st.id]);
    }
    staysChanged.value++;
    return st.id!;
  }

  static Future<void> setStay(int id, Map<String, Object?> values) async {
    await (await db).update('stays', values, where: 'id=?', whereArgs: [id]);
    staysChanged.value++;
  }

  /// Another open stay in the same kennel overlapping [st]'s dates.
  static Future<Stay?> kennelClash(Stay st) async {
    if (st.kennelId == null) return null;
    final rows = await (await db).rawQuery(
        "${_staySelect}WHERE s.kennel_id=? AND s.id<>? AND s.status IN ('booked','in') "
        'AND s.check_in<? AND s.check_out_plan>? LIMIT 1',
        [st.kennelId, st.id ?? -1, st.checkOutPlan.toIso8601String(), st.checkIn.toIso8601String()]);
    return rows.isEmpty ? null : Stay.fromMap(rows.first);
  }

  /// Which kennels are taken now, by kennel id.
  static Future<Map<int, Stay>> occupancy([DateTime? at]) async {
    final now = at ?? DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final rows = await (await db).rawQuery(
        "${_staySelect}WHERE s.kennel_id IS NOT NULL AND (s.status='in' OR (s.status='booked' AND s.check_in<? AND s.check_out_plan>=?))",
        [day.add(const Duration(days: 1)).toIso8601String(), day.toIso8601String()]);
    final out = <int, Stay>{};
    for (final r in rows) {
      final st = Stay.fromMap(r);
      // A pet staying now wins over a booking for the same kennel.
      if (!out.containsKey(st.kennelId) || st.staying) out[st.kennelId!] = st;
    }
    return out;
  }

  static Future<List<StayLog>> stayLogs(int stayId) async {
    final rows = await (await db).rawQuery(
        'SELECT l.*, st.name AS staff_name FROM stay_logs l LEFT JOIN staff st ON st.id=l.staff_id '
        'WHERE l.stay_id=? ORDER BY l.at DESC, l.id DESC',
        [stayId]);
    return rows.map(StayLog.fromMap).toList();
  }

  static Future<void> addStayLog(StayLog l) async {
    await (await db).insert('stay_logs', l.toMap());
  }

  static Future<void> deleteStayLog(int id) async {
    await (await db).delete('stay_logs', where: 'id=?', whereArgs: [id]);
  }

  /// Ticks when stays change.
  static final staysChanged = ValueNotifier<int>(0);

  // ---------- service orders ----------
  static const _jobSelect = 'SELECT j.*, p.name AS party_name, p.phone AS party_phone, st.name AS staff_name, '
      'm.name AS handler_name, v.name AS pet_name, v.species AS pet_species, v.breed AS pet_breed, '
      'v.allergies AS pet_allergies FROM jobs j '
      'LEFT JOIN parties p ON p.id=j.party_id LEFT JOIN staff st ON st.id=j.staff_id '
      'LEFT JOIN staff m ON m.id=j.handler_id LEFT JOIN pets v ON v.id=j.pet_id ';

  /// Saves a service order with its lines (the lines are replaced), and
  /// keeps the pet's weight up to date.
  static Future<int> saveJob(Job j) async {
    final d = await db;
    final id = await d.transaction((t) async {
      final int id;
      if (j.id == null) {
        id = await t.insert('jobs', j.toMap());
      } else {
        id = j.id!;
        await t.update('jobs', j.toMap(), where: 'id=?', whereArgs: [id]);
        await t.delete('job_items', where: 'job_id=?', whereArgs: [id]);
      }
      for (final it in j.items) {
        it.id = await t.insert('job_items', {...it.toMap(), 'job_id': id});
      }
      if (j.petId != null && j.weight > 0) {
        await t.rawUpdate('UPDATE pets SET weight=? WHERE id=?', [j.weight, j.petId]);
      }
      return id;
    });
    j.id = id;
    jobsChanged.value++;
    return id;
  }

  static Future<Job?> job(int? id) async {
    if (id == null) return null;
    final d = await db;
    final rows = await d.rawQuery('${_jobSelect}WHERE j.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.rawQuery(
        'SELECT i.*, st.name AS staff_name FROM job_items i LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE i.job_id=? ORDER BY i.id',
        [id]);
    return Job.fromMap(rows.first, items.map(JobItem.fromMap).toList());
  }

  /// Service orders on the board: [statuses] (all open ones when null) and
  /// [kind], found by number, pet, microchip, customer name or phone;
  /// urgent and late ones first.
  static Future<List<Job>> jobs(
      {List<String>? statuses,
      String q = '',
      String? kind,
      int? partyId,
      int? petId,
      int? handlerId,
      int limit = 300}) async {
    final where = <String>['j.voided=0'];
    final args = <Object?>[];
    if (statuses != null) {
      where.add('j.status IN (${List.filled(statuses.length, '?').join(',')})');
      args.addAll(statuses);
    } else if (partyId == null && petId == null) {
      where.add("j.status<>'delivered'");
    }
    if (partyId != null) {
      where.add('j.party_id=?');
      args.add(partyId);
    }
    if (kind != null) {
      where.add('j.kind=?');
      args.add(kind);
    }
    if (petId != null) {
      where.add('j.pet_id=?');
      args.add(petId);
    }
    if (handlerId != null) {
      where.add('j.handler_id=?');
      args.add(handlerId);
    }
    if (q.isNotEmpty) {
      final n = int.tryParse(q.replaceAll(RegExp(r'^[#A-Za-z]+'), ''));
      where.add('(j.id=? OR v.name LIKE ? OR p.name LIKE ? OR p.phone LIKE ? OR j.bay=? OR v.chip_key LIKE ?)');
      args.addAll([n ?? -1, '%$q%', '%$q%', '%$q%', q, '%${Pet.chipKey(q)}%']);
    }
    final rows = await (await db).rawQuery(
        '${_jobSelect}WHERE ${where.join(' AND ')} '
        "ORDER BY CASE WHEN j.status='delivered' THEN 1 ELSE 0 END, "
        'CASE WHEN j.status=\'delivered\' THEN j.delivered_at END DESC, j.urgent DESC, '
        'COALESCE(j.promised_at, j.date), j.id LIMIT $limit',
        args);
    return rows.map((r) => Job.fromMap(r)).toList();
  }

  /// The service order with this code (its barcode "JOB42", "00042" or
  /// "42"), or the open order of the pet with this microchip or tag.
  static Future<Job?> jobByCode(String code) async {
    final c = code.trim().toUpperCase();
    final n = int.tryParse(c.replaceAll(RegExp(r'^(JOB|#)'), '').split('-').first);
    if (n != null && c.length < 9) return job(n);
    final v = await petByCode(c);
    if (v == null) return null;
    final open = await jobs(petId: v.id, statuses: Job.statuses.where((s) => s != 'delivered').toList(), limit: 1);
    return open.isEmpty ? null : job(open.first.id);
  }

  /// Moves service order [id] to [status], stamping when it was approved,
  /// ready or collected.
  static Future<void> setJobStatus(int id, String status) async {
    final now = DateTime.now().toIso8601String();
    final d = await db;
    final j = await job(id);
    await d.update(
        'jobs',
        {
          'status': status,
          if (status == 'repair' && j?.approvedAt == null) 'approved_at': now,
          if (status == 'ready') 'ready_at': now,
          if (status == 'delivered') 'delivered_at': now,
          if (Job.statuses.indexOf(status) < Job.statuses.indexOf('ready')) ...{'ready_at': null, 'delivered_at': null},
        },
        where: 'id=?',
        whereArgs: [id]);
    if (status == 'delivered') {
      await d.update('appointments', {'status': 'done'},
          where: "job_id=? AND kind='delivery' AND status IN ('booked','confirmed')", whereArgs: [id]);
      // The next grooming or re-check, set on the order, goes to the pet.
      if (j?.petId != null && j!.nextDate != null) {
        await d.update('pets', {'next_date': j.nextDate!.toIso8601String()}, where: 'id=?', whereArgs: [j.petId]);
        petsChanged.value++;
      }
    }
    jobsChanged.value++;
  }

  static Future<void> setJob(int id, Map<String, Object?> values) async {
    await (await db).update('jobs', values, where: 'id=?', whereArgs: [id]);
    jobsChanged.value++;
  }

  /// Cancels a service order that has no live invoice.
  static Future<bool> voidJob(int id) async {
    final j = await job(id);
    if (j == null) return true;
    if (j.saleId != null) return false;
    final d = await db;
    await d.update('jobs', {'voided': 1}, where: 'id=?', whereArgs: [id]);
    await d.update('appointments', {'status': 'cancelled'},
        where: "job_id=? AND status IN ('booked','confirmed')", whereArgs: [id]);
    jobsChanged.value++;
    return true;
  }

  /// Ticks when service orders or invoices change outside the board.
  static final jobsChanged = ValueNotifier<int>(0);

  /// The board's counts and today's figures.
  static Future<BoardCounts> board() async {
    final d = await db;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).toIso8601String();
    final to = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    final rows = await d
        .rawQuery("SELECT status s, COUNT(*) c FROM jobs WHERE voided=0 AND status<>'delivered' GROUP BY status");
    int c(String s) => (rows.where((r) => r['s'] == s).firstOrNull?['c'] as int?) ?? 0;
    final late = (await d.rawQuery(
                "SELECT COUNT(*) c FROM jobs WHERE voided=0 AND status NOT IN ('ready','delivered') AND promised_at IS NOT NULL AND promised_at<?",
                [now.toIso8601String()]))
            .first['c'] as int? ??
        0;
    final bookings = (await d.rawQuery(
                "SELECT COUNT(*) c FROM appointments WHERE start>=? AND start<? AND status IN ('booked','confirmed')",
                [from, to]))
            .first['c'] as int? ??
        0;
    final rev = (await d.rawQuery('SELECT SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<?', [from, to]))
        .first['t'];
    final boarding = (await d.rawQuery("SELECT COUNT(*) c FROM stays WHERE status='in'")).first['c'] as int? ?? 0;
    final arrivals = (await d.rawQuery(
                "SELECT COUNT(*) c FROM stays WHERE status='booked' AND check_in>=? AND check_in<?", [from, to]))
            .first['c'] as int? ??
        0;
    final departures = (await d.rawQuery("SELECT COUNT(*) c FROM stays WHERE status='in' AND check_out_plan<?", [to]))
            .first['c'] as int? ??
        0;
    final vaccines = (await vaccinesDue(by: now.add(const Duration(days: 7)))).length;
    return BoardCounts(c('received') + c('diagnosis'), c('approval'), c('repair') + c('parts'), c('ready'), late,
        bookings, (rev as num?)?.toDouble() ?? 0,
        boarding: boarding, arrivals: arrivals, departures: departures, vaccinesDue: vaccines);
  }

  // ---------- staff ----------
  static Future<List<Staff>> staff({bool all = false, bool drivers = false}) async {
    final where = [if (!all) 'active=1', if (drivers) "role='driver'"];
    final rows = await (await db).query('staff', where: where.isEmpty ? null : where.join(' AND '), orderBy: 'name');
    return rows.map(Staff.fromMap).toList();
  }

  /// Drivers, or everyone when the shop has none.
  static Future<List<Staff>> drivers() async {
    final d = await staff(drivers: true);
    return d.isNotEmpty ? d : staff();
  }

  /// Groomers, vets, keepers and trainers, or everyone when there are none.
  static Future<List<Staff>> handlers() async {
    final all = await staff();
    final t = all.where((s) => s.isHandler).toList();
    return t.isNotEmpty ? t : all;
  }

  /// The shop's vets.
  static Future<List<Staff>> vets() async => (await staff()).where((s) => s.isVet).toList();

  static Future<Staff?> staffMember(int? id) async {
    if (id == null) return null;
    final rows = await (await db).query('staff', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Staff.fromMap(rows.first);
  }

  static Future<int> saveStaff(Staff st) async {
    final d = await db;
    if (st.id == null) return st.id = await d.insert('staff', st.toMap());
    await d.update('staff', st.toMap(), where: 'id=?', whereArgs: [st.id]);
    return st.id!;
  }

  /// Staff are hidden, not deleted, so past orders keep their names.
  static Future<void> deleteStaff(int id) async {
    await (await db).update('staff', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Each staff member's invoice lines in [from]..[to]: the line after the
  /// invoice discount and without tax, and the commission at the rate saved
  /// with the invoice.
  static Future<List<StaffCommission>> commissions(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT i.staff_id id, COALESCE(st.name, \'#\' || i.staff_id) name, COUNT(*) q, SUM($netLine) n, '
        'SUM($netLine * i.commission_pct / 100) c '
        'FROM sale_items i JOIN sales s ON s.id=i.sale_id LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE s.voided=0 AND i.staff_id IS NOT NULL AND s.date>=? AND s.date<? '
        'GROUP BY i.staff_id ORDER BY c DESC, n DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    return [
      for (final r in rows)
        StaffCommission(r['id'] as int, r['name'] as String, n(r['q']), r2(n(r['n'])), r2(n(r['c']))),
    ];
  }

  // ---------- bookings and pet taxi trips ----------
  static const _apptSelect = 'SELECT a.*, st.name AS staff_name, v.name AS pet_name FROM appointments a '
      'LEFT JOIN staff st ON st.id=a.staff_id LEFT JOIN pets v ON v.id=a.pet_id ';

  static Future<List<Appointment>> appointments(DateTime from, DateTime to, {int? staffId, int? partyId}) async {
    final rows = await (await db).rawQuery(
        '${_apptSelect}WHERE a.start>=? AND a.start<?'
        '${staffId == null ? '' : ' AND a.staff_id=$staffId'}${partyId == null ? '' : ' AND a.party_id=$partyId'}'
        ' ORDER BY a.start',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A customer's bookings, newest first.
  static Future<List<Appointment>> clientAppointments(int partyId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.party_id=? ORDER BY a.start DESC', [partyId]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A service order's bookings and pet taxi trips.
  static Future<List<Appointment>> jobAppointments(int jobId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.job_id=? ORDER BY a.start', [jobId]);
    return rows.map(Appointment.fromMap).toList();
  }

  static Future<Appointment?> appointment(int id) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.id=?', [id]);
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  static Future<int> saveAppointment(Appointment a) async {
    final d = await db;
    if (a.id == null) {
      a.id = await d.insert('appointments', a.toMap());
    } else {
      await d.update('appointments', a.toMap(), where: 'id=?', whereArgs: [a.id]);
    }
    appointmentsChanged.value++;
    return a.id!;
  }

  static Future<void> setAppointment(int id, Map<String, Object?> values) async {
    await (await db).update('appointments', values, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteAppointment(int id) async {
    await (await db).delete('appointments', where: 'id=?', whereArgs: [id]);
  }

  /// Another live booking of the same staff member overlapping [a].
  static Future<Appointment?> clash(Appointment a) async {
    if (a.staffId == null) return null;
    final rows = await (await db).rawQuery(
        "${_apptSelect}WHERE a.staff_id=? AND a.status IN ('booked','confirmed') AND a.id<>? AND a.start<? AND a.start>=?",
        [a.staffId, a.id ?? -1, a.end.toIso8601String(), a.start.subtract(const Duration(days: 1)).toIso8601String()]);
    for (final r in rows) {
      final o = Appointment.fromMap(r);
      if (o.end.isAfter(a.start)) return o;
    }
    return null;
  }

  /// Ticks when bookings change outside the schedule screen.
  static final appointmentsChanged = ValueNotifier<int>(0);

  // ---------- ZATCA documents ----------
  static Future<int> addZatcaDoc(Map<String, Object?> row) async => (await db).insert('zatca_docs', row);

  static Future<Map<String, Object?>?> zatcaDoc(int saleId, String type) async {
    final rows = await (await db)
        .query('zatca_docs', where: 'sale_id=? AND type=?', whereArgs: [saleId, type], orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Documents not yet accepted by ZATCA, oldest first.
  static Future<List<Map<String, Object?>>> zatcaPending() async =>
      (await db).query('zatca_docs', where: "status<>'reported'", orderBy: 'id');

  static Future<void> setZatcaStatus(int id, String status, String message) async {
    await (await db).update('zatca_docs', {'status': status, 'message': message}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- purchases ----------
  static Future<int> savePurchase(Purchase pu, {bool updateCost = true}) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('purchases', pu.toMap()..remove('id'));
      for (final it in pu.items) {
        await t.insert('purchase_items', {...it.toMap(), 'purchase_id': id});
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
          if (updateCost) {
            await t.rawUpdate('UPDATE products SET cost=? WHERE id=?', [it.cost, it.productId]);
          }
        }
      }
      final due = r2(pu.total - pu.paid);
      if (pu.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, pu.partyId]);
      }
      return id;
    });
  }

  static const _purchaseSelect =
      'SELECT u.*, p.name AS party_name FROM purchases u LEFT JOIN parties p ON p.id=u.party_id ';

  static Future<List<Purchase>> purchases(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery('${_purchaseSelect}WHERE u.date>=? AND u.date<? ORDER BY u.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Purchase.fromMap(r, const [])).toList();
  }

  static Future<Purchase?> purchase(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_purchaseSelect}WHERE u.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.query('purchase_items', where: 'purchase_id=?', whereArgs: [id], orderBy: 'id');
    return Purchase.fromMap(rows.first, items.map(PurchaseItem.fromMap).toList());
  }

  // ---------- expenses ----------
  static Future<void> saveExpense(Expense e) async {
    final d = await db;
    if (e.id == null) {
      e.id = await d.insert('expenses', e.toMap()..remove('id'));
    } else {
      await d.update('expenses', e.toMap(), where: 'id=?', whereArgs: [e.id]);
    }
  }

  static Future<void> deleteExpense(int id) async {
    await (await db).delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Expense>> expenses(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery('SELECT * FROM expenses WHERE date>=? AND date<? ORDER BY date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Expense.fromMap).toList();
  }

  // ---------- reports ----------
  /// Money received in [from]..[to]: paid on invoices (not from prepaid
  /// credit), paid later, on account and top-ups.
  static Future<double> collected(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    final s = (await d.rawQuery(
            "SELECT SUM(paid) t FROM sales WHERE voided=0 AND method<>'wallet' AND date>=? AND date<?", a))
        .first['t'];
    final p = (await d.rawQuery(
            "SELECT SUM(p.amount) t FROM payments p JOIN parties x ON x.id=p.party_id "
            "WHERE x.kind='C' AND p.kind<>'bonus' AND COALESCE(p.method,'')<>'wallet' AND p.date>=? AND p.date<?",
            a))
        .first['t'];
    return r2(((s as num?)?.toDouble() ?? 0) + ((p as num?)?.toDouble() ?? 0));
  }

  static Future<Report> report(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final s = (await d.rawQuery(
            'SELECT COUNT(*) c, SUM(total) t, SUM(discount) dis, SUM(tax) tax '
            'FROM sales WHERE voided=0 AND date>=? AND date<?',
            a))
        .first;
    final cogs = (await d.rawQuery(
            'SELECT SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id '
            'WHERE s.voided=0 AND s.date>=? AND s.date<?',
            a))
        .first;
    final exp = (await d.rawQuery('SELECT SUM(amount) t FROM expenses WHERE date>=? AND date<?', a)).first;
    final pur = (await d.rawQuery('SELECT SUM(total) t FROM purchases WHERE date>=? AND date<?', a)).first;
    final top = await d.rawQuery(
        'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.price) t FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 10',
        a);
    final byExp = await d.rawQuery(
        "SELECT COALESCE(NULLIF(category,''),'-') c, SUM(amount) t FROM expenses WHERE date>=? AND date<? "
        'GROUP BY c ORDER BY t DESC',
        a);
    final recv = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='C' AND balance>0")).first;
    final payable = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='S'")).first;
    final stock = (await d.rawQuery(
            'SELECT SUM(stock*cost) c, SUM(stock*price) p FROM products WHERE active=1 AND track_stock=1 AND stock>0'))
        .first;
    // Sales are stored tax-inclusive; revenue excludes tax collected.
    final revenue = n(s['t']) - n(s['tax']);
    return Report(
      count: (s['c'] as int?) ?? 0,
      sales: n(s['t']),
      tax: n(s['tax']),
      discount: n(s['dis']),
      collected: await collected(from, to),
      cogs: n(cogs['c']),
      gross: revenue - n(cogs['c']),
      expenses: n(exp['t']),
      purchases: n(pur['t']),
      receivable: n(recv['t']),
      payable: n(payable['t']),
      stockCost: n(stock['c']),
      stockValue: n(stock['p']),
      top: top.map((r) => (r['name'] as String, n(r['q']), n(r['t']))).toList(),
      expenseByCategory: byExp.map((r) => (r['c'] as String, n(r['t']))).toList(),
    );
  }

  /// Sales totals across [from]..[to] (to exclusive): one bar a day for up to
  /// 62 days, otherwise one a month. Returns (bucket start, total, monthly).
  static Future<(List<(DateTime, double)>, bool)> series(DateTime from, DateTime to) async {
    final monthly = to.difference(from).inDays > 62;
    final len = monthly ? 7 : 10;
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,$len) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<? GROUP BY d',
        [from.toIso8601String(), to.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num?)?.toDouble() ?? 0};
    final out = <(DateTime, double)>[];
    var d = monthly ? DateTime(from.year, from.month) : DateTime(from.year, from.month, from.day);
    while (d.isBefore(to) && out.length < 400) {
      out.add((d, m[d.toIso8601String().substring(0, len)] ?? 0));
      d = monthly ? DateTime(d.year, d.month + 1) : DateTime(d.year, d.month, d.day + 1);
    }
    return (out, monthly);
  }

  /// Daily totals for the last [days] days (oldest first).
  static Future<List<(DateTime, double)>> daily(int days) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,10) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? GROUP BY d',
        [start.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num).toDouble()};
    return List.generate(days, (i) {
      final day = start.add(Duration(days: i));
      final k = day.toIso8601String().substring(0, 10);
      return (day, m[k] ?? 0);
    });
  }
}
