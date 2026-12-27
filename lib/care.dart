import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A Saudi VAT registration number: 15 digits that start and end with 3.
bool validSaudiVat(String? v) => RegExp(r'^3\d{13}3$').hasMatch((v ?? '').trim());

/// An ISO 11784/11785 (FDX-B) microchip number: 15 digits. The first three
/// are a country code (ISO 3166 numeric, e.g. 682 for Saudi Arabia) or a
/// manufacturer code (900-998). Old 9 and 10 character chips (AVID, FECAVA)
/// are accepted too.
bool validMicrochip(String? v) {
  final t = Pet.chipKey(v ?? '');
  if (RegExp(r'^\d{15}$').hasMatch(t)) {
    final cc = int.parse(t.substring(0, 3));
    return cc > 0 && cc != 999;
  }
  return RegExp(r'^[0-9A-F]{9,10}$').hasMatch(t);
}

/// Where a 15-digit microchip was registered: 'country' (code 001-899) or
/// 'maker' (900-998), with its three-digit code.
(String, String)? chipOrigin(String? v) {
  final t = Pet.chipKey(v ?? '');
  if (!RegExp(r'^\d{15}$').hasMatch(t)) return null;
  final cc = int.parse(t.substring(0, 3));
  return (cc >= 900 ? 'maker' : 'country', t.substring(0, 3));
}

/// Age in whole years and the months after them, on [now] (today by default).
(int, int) ageOf(DateTime dob, [DateTime? now]) {
  final n = now ?? DateTime.now();
  var months = (n.year - dob.year) * 12 + n.month - dob.month;
  if (n.day < dob.day) months--;
  if (months < 0) months = 0;
  return (months ~/ 12, months % 12);
}

/// "4 years", or "1 year 3 months" and "7 months" for young pets.
String ageText(DateTime? dob, [DateTime? now, String? lang]) {
  if (dob == null) return '';
  String t(String k) => lang == null ? tr(k) : app.tIn(lang, k);
  final (y, m) = ageOf(dob, now);
  if (y >= 3) return '$y ${t('years')}';
  if (y == 0) return '$m ${t('months')}';
  return m == 0 ? '$y ${t('years')}' : '$y ${t('years')} $m ${t('months')}';
}

/// A cat's or a dog's age in "human years", for a friendly line on the
/// pet's file: 15 for the first year, 9 more for the second, then 4 (cats)
/// or 5 (dogs) a year. Null for other animals.
int? humanYears(Pet p, [DateTime? now]) {
  if (p.birthDate == null || (p.species != 'dog' && p.species != 'cat')) return null;
  final (y, m) = ageOf(p.birthDate!, now);
  final years = y + m / 12;
  if (years < 1) return (years * 15).round();
  if (years < 2) return (15 + (years - 1) * 9).round();
  return (24 + (years - 2) * (p.species == 'cat' ? 4 : 5)).round();
}

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the staff member's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// When a pet checked in at [from] is ready: the turnaround in Settings
/// (urgent or normal), rounded up to the next quarter hour.
DateTime promisedAt(DateTime from, {bool urgent = false, String kind = 'grooming'}) {
  final mins = kind == 'daycare' ? 8 * 60 : (urgent ? app.urgentMinutes : app.readyMinutes);
  final t = from.add(Duration(minutes: mins));
  final q = DateTime(t.year, t.month, t.day, t.hour, (t.minute ~/ 15) * 15);
  return q == t ? t : q.add(const Duration(minutes: 15));
}

/// The staff member who opens an order when nobody chooses: the main one.
Future<Staff?> defaultStaff() async {
  final list = await Db.staff();
  if (list.isEmpty) return null;
  return list.where((d) => d.id == app.mainStaffId).firstOrNull ?? list.first;
}

/// "Product", "Service", "Animal" or "Other" in the app's language.
String kindName(String? k) => k == null ? '' : tr('kind_$k');

/// "Dog", "Cat" ... in the app's language.
String speciesName(String? s, [String Function(String)? t]) => s == null ? '' : (t ?? tr)('sp_$s');

/// The picture of a species in assets/species.
String speciesAsset(String? s) => 'assets/species/${species.contains(s) ? s : 'other'}.png';

/// "Max (Golden Retriever)".
String petLabel(Pet p) => '${p.name} (${p.breedOr(tr)})';

/// A new service order line from the price list.
JobItem lineFrom(Product p, {double qty = 1, Staff? staff}) => JobItem(
      productId: p.id,
      name: p.name,
      kind: p.kind,
      qty: qty,
      price: p.price,
      cost: p.cost,
      note: !p.isService && (p.barcode ?? '').isNotEmpty ? p.barcode : null,
      staffId: p.isService ? staff?.id : null,
      staffName: p.isService ? staff?.name : null,
      commissionPct: p.isService ? staff?.commission ?? 0 : 0,
    );

String _store() => app.storeName.isEmpty ? tr('app') : app.storeName;

/// Fills a message template from Settings (or the built-in one) with
/// [fields]: each {key} is replaced by its value.
String fillTemplate(String key, Map<String, String> fields) {
  var text = app.get(key).isEmpty ? tr(key) : app.get(key);
  fields.forEach((k, v) => text = text.replaceAll('{$k}', v));
  return text.replaceAll('{store}', _store()).replaceAll(RegExp(r' {2,}'), ' ').trim();
}

/// A service order message from the shop's own wording in Settings or the
/// built-in one. Fields: {name} {pet} {job} {store} {total} {due}
/// {estimate} {bay} {date} {service}.
String jobMessage(Job j, {String key = 'ready_msg', double? due}) {
  final (_, total) = app.applyTax(j.approvedTotal);
  final (_, estimate) = app.applyTax(j.estimate);
  return fillTemplate(key, {
    'name': j.partyName ?? '',
    'job': j.ticket,
    'pet': j.petName ?? '',
    'service': tr('jk_${j.kind}'),
    'total': app.money(j.followUp ? 0 : total),
    'estimate': app.money(estimate),
    'due': app.money(due ?? (j.followUp ? 0 : total)),
    'bay': j.bay ?? '',
    'date': j.promisedAt == null ? '' : app.dateTime(j.promisedAt!),
  });
}

/// The estimate as plain text, line by line, for WhatsApp: the owner
/// answers with the lines they approve.
String estimateText(Job j) {
  final b = StringBuffer(jobMessage(j, key: 'estimate_msg'));
  b.writeln();
  for (var i = 0; i < j.items.length; i++) {
    final it = j.items[i];
    b.writeln('${i + 1}. ${it.name}: ${app.number(it.qty)} × ${app.money(it.price)} = ${app.money(it.total)}');
  }
  final (tax, total) = app.applyTax(j.estimate);
  if (tax > 0) b.writeln('${tr('tax')}: ${app.money(tax)}');
  b.writeln('${tr('total')}: ${app.money(total)}');
  return b.toString().trim();
}

/// The vet's prescription as plain text, for WhatsApp.
String prescriptionText(Job j) {
  final b = StringBuffer('${_store()} - ${tr('prescription')} #${j.ticket}\n${j.petName ?? ''}');
  for (var i = 0; i < j.meds.length; i++) {
    b.writeln();
    b.write('${i + 1}. ${j.meds[i].line(tr)}');
    if ((j.meds[i].note ?? '').isNotEmpty) b.write(' (${j.meds[i].note})');
  }
  return b.toString().trim();
}

/// The reminder for a grooming or visit that is due.
String petDueMessage(Pet p) => fillTemplate('groom_due_msg', {
      'name': p.partyName ?? '',
      'pet': p.name,
      'date': p.nextDate == null ? '' : app.date(p.nextDate!),
    });

/// The reminder for a vaccine or treatment that is due.
String vaccineDueMessage(Vaccination x) => fillTemplate('vaccine_due_msg', {
      'name': x.partyName ?? '',
      'pet': x.petName ?? '',
      'vaccine': x.name,
      'date': x.nextDue == null ? '' : app.date(x.nextDue!),
    });

/// A birthday greeting for a pet, with the age it turns.
String birthdayMessage(Pet p, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final b = p.birthDate;
  var age = b == null ? 0 : n.year - b.year;
  if (b != null && (b.month < n.month || (b.month == n.month && b.day < n.day))) age++;
  return fillTemplate('birthday_msg', {'name': p.partyName ?? '', 'pet': p.name, 'age': '$age'});
}

/// A message about a boarding stay: [key] is boarding_in_msg (checked in),
/// boarding_update_msg (a daily update) or boarding_out_msg (ready to go home).
String stayMessage(Stay s, {String key = 'boarding_in_msg', String update = ''}) => fillTemplate(key, {
      'name': s.partyName ?? '',
      'pet': s.petName ?? '',
      'kennel': s.kennelName ?? '',
      'from': app.date(s.checkIn),
      'to': app.date(s.checkOut ?? s.checkOutPlan),
      'nights': '${s.nights()}',
      'total': app.money(app.applyTax(s.total()).$2),
      'update': update,
    });
