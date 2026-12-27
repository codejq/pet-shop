import 'app_state.dart';
import 'db.dart';
import 'care.dart';
import 'models.dart';

/// A report section: a title and its (label, value) rows.
typedef Section = (String, List<(String, String)>);

/// The reports listed on the Reports page besides the summary and
/// commissions, which have their own screens.
const reportKinds = [
  'jobs_report',
  'work_report',
  'handlers_report',
  'pets_report',
  'boarding_report',
  'vaccinations_report',
  'animals_report',
  'bookings_report',
  'staff_report',
  'clients_report',
  'sales_report',
  'product_profit',
  'tax_report',
  'expense_report',
  'purchase_report',
  'receivables',
  'payables',
  'inventory_report',
];

/// Reports that show the current state rather than a period.
const snapshotReports = {'receivables', 'payables', 'inventory_report'};

/// Pet shop reports shown first on the Reports page.
const workshopReports = [
  'jobs_report',
  'work_report',
  'handlers_report',
  'pets_report',
  'boarding_report',
  'vaccinations_report',
  'animals_report',
  'bookings_report',
  'staff_report',
  'clients_report',
];

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _m(Object? v) => app.money(_n(v));
String _pct(double part, double whole) => whole == 0 ? '' : ' (${(part / whole * 100).toStringAsFixed(1)}%)';

/// The financial summary: sales, profit, purchases and balances.
List<Section> summarySections(Report r) => [
      (
        tr('sales'),
        [
          (tr('invoices_count'), '${r.count}'),
          (tr('sales'), app.money(r.sales)),
          (tr('discount'), app.money(r.discount)),
          (tr('tax'), app.money(r.tax)),
          (tr('revenue'), app.money(r.sales - r.tax)),
          (tr('collected'), app.money(r.collected)),
        ]
      ),
      (
        tr('profit'),
        [
          (tr('revenue'), app.money(r.sales - r.tax)),
          (tr('cogs'), '- ${app.money(r.cogs)}'),
          (tr('gross_profit'), app.money(r.gross)),
          (tr('expenses'), '- ${app.money(r.expenses)}'),
          (tr('net_profit'), app.money(r.net)),
        ]
      ),
      (tr('purchases'), [(tr('purchases'), app.money(r.purchases))]),
      (
        tr('balance'),
        [
          (tr('receivable'), app.money(r.receivable)),
          (tr('payable'), app.money(r.payable)),
          (tr('stock_cost'), app.money(r.stockCost)),
          (tr('stock_value'), app.money(r.stockValue)),
        ]
      ),
      if (r.top.isNotEmpty)
        (tr('top_products'), [for (final t in r.top) ('${t.$1} (${app.number(t.$2)})', app.money(t.$3))]),
      if (r.expenseByCategory.isNotEmpty)
        (tr('expenses_by_cat'), [for (final e in r.expenseByCategory) (e.$1, app.money(e.$2))]),
    ];

/// The report title with its date or period, for the PDF.
String reportTitle(String kind, DateTime from, DateTime to) => snapshotReports.contains(kind)
    ? '${tr(kind)} ${app.date(DateTime.now())}'
    : '${tr(kind)} ${app.date(from)} - ${app.date(to.subtract(const Duration(days: 1)))}';

/// The sections of report [kind] for [from]..[to] (to exclusive).
Future<List<Section>> reportSections(String kind, DateTime from, DateTime to) async {
  final d = await Db.db;
  final a = [from.toIso8601String(), to.toIso8601String()];
  switch (kind) {
    case 'financial_summary':
      return summarySections(await Db.report(from, to));

    case 'sales_report':
      final (series, monthly) = await Db.series(from, to);
      final totals = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x, SUM(discount) dis, SUM(paid) p '
              'FROM sales WHERE voided=0 AND date>=? AND date<?',
              a))
          .first;
      final byMethod = await d.rawQuery(
          "SELECT COALESCE(NULLIF(method,''),'cash') k, COUNT(*) c, SUM(total) t FROM sales "
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY t DESC',
          a);
      final byCustomer = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(s.total) t FROM sales s LEFT JOIN parties p ON p.id=s.party_id '
          'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY s.party_id ORDER BY t DESC LIMIT 50',
          a);
      final voided =
          (await d.rawQuery('SELECT COUNT(*) c, SUM(total) t FROM sales WHERE voided=1 AND date>=? AND date<?', a))
              .first;
      final count = (totals['c'] as int?) ?? 0;
      return [
        (
          tr('sales'),
          [
            (tr('invoices_count'), '$count'),
            (tr('total'), _m(totals['t'])),
            (tr('discount'), _m(totals['dis'])),
            (tr('tax'), _m(totals['x'])),
            (tr('collected'), _m(totals['p'])),
            (tr('due'), app.money(_n(totals['t']) - _n(totals['p']))),
            (tr('avg_invoice'), app.money(count == 0 ? 0 : _n(totals['t']) / count)),
          ]
        ),
        (
          tr(monthly ? 'sales_by_month' : 'sales_by_day'),
          [
            for (final x in series)
              if (x.$2 != 0)
                (monthly ? '${x.$1.year}/${x.$1.month.toString().padLeft(2, '0')}' : app.date(x.$1), app.money(x.$2)),
          ]
        ),
        (tr('by_method'), [for (final r in byMethod) ('${tr(r['k'] as String)} (${r['c']})', _m(r['t']))]),
        (
          tr('by_customer'),
          [
            for (final r in byCustomer) ('${(r['k'] as String?) ?? tr('walk_in')} (${r['c']})', _m(r['t'])),
          ]
        ),
        (tr('voided'), [(tr('invoices_count'), '${voided['c'] ?? 0}'), (tr('total'), _m(voided['t']))]),
      ];

    case 'product_profit':
      final rows = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c '
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY i.name ORDER BY (t-c) DESC',
          a);
      var revenue = 0.0, cost = 0.0;
      for (final r in rows) {
        revenue += _n(r['t']);
        cost += _n(r['c']);
      }
      return [
        (
          tr('profit'),
          [
            (tr('revenue'), app.money(revenue)),
            (tr('cogs'), app.money(cost)),
            (tr('gross_profit'), app.money(revenue - cost) + _pct(revenue - cost, revenue)),
          ]
        ),
        (
          tr('profit_by_product'),
          [
            for (final r in rows)
              (
                '${r['name']} (${app.number(_n(r['q']))})',
                app.money(_n(r['t']) - _n(r['c'])) + _pct(_n(r['t']) - _n(r['c']), _n(r['t']))
              ),
          ]
        ),
      ];

    case 'tax_report':
      final t = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x FROM sales WHERE voided=0 AND date>=? AND date<?', a))
          .first;
      final monthly = to.difference(from).inDays > 62;
      final len = monthly ? 7 : 10;
      final rows = await d.rawQuery(
          'SELECT substr(date,1,$len) k, SUM(total) t, SUM(tax) x FROM sales '
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY k',
          a);
      return [
        (
          tr('tax_report'),
          [
            (tr('invoices_count'), '${t['c'] ?? 0}'),
            (tr('taxable_amount'), app.money(_n(t['t']) - _n(t['x']))),
            (tr('tax'), _m(t['x'])),
            (tr('total_with_tax'), _m(t['t'])),
            if (app.taxNumber.isNotEmpty) (tr(app.country == 'SA' ? 'vat_number' : 'tax_number'), app.taxNumber),
          ]
        ),
        (
          tr(monthly ? 'tax_by_month' : 'tax_by_day'),
          [
            for (final r in rows)
              ((r['k'] as String).replaceAll('-', '/'), '${_m(r['x'])}  /  ${app.money(_n(r['t']) - _n(r['x']))}'),
          ]
        ),
      ];

    case 'expense_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(amount) t FROM expenses "
          'WHERE date>=? AND date<? GROUP BY c ORDER BY t DESC',
          a);
      final all = await d.rawQuery(
          'SELECT date, category, note, amount FROM expenses WHERE date>=? AND date<? ORDER BY date DESC', a);
      final total = byCat.fold(0.0, (s, r) => s + _n(r['t']));
      return [
        (
          tr('expenses_by_cat'),
          [
            for (final r in byCat) ('${r['c']} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
            (tr('total'), app.money(total)),
          ]
        ),
        (
          tr('expenses'),
          [
            for (final r in all)
              (
                [
                  app.date(DateTime.parse(r['date'] as String)),
                  if ((r['category'] as String? ?? '').isNotEmpty) r['category'],
                  if ((r['note'] as String? ?? '').isNotEmpty) r['note'],
                ].join(' · '),
                _m(r['amount'])
              ),
          ]
        ),
      ];

    case 'purchase_report':
      final bySupplier = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(u.total) t, SUM(u.paid) p FROM purchases u '
          'LEFT JOIN parties p ON p.id=u.party_id WHERE u.date>=? AND u.date<? GROUP BY u.party_id ORDER BY t DESC',
          a);
      final top = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.cost) t FROM purchase_items i JOIN purchases u ON u.id=i.purchase_id '
          'WHERE u.date>=? AND u.date<? GROUP BY i.name ORDER BY t DESC LIMIT 50',
          a);
      final total = bySupplier.fold(0.0, (s, r) => s + _n(r['t']));
      final paid = bySupplier.fold(0.0, (s, r) => s + _n(r['p']));
      return [
        (
          tr('purchases'),
          [
            (tr('invoices_count'), '${bySupplier.fold(0, (s, r) => s + ((r['c'] as int?) ?? 0))}'),
            (tr('total'), app.money(total)),
            (tr('paid'), app.money(paid)),
            (tr('due'), app.money(total - paid)),
          ]
        ),
        (
          tr('by_supplier'),
          [
            for (final r in bySupplier) ('${(r['k'] as String?) ?? '-'} (${r['c']})', _m(r['t'])),
          ]
        ),
        (tr('items'), [for (final r in top) ('${r['name']} (${app.number(_n(r['q']))})', _m(r['t']))]),
      ];

    case 'jobs_report':
      // Service orders opened in the period and how the work went.
      final t = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(urgent) u, SUM(CASE WHEN follow_up_of IS NOT NULL THEN 1 ELSE 0 END) w, '
              'SUM(CASE WHEN ready_at IS NOT NULL AND promised_at IS NOT NULL AND ready_at<=promised_at THEN 1 ELSE 0 END) ok, '
              'SUM(CASE WHEN ready_at IS NOT NULL THEN 1 ELSE 0 END) rd, '
              'AVG(CASE WHEN ready_at IS NOT NULL THEN (julianday(ready_at)-julianday(date))*24 END) h, '
              'AVG(CASE WHEN approved_at IS NOT NULL THEN (julianday(approved_at)-julianday(date))*24 END) ah '
              'FROM jobs WHERE voided=0 AND date>=? AND date<?',
              a))
          .first;
      final delivered = (await d.rawQuery(
              "SELECT COUNT(*) c FROM jobs WHERE voided=0 AND status='delivered' AND delivered_at>=? AND delivered_at<?",
              a))
          .first;
      final billed = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(s.total) t FROM sales s JOIN jobs j ON j.id=s.job_id '
              'WHERE s.voided=0 AND s.date>=? AND s.date<?',
              a))
          .first;
      final byStatus = await d
          .rawQuery("SELECT status s, COUNT(*) c FROM jobs WHERE voided=0 AND status<>'delivered' GROUP BY status");
      final byKind = await d.rawQuery(
          'SELECT kind k, COUNT(*) c FROM jobs WHERE voided=0 AND date>=? AND date<? GROUP BY kind', a);
      final waiting = await d.rawQuery(
          "SELECT j.id, j.ready_at r, p.name n, p.phone ph, v.name pl FROM jobs j LEFT JOIN parties p ON p.id=j.party_id "
          "LEFT JOIN pets v ON v.id=j.pet_id WHERE j.voided=0 AND j.status='ready' ORDER BY j.ready_at LIMIT 60");
      final late = await d.rawQuery(
          "SELECT j.id, j.promised_at d, p.name n, v.name pl FROM jobs j LEFT JOIN parties p ON p.id=j.party_id "
          "LEFT JOIN pets v ON v.id=j.pet_id WHERE j.voided=0 AND j.status NOT IN ('ready','delivered') "
          'AND j.promised_at<? ORDER BY j.promised_at LIMIT 60',
          [DateTime.now().toIso8601String()]);
      final count = (t['c'] as int?) ?? 0;
      final ready = _n(t['rd']);
      final invoices = (billed['c'] as int?) ?? 0;
      String hours(Object? v) =>
          v == null ? '-' : '${app.number((_n(v) * 10).roundToDouble() / 10)} ${tr('hours_long')}';
      return [
        (
          tr('jobs_report'),
          [
            (tr('jobs_opened'), '$count'),
            (tr('jobs_delivered'), '${delivered['c'] ?? 0}'),
            (tr('urgent'), '${app.number(_n(t['u']))}${_pct(_n(t['u']), count.toDouble())}'),
            (tr('follow_ups'), '${app.number(_n(t['w']))}${_pct(_n(t['w']), count.toDouble())}'),
            (tr('time_to_approval'), hours(t['ah'])),
            (tr('turnaround'), hours(t['h'])),
            (tr('on_time'), ready == 0 ? '-' : '${(_n(t['ok']) / ready * 100).toStringAsFixed(0)}%'),
            (tr('job_invoices'), '$invoices  ·  ${_m(billed['t'])}'),
            (tr('avg_job'), app.money(invoices == 0 ? 0 : _n(billed['t']) / invoices)),
          ]
        ),
        (
          tr('by_service'),
          [
            for (final k in jobKinds)
              for (final r in byKind.where((r) => r['k'] == k)) (tr('jk_$k'), '${r['c']}'),
          ]
        ),
        (
          tr('in_workshop'),
          [
            for (final st in Job.statuses)
              for (final r in byStatus.where((r) => r['s'] == st)) (tr('js_$st'), '${r['c']}'),
          ]
        ),
        (
          tr('late_jobs'),
          [
            for (final r in late)
              (
                '#${ticketOf(r['id'] as int)}  ${r['pl'] ?? ''}  ${r['n'] ?? ''}',
                app.dateTime(DateTime.parse(r['d'] as String))
              ),
          ]
        ),
        (
          tr('not_collected'),
          [
            for (final r in waiting)
              (
                '#${ticketOf(r['id'] as int)}  ${r['pl'] ?? ''}  ${r['n'] ?? ''}${(r['ph'] as String? ?? '').isEmpty ? '' : ' (${r['ph']})'}',
                r['r'] == null ? '' : app.date(DateTime.parse(r['r'] as String))
              ),
          ]
        ),
      ];

    case 'work_report':
      // What the shop sold: products, services, animals and other charges.
      final byKind = await d.rawQuery(
          "SELECT COALESCE(i.kind, 'other') k, COUNT(*) n, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c "
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY k',
          a);
      final services = await d.rawQuery(
          "SELECT i.name n, COUNT(*) c, SUM(i.qty) q, SUM(${Db.netLine}) t FROM sale_items i JOIN sales s ON s.id=i.sale_id "
          "WHERE s.voided=0 AND i.kind='service' AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 30",
          a);
      final products = await d.rawQuery(
          "SELECT i.name n, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id "
          "WHERE s.voided=0 AND i.kind='product' AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 30",
          a);
      final total = byKind.fold(0.0, (x, r) => x + _n(r['t']));
      return [
        (
          tr('work_report'),
          [
            for (final k in itemKinds)
              for (final r in byKind.where((r) => r['k'] == k))
                ('${kindName(k)} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
            (tr('total'), app.money(total)),
            for (final r in byKind.where((r) => r['k'] == 'product'))
              (tr('products_margin'), app.money(_n(r['t']) - _n(r['c'])) + _pct(_n(r['t']) - _n(r['c']), _n(r['t']))),
          ]
        ),
        (
          tr('top_services'),
          [
            for (final r in services) ('${r['n']} (${r['c']})', _m(r['t'])),
          ]
        ),
        (
          tr('top_products'),
          [
            for (final r in products)
              (
                '${r['n']} (${app.number(_n(r['q']))})',
                '${_m(r['t'])}  ·  ${tr('profit')} ${app.money(_n(r['t']) - _n(r['c']))}'
              ),
          ]
        ),
      ];

    case 'handlers_report':
      // Per groomer, vet or keeper: the lines they did, services sold and commission.
      final lines = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, "
          "SUM(CASE WHEN i.kind='service' THEN ${Db.netLine} ELSE 0 END) l, "
          'SUM(${Db.netLine} * i.commission_pct / 100) k '
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id LEFT JOIN staff st ON st.id=i.staff_id '
          'WHERE s.voided=0 AND i.staff_id IS NOT NULL AND s.date>=? AND s.date<? GROUP BY i.staff_id ORDER BY l DESC',
          a);
      final lead = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, SUM(CASE WHEN j.status='delivered' THEN 1 ELSE 0 END) dl, "
          "SUM(CASE WHEN j.kind='grooming' THEN 1 ELSE 0 END) g, SUM(CASE WHEN j.kind='vet' THEN 1 ELSE 0 END) v "
          'FROM jobs j LEFT JOIN staff st ON st.id=j.handler_id WHERE j.voided=0 AND j.handler_id IS NOT NULL '
          'AND j.date>=? AND j.date<? GROUP BY j.handler_id ORDER BY c DESC',
          a);
      return [
        (
          tr('services_by_handler'),
          [
            for (final r in lines)
              (
                '${r['n']} (${r['c']})',
                '${_m(r['l'])}${_n(r['k']) > 0 ? '  ·  ${tr('commission')} ${_m(r['k'])}' : ''}'
              ),
          ]
        ),
        (
          tr('orders_by_handler'),
          [
            for (final r in lead)
              (
                '${r['n']}',
                '${r['c']} ${tr('jobs')}  ·  ${tr('jk_grooming')} ${r['g']}  ·  ${tr('jk_vet')} ${r['v']}  ·  ${tr('js_delivered')} ${r['dl']}'
              ),
          ]
        ),
      ];

    case 'pets_report':
      // Pets: how many, which species, who came most, and who is due.
      final served = (await d.rawQuery(
              'SELECT COUNT(DISTINCT pet_id) c FROM jobs WHERE voided=0 AND pet_id IS NOT NULL AND date>=? AND date<?',
              a))
          .first;
      final all = (await d.rawQuery("SELECT COUNT(*) c FROM pets WHERE active=1 AND status='active'")).first;
      final chipped =
          (await d.rawQuery("SELECT COUNT(*) c FROM pets WHERE active=1 AND status='active' AND chip_key IS NOT NULL"))
              .first;
      final newPets = (await d.rawQuery(
              "SELECT COUNT(*) c FROM pets WHERE active=1 AND id IN (SELECT pet_id FROM jobs WHERE date>=? AND date<? "
              'AND pet_id NOT IN (SELECT pet_id FROM jobs WHERE date<? AND pet_id IS NOT NULL))',
              [...a, a.first]))
          .first;
      final bySpecies = await d.rawQuery(
          "SELECT species s, COUNT(*) c FROM pets WHERE active=1 AND status='active' GROUP BY species ORDER BY c DESC");
      final byBreed = await d.rawQuery(
          "SELECT COALESCE(NULLIF(breed,''),'-') b, species s, COUNT(*) c FROM pets WHERE active=1 AND status='active' "
          'GROUP BY b, s ORDER BY c DESC LIMIT 20');
      final top = await d.rawQuery(
          'SELECT v.name pl, v.species sp, p.name n, COUNT(s.id) c, SUM(s.total) t FROM sales s '
          'JOIN pets v ON v.id=s.pet_id LEFT JOIN parties p ON p.id=v.party_id '
          'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY s.pet_id ORDER BY t DESC LIMIT 30',
          a);
      final certs = await d.rawQuery(
          'SELECT kind k, COUNT(*) c FROM certificates WHERE voided=0 AND issued>=? AND issued<? GROUP BY kind', a);
      final due = await Db.petsDue();
      return [
        (
          tr('pets'),
          [
            (tr('all_pets'), '${all['c'] ?? 0}'),
            (tr('pets_served'), '${served['c'] ?? 0}'),
            (tr('new_pets'), '${newPets['c'] ?? 0}'),
            (tr('chipped'), '${chipped['c'] ?? 0}${_pct(_n(chipped['c']), _n(all['c']))}'),
            (tr('groom_due'), '${due.length}'),
          ]
        ),
        (tr('by_species'), [for (final r in bySpecies) (speciesName(r['s'] as String?), '${r['c']}')]),
        (tr('by_breed'), [for (final r in byBreed) ('${r['b']} (${speciesName(r['s'] as String?)})', '${r['c']}')]),
        (
          tr('top_pets'),
          [
            for (final r in top)
              ('${r['pl']} (${speciesName(r['sp'] as String?)})  ${r['n'] ?? ''} (${r['c']})', _m(r['t'])),
          ]
        ),
        (tr('certificates'), [for (final r in certs) (tr('cert_${r['k']}'), '${r['c']}')]),
        (
          tr('groom_due'),
          [
            for (final v in due)
              (
                '${v.name}  ${v.partyName ?? ''}${(v.partyPhone ?? '').isEmpty ? '' : ' (${v.partyPhone})'}',
                app.date(v.nextDate!)
              ),
          ]
        ),
      ];

    case 'boarding_report':
      // Stays that overlap the period, nights sold, kennel occupancy and revenue.
      final stays = await Db.stays(statuses: ['in', 'out'], from: from, to: to, limit: 5000);
      final kennels = await Db.kennels();
      var nights = 0;
      for (final st in stays) {
        // Only the nights inside the period count.
        final a0 = st.checkIn.isBefore(from) ? from : st.checkIn;
        final end = st.checkOut ?? (st.staying ? DateTime.now() : st.checkOutPlan);
        final b0 = end.isAfter(to) ? to : end;
        final n = DateTime(b0.year, b0.month, b0.day).difference(DateTime(a0.year, a0.month, a0.day)).inDays;
        nights += n < 1 ? 1 : n;
      }
      final days = to.difference(from).inDays.clamp(1, 3650);
      final capacity = kennels.length * days;
      final rev = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t FROM sales WHERE voided=0 AND stay_id IS NOT NULL AND date>=? AND date<?',
              a))
          .first;
      final byKennel = <String, int>{};
      for (final st in stays) {
        byKennel[st.kennelName ?? '-'] = (byKennel[st.kennelName ?? '-'] ?? 0) + 1;
      }
      final bySpecies = <String, int>{};
      for (final st in stays) {
        bySpecies[st.petSpecies ?? 'other'] = (bySpecies[st.petSpecies ?? 'other'] ?? 0) + 1;
      }
      return [
        (
          tr('boarding_report'),
          [
            (tr('stays'), '${stays.length}'),
            (tr('nights_sold'), '$nights'),
            (tr('kennels'), '${kennels.length}'),
            (tr('occupancy'), capacity == 0 ? '-' : '${(nights / capacity * 100).clamp(0, 100).toStringAsFixed(0)}%'),
            (tr('boarding_invoices'), '${rev['c'] ?? 0}  ·  ${_m(rev['t'])}'),
            (
              tr('avg_stay'),
              stays.isEmpty ? '-' : '${app.number((nights / stays.length * 10).roundToDouble() / 10)} ${tr('nights')}'
            ),
          ]
        ),
        (tr('by_kennel'), [for (final e in byKennel.entries) (e.key, '${e.value}')]),
        (tr('by_species'), [for (final e in bySpecies.entries) (speciesName(e.key), '${e.value}')]),
      ];

    case 'vaccinations_report':
      final given = await d.rawQuery(
          'SELECT name n, kind k, COUNT(*) c FROM vaccinations WHERE given>=? AND given<? GROUP BY name, kind ORDER BY c DESC',
          a);
      final due = await Db.vaccinesDue(by: DateTime.now().add(Duration(days: app.remindDays)));
      return [
        (tr('vaccinations_given'), [for (final r in given) ('${r['n']} · ${tr('vk_${r['k']}')}', '${r['c']}')]),
        (
          tr('vaccines_due'),
          [
            for (final x in due)
              (
                '${x.petName ?? ''} · ${x.name}  ${x.partyName ?? ''}${(x.partyPhone ?? '').isEmpty ? '' : ' (${x.partyPhone})'}',
                app.date(x.nextDue!)
              ),
          ]
        ),
      ];

    case 'animals_report':
      final sold = await d.rawQuery(
          "SELECT i.name n, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id "
          "WHERE s.voided=0 AND i.kind='animal' AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC",
          a);
      final inStock = await d.rawQuery(
          "SELECT name n, stock q, price p, species s FROM products WHERE active=1 AND kind='animal' AND stock>0 ORDER BY name");
      final count = sold.fold(0.0, (x, r) => x + _n(r['q']));
      final total = sold.fold(0.0, (x, r) => x + _n(r['t']));
      final cost = sold.fold(0.0, (x, r) => x + _n(r['c']));
      return [
        (
          tr('animals_report'),
          [
            (tr('animals_sold'), app.number(count)),
            (tr('revenue'), app.money(total)),
            (tr('gross_profit'), app.money(total - cost) + _pct(total - cost, total)),
          ]
        ),
        (tr('animals_sold'), [for (final r in sold) ('${r['n']} (${app.number(_n(r['q']))})', _m(r['t']))]),
        (
          tr('animals_in_stock'),
          [
            for (final r in inStock)
              ('${r['n']} (${speciesName(r['s'] as String?)})', '${app.number(_n(r['q']))} × ${_m(r['p'])}'),
          ]
        ),
      ];

    case 'bookings_report':
      final byStatus = await d.rawQuery(
          'SELECT kind k, status s, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY kind, status', a);
      final byStaff = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, SUM(CASE WHEN a.status='done' THEN 1 ELSE 0 END) ok "
          'FROM appointments a LEFT JOIN staff st ON st.id=a.staff_id WHERE a.start>=? AND a.start<? '
          'GROUP BY a.staff_id ORDER BY ok DESC',
          a);
      int count(String k, String st) =>
          byStatus.where((r) => r['k'] == k && r['s'] == st).fold(0, (x, r) => x + (r['c'] as int));
      return [
        for (final k in Appointment.kinds)
          (
            tr('ak_$k'),
            [
              for (final st in Appointment.statuses)
                if (count(k, st) > 0) (tr('st_$st'), '${count(k, st)}'),
            ]
          ),
        (
          tr('staff'),
          [
            for (final r in byStaff) ('${r['n']}', '${r['c']}  ·  ${tr('st_done')} ${r['ok']}'),
          ]
        ),
      ];

    case 'staff_report':
      // Per staff member: invoices made and what they brought in.
      final money = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, SUM(s.total-s.tax) r "
          'FROM sales s LEFT JOIN staff st ON st.id=s.staff_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.staff_id ORDER BY r DESC',
          a);
      final staff = await Db.staff();
      final com = await Db.commissions(from, to);
      return [
        (
          tr('advisor'),
          [
            for (final r in money) ('${r['n']} (${r['c']})', _m(r['r'])),
          ]
        ),
        if (com.any((c) => c.commission > 0))
          (
            tr('commissions'),
            [
              for (final c in com)
                if (c.commission > 0) (c.name, app.money(c.commission))
            ]
          ),
        (
          tr('staff'),
          [
            for (final st in staff)
              ('${st.name} · ${tr('role_${st.role}')}', st.salary > 0 ? app.money(st.salary) : ''),
            if (staff.any((x) => x.salary > 0)) (tr('salary'), app.money(staff.fold(0.0, (x, st) => x + st.salary))),
          ]
        ),
      ];

    case 'clients_report':
      final top = await d.rawQuery(
          'SELECT p.name n, p.code f, COUNT(s.id) c, SUM(s.total) t, p.balance b FROM sales s '
          'JOIN parties p ON p.id=s.party_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.party_id ORDER BY t DESC LIMIT 30',
          a);
      final all = (await d.rawQuery("SELECT COUNT(*) c FROM parties WHERE kind='C'")).first;
      final active = (await d.rawQuery(
              'SELECT COUNT(DISTINCT party_id) c FROM sales WHERE voided=0 AND party_id IS NOT NULL AND date>=? AND date<?',
              a))
          .first;
      final prepaid = (await d.rawQuery("SELECT SUM(-balance) t FROM parties WHERE kind='C' AND balance<0")).first;
      final topups = (await d.rawQuery(
              "SELECT SUM(CASE WHEN kind='topup' THEN amount ELSE 0 END) t, SUM(CASE WHEN kind='bonus' THEN amount ELSE 0 END) b "
              'FROM payments WHERE date>=? AND date<?',
              a))
          .first;
      return [
        (
          tr('clients'),
          [
            (tr('all_clients'), '${all['c'] ?? 0}'),
            (tr('active_clients'), '${active['c'] ?? 0}'),
            (tr('prepaid_total'), _m(prepaid['t'])),
            (tr('topups'), _m(topups['t'])),
            (tr('bonus_given'), _m(topups['b'])),
          ]
        ),
        (
          tr('top_clients'),
          [
            for (final r in top)
              (
                '${r['n']}${r['f'] == null ? '' : ' #${r['f']}'} (${r['c']})',
                '${_m(r['t'])}  ·  ${tr('balance')} ${_m(r['b'])}'
              ),
          ]
        ),
      ];

    case 'receivables':
    case 'payables':
      final rows = await d.rawQuery(
          'SELECT name, phone, kind, balance FROM parties WHERE kind IN (${kind == 'receivables' ? "'C'" : "'S'"}) '
          'AND balance>0.004 ORDER BY balance DESC');
      final total = rows.fold(0.0, (s, r) => s + _n(r['balance']));
      return [
        (
          tr(kind),
          [
            (tr(kind == 'receivables' ? 'clients' : 'suppliers'), '${rows.length}'),
            (tr('total'), app.money(total)),
          ]
        ),
        (
          tr('balance'),
          [
            for (final r in rows)
              (
                [
                  r['name'],
                  if ((r['phone'] as String? ?? '').isNotEmpty) r['phone'],
                ].join(' · '),
                _m(r['balance'])
              ),
          ]
        ),
      ];

    case 'inventory_report':
      final byCat = await d
          .rawQuery("SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(stock*cost) k, SUM(stock*price) v "
              'FROM products WHERE active=1 AND track_stock=1 AND stock>0 GROUP BY c ORDER BY k DESC');
      final low = await Db.products(lowOnly: true);
      final expiring = (await Db.products(supplies: true)).where((p) => p.expiresSoon(60)).toList()
        ..sort((x, y) => x.expiry!.compareTo(y.expiry!));
      final out = await d.rawQuery('SELECT COUNT(*) c FROM products WHERE active=1 AND track_stock=1 AND stock<=0');
      final cost = byCat.fold(0.0, (s, r) => s + _n(r['k']));
      final value = byCat.fold(0.0, (s, r) => s + _n(r['v']));
      return [
        (
          tr('inventory'),
          [
            (tr('stock_cost'), app.money(cost)),
            (tr('stock_value'), app.money(value)),
            (tr('expected_profit'), app.money(value - cost)),
            (tr('out_of_stock'), '${out.first['c'] ?? 0}'),
          ]
        ),
        (
          tr('stock_by_cat'),
          [
            for (final r in byCat) ('${r['c']} (${r['n']})', '${_m(r['k'])}  /  ${_m(r['v'])}'),
          ]
        ),
        (
          tr('low_stock'),
          [
            for (final p in low)
              (p.name, '${app.number(p.stock)}${p.unit == null || p.unit!.isEmpty ? '' : ' ${p.unit}'}'),
          ]
        ),
        (tr('expiring_soon'), [for (final p in expiring) ('${p.name} (${app.number(p.stock)})', app.date(p.expiry!))]),
      ];
  }
  return const [];
}
