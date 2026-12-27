import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../care.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../send.dart';
import '../widgets.dart';
import 'certificates.dart';
import 'clients.dart';
import 'invoice.dart';
import 'pets.dart';
import 'sell.dart';

const stayColors = {
  'booked': Color(0xFFEF6C00),
  'in': Color(0xFF2E7D32),
  'out': Color(0xFF607D8B),
  'cancelled': Color(0xFF9E9E9E),
};
const stayIcons = {
  'booked': Icons.event_rounded,
  'in': Icons.night_shelter_rounded,
  'out': Icons.home_rounded,
  'cancelled': Icons.cancel_rounded,
};
const logIcons = {
  'fed': Icons.set_meal_rounded,
  'walk': Icons.directions_walk_rounded,
  'meds': Icons.medication_rounded,
  'play': Icons.sports_baseball_rounded,
  'potty': Icons.grass_rounded,
  'groom': Icons.content_cut_rounded,
  'vet': Icons.medical_services_rounded,
  'note': Icons.sticky_note_2_rounded,
};
const kennelIcons = {
  'dog': Icons.house_rounded,
  'cat': Icons.cottage_rounded,
  'small': Icons.inventory_2_rounded,
  'bird': Icons.flutter_dash_rounded,
  'other': Icons.crop_square_rounded,
};

/// A small rounded label with a stay's status.
class StayPill extends StatelessWidget {
  const StayPill(this.status, {super.key, this.overdue = false});
  final String status;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final c = overdue ? const Color(0xFFC62828) : (stayColors[status] ?? Colors.grey);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(overdue ? Icons.alarm_rounded : stayIcons[status], size: 14, color: c),
        const SizedBox(width: 4),
        Text(overdue ? tr('stay_overdue') : tr('stay_$status'),
            style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// The pet hotel: who is staying now, who arrives, the kennels and who is
/// in each, and past stays.
class BoardingScreen extends StatefulWidget {
  const BoardingScreen({super.key, this.tab = 0});
  final int tab;

  @override
  State<BoardingScreen> createState() => _BoardingScreenState();
}

class _BoardingScreenState extends State<BoardingScreen> with SingleTickerProviderStateMixin {
  late final _tc = TabController(length: 4, vsync: this, initialIndex: widget.tab);
  final _q = TextEditingController();
  List<Stay>? _items;
  List<Kennel> _kennels = [];
  Map<int, Stay> _occ = {};

  @override
  void initState() {
    super.initState();
    _tc.addListener(() {
      if (!_tc.indexIsChanging) _load();
    });
    Db.staysChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.staysChanged.removeListener(_load);
    _tc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    final List<Stay> items;
    switch (_tc.index) {
      case 0:
        items = await Db.stays(statuses: ['in'], q: q);
      case 1:
        items = await Db.stays(statuses: ['booked'], q: q);
      case 3:
        items = await Db.stays(statuses: ['out', 'cancelled'], q: q, limit: 150);
      default:
        items = const [];
    }
    final kennels = await Db.kennels();
    final occ = await Db.occupancy();
    if (mounted) {
      setState(() {
        _items = items;
        _kennels = kennels;
        _occ = occ;
      });
    }
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Widget _list() {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return Empty(icon: Icons.night_shelter_rounded, message: tr('no_stays'));
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final s = items[i];
        final leavesToday = s.staying &&
            !DateTime(s.checkOutPlan.year, s.checkOutPlan.month, s.checkOutPlan.day)
                .isAfter(DateTime(now.year, now.month, now.day));
        return Card(
          child: ListTile(
            onTap: () => _go(StayScreen(id: s.id!)),
            leading: PetAvatar(photo: s.petPhoto, species: s.petSpecies, alert: (s.petAllergies ?? '').isNotEmpty),
            title: Text('${s.petName ?? '-'}  ·  ${s.kennelName ?? tr('no_kennel')}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                [
                  '${app.date(s.checkIn)} - ${app.date(s.checkOut ?? s.checkOutPlan)}  (${s.nights()} ${tr('nights')})',
                  if ((s.partyName ?? '').isNotEmpty) s.partyName!,
                  if ((s.medication ?? '').isNotEmpty) '${tr('medication')}: ${s.medication}',
                ].join('\n'),
                maxLines: 3),
            isThreeLine: true,
            trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  StayPill(s.status, overdue: s.overdue(now)),
                  if (leavesToday && !s.overdue(now))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(tr('leaves_today'),
                          style: TextStyle(fontSize: 11, color: cs.primary, fontWeight: FontWeight.bold)),
                    ),
                ]),
          ),
        );
      },
    );
  }

  Widget _grid() {
    if (_kennels.isEmpty) {
      return Empty(icon: Icons.house_rounded, message: tr('no_kennels'));
    }
    final width = MediaQuery.sizeOf(context).width;
    final cs = Theme.of(context).colorScheme;
    final free = _kennels.where((k) => !_occ.containsKey(k.id)).length;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 88), children: [
      Text(tr('kennels_free').replaceAll('{n}', '$free').replaceAll('{all}', '${_kennels.length}'),
          style: TextStyle(color: cs.outline)),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: width > 900 ? 6 : (width > 600 ? 4 : 3),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.78,
        children: [
          for (final k in _kennels)
            Builder(builder: (context) {
              final st = _occ[k.id];
              final c = st == null
                  ? const Color(0xFF2E7D32)
                  : (st.staying ? const Color(0xFF6D4C41) : const Color(0xFFEF6C00));
              return Card(
                color: c.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.withValues(alpha: 0.5))),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => st == null ? _go(StayForm(kennel: k)) : _go(StayScreen(id: st.id!)),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(k.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      if (st == null)
                        Icon(kennelIcons[k.kind], color: c, size: 34)
                      else
                        PetAvatar(photo: st.petPhoto, species: st.petSpecies, radius: 20),
                      const SizedBox(height: 6),
                      Text(st == null ? tr('free') : (st.petName ?? ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c, fontWeight: FontWeight.w600)),
                      Text(
                          st == null
                              ? '${tr('kk_${k.kind}')} ${k.size}'
                              : (st.staying
                                  ? '- ${app.date(st.checkOutPlan)}'
                                  : '${tr('stay_booked')} ${app.date(st.checkIn)}'),
                          maxLines: 1,
                          style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                ),
              );
            }),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('boarding')),
        actions: [
          IconButton(
            tooltip: tr('kennels'),
            icon: const Icon(Icons.house_siding_rounded),
            onPressed: () => _go(const KennelsScreen()),
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(text: tr('staying_now')),
            Tab(text: tr('arriving')),
            Tab(text: tr('kennels')),
            Tab(text: tr('history')),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _go(const StayForm()),
        icon: const Icon(Icons.add_home_rounded),
        label: Text(tr('new_stay')),
      ),
      body: Column(children: [
        if (_tc.index != 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _q,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_pet')),
              onChanged: (_) => _load(),
            ),
          ),
        Expanded(child: _tc.index == 2 ? _grid() : _list()),
      ]),
    );
  }
}

/// The kennels, suites, cages and aquariums the shop boards pets in.
class KennelsScreen extends StatefulWidget {
  const KennelsScreen({super.key});

  @override
  State<KennelsScreen> createState() => _KennelsScreenState();
}

class _KennelsScreenState extends State<KennelsScreen> {
  List<Kennel> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final k = await Db.kennels();
    if (mounted) setState(() => _items = k);
  }

  Future<void> _edit([Kennel? k]) async {
    final x = k ?? Kennel(name: '${tr('kennel')} ${_items.length + 1}', rate: _items.lastOrNull?.rate ?? 0);
    final name = TextEditingController(text: x.name);
    final rate = TextEditingController(text: numText(x.rate));
    final note = TextEditingController(text: x.note ?? '');
    var kind = x.kind;
    var size = x.size;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr(k == null ? 'add_kennel' : 'edit_kennel')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, autofocus: k == null, decoration: InputDecoration(labelText: tr('name'))),
              const SizedBox(height: 12),
              Wrap(spacing: 6, children: [
                for (final kk in Kennel.kinds)
                  ChoiceChip(label: Text(tr('kk_$kk')), selected: kind == kk, onSelected: (_) => setD(() => kind = kk)),
              ]),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [for (final s in Kennel.sizes) ButtonSegment(value: s, label: Text(s))],
                selected: {size},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setD(() => size = v.first),
              ),
              const SizedBox(height: 12),
              NumField(controller: rate, label: tr('night_rate')),
              const SizedBox(height: 12),
              TextField(controller: note, decoration: InputDecoration(labelText: tr('note'))),
            ]),
          ),
          actions: [
            if (k != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('save'))),
          ],
        ),
      ),
    );
    if (res == 'delete' && k?.id != null) {
      await Db.deleteKennel(k!.id!);
    } else if (res == 'ok' && name.text.trim().isNotEmpty) {
      x
        ..name = name.text.trim()
        ..kind = kind
        ..size = size
        ..rate = parseNum(rate.text) ?? 0
        ..note = note.text;
      await Db.saveKennel(x);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(title: Text(tr('kennels'))),
      floatingActionButton: FloatingActionButton(onPressed: _edit, child: const Icon(Icons.add_rounded)),
      body: _items.isEmpty
          ? Empty(icon: Icons.house_rounded, message: tr('no_kennels'))
          : ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 88), children: [
              for (final k in _items)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Icon(kennelIcons[k.kind])),
                    title: Text(k.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        ['${tr('kk_${k.kind}')} · ${k.size}', if ((k.note ?? '').isNotEmpty) k.note!].join('  ·  ')),
                    trailing: Text('${app.money(k.rate)} / ${tr('night')}'),
                    onTap: () => _edit(k),
                  ),
                ),
            ]),
    );
  }
}

/// Chooses a kennel free for [from]..[to].
Future<Kennel?> pickKennel(BuildContext context,
    {required DateTime from, required DateTime to, int? exceptStay, String? species}) async {
  final all = await Db.kennels();
  final busy = <int, Stay>{};
  for (final k in all) {
    final clash = await Db.kennelClash(Stay(id: exceptStay, kennelId: k.id, checkIn: from, checkOutPlan: to));
    if (clash != null) busy[k.id!] = clash;
  }
  if (!context.mounted) return null;
  // Kennels for the pet's kind first.
  final kind = species == 'dog' || species == 'cat' || species == 'bird' ? species : (species == null ? null : 'small');
  all.sort((a, b) => (a.kind == kind ? 0 : 1).compareTo(b.kind == kind ? 0 : 1));
  return showModalBottomSheet<Kennel>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.75,
      child: all.isEmpty
          ? Empty(icon: Icons.house_rounded, message: tr('no_kennels'))
          : ListView(children: [
              for (final k in all)
                ListTile(
                  enabled: !busy.containsKey(k.id),
                  leading: Icon(kennelIcons[k.kind], color: busy.containsKey(k.id) ? null : const Color(0xFF2E7D32)),
                  title: Text(k.name),
                  subtitle: Text(busy.containsKey(k.id)
                      ? '${tr('taken_by')} ${busy[k.id]!.petName ?? ''} (${app.date(busy[k.id]!.checkIn)} - ${app.date(busy[k.id]!.checkOutPlan)})'
                      : '${tr('kk_${k.kind}')} · ${k.size}'),
                  trailing: Text(app.money(k.rate)),
                  onTap: () => Navigator.pop(ctx, k),
                ),
            ]),
    ),
  );
}

DateTime _atTime(DateTime d, String hhmm) {
  final p = hhmm.split(':');
  return DateTime(d.year, d.month, d.day, int.tryParse(p.first) ?? 12, p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

/// Books a stay or checks a pet in: the pet, the kennel, the dates, the
/// rate, feeding and medicines, belongings and an emergency contact.
class StayForm extends StatefulWidget {
  const StayForm({super.key, this.stay, this.customer, this.pet, this.kennel});
  final Stay? stay;
  final Party? customer;
  final Pet? pet;
  final Kennel? kennel;

  @override
  State<StayForm> createState() => _StayFormState();
}

class _StayFormState extends State<StayForm> {
  late final Stay s = widget.stay ??
      Stay(
        checkIn: DateTime.now(),
        checkOutPlan: _atTime(DateTime.now().add(const Duration(days: 3)), app.checkoutTime),
        kennelId: widget.kennel?.id,
        kennelName: widget.kennel?.name,
        rate: widget.kennel?.rate ?? 0,
      );
  late final _rate = TextEditingController(text: numText(s.rate));
  late final _feeding = TextEditingController(text: s.feeding ?? widget.pet?.diet ?? '');
  late final _meds = TextEditingController(text: s.medication ?? '');
  late final _belongings = TextEditingController(text: s.belongings ?? '');
  late final _eName = TextEditingController(text: s.emergencyName ?? '');
  late final _ePhone = TextEditingController(text: s.emergencyPhone ?? '');
  late final _note = TextEditingController(text: s.note ?? '');
  Party? _customer;
  Pet? _pet;
  Kennel? _kennel;
  late DateTime _in = s.checkIn;
  late DateTime _out = s.checkOutPlan;
  late bool _vaccOk = s.vaccinesOk;
  List<Vaccination> _due = [];
  bool _saving = false;

  bool get _editing => s.id != null;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final c = widget.customer ?? await Db.party(s.partyId ?? widget.pet?.partyId ?? -1);
    final v = widget.pet ?? await Db.pet(s.petId);
    final kennels = await Db.kennels(all: true);
    if (!mounted) return;
    setState(() {
      _customer = c;
      _kennel = widget.kennel ?? kennels.where((k) => k.id == s.kennelId).firstOrNull;
    });
    if (v != null) await _setPet(v);
  }

  Future<void> _setPet(Pet v) async {
    final due = v.id == null ? <Vaccination>[] : await Db.vaccinesDue(by: _out);
    final c = _customer ?? (v.partyId == null ? null : await Db.party(v.partyId!));
    if (!mounted) return;
    setState(() {
      _pet = v;
      _customer = c;
      _due = due.where((x) => x.petId == v.id).toList();
      if (!_editing) _vaccOk = _due.isEmpty;
      if (_feeding.text.isEmpty) _feeding.text = v.diet ?? '';
    });
  }

  Future<void> _pickKennel() async {
    final k = await pickKennel(context, from: _in, to: _out, exceptStay: s.id, species: _pet?.species);
    if (k == null) return;
    setState(() {
      _kennel = k;
      _rate.text = numText(k.rate);
    });
  }

  Future<void> _save({required bool checkIn}) async {
    if (_saving) return;
    if (_pet?.id == null) {
      toast(context, tr('pet_required'));
      return;
    }
    if (!_out.isAfter(_in)) {
      toast(context, tr('dates_wrong'));
      return;
    }
    if (checkIn && app.vaccinesRequired && !_vaccOk) {
      final go = await confirm(context, tr('vaccines_not_ok'));
      if (!go) return;
    }
    s
      ..partyId = _customer?.id ?? _pet!.partyId
      ..petId = _pet!.id
      ..petName = _pet!.name
      ..kennelId = _kennel?.id
      ..kennelName = _kennel?.name
      ..checkIn = checkIn && !_editing ? DateTime.now() : _in
      ..checkOutPlan = _out
      ..rate = parseNum(_rate.text) ?? 0
      ..feeding = _feeding.text
      ..medication = _meds.text
      ..belongings = _belongings.text
      ..emergencyName = _eName.text
      ..emergencyPhone = _ePhone.text
      ..vaccinesOk = _vaccOk
      ..note = _note.text;
    if (checkIn) s.status = 'in';
    final clash = await Db.kennelClash(s);
    if (clash != null && mounted) {
      final go = await confirm(context, tr('kennel_taken').replaceAll('{pet}', clash.petName ?? ''));
      if (!go) return;
    }
    setState(() => _saving = true);
    await Db.saveStay(s);
    if (!mounted) return;
    if (_editing) {
      Navigator.pop(context, true);
      return;
    }
    await Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => StayScreen(id: s.id!, justCheckedIn: checkIn)));
  }

  Future<void> _pickDate(bool start) async {
    final cur = start ? _in : _out;
    final d = await showDatePicker(
      context: context,
      initialDate: cur,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    final at = DateTime(d.year, d.month, d.day, t?.hour ?? cur.hour, t?.minute ?? cur.minute);
    setState(() {
      if (start) {
        _in = at;
        if (!_out.isAfter(_in)) _out = _atTime(_in.add(const Duration(days: 1)), app.checkoutTime);
      } else {
        _out = at;
      }
    });
    if (_pet != null) _setPet(_pet!);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final preview = Stay(checkIn: _in, checkOutPlan: _out, rate: parseNum(_rate.text) ?? 0);
    return Scaffold(
      appBar: BlueBar(title: Text(_editing ? tr('edit_stay') : tr('new_stay'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          color: _pet == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: PetAvatar(photo: _pet?.photo, species: _pet?.species, alert: _pet?.hasAllergies ?? false),
            title: Text(_pet?.name ?? tr('choose_pet')),
            subtitle: Text(_pet == null ? tr('choose_pet_hint') : petLine(_pet!)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _editing
                ? null
                : () async {
                    final v = await pickPet(context, owner: _customer);
                    if (v != null) await _setPet(v);
                  },
          ),
        ),
        if (_pet?.hasAllergies ?? false) AllergyBanner(_pet!.allergies!),
        if (_customer != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(_customer!.name),
              subtitle: Text(_customer!.phone ?? ''),
              onTap: _editing
                  ? null
                  : () async {
                      final p = await pickClient(context);
                      if (p?.id != null) setState(() => _customer = p);
                    },
            ),
          ),
        Card(
          color: _vaccOk ? null : Colors.orange.withValues(alpha: 0.10),
          child: SwitchListTile(
            secondary: Icon(Icons.vaccines_rounded, color: _vaccOk ? const Color(0xFF2E7D32) : Colors.orange.shade800),
            title: Text(tr('vaccines_checked')),
            subtitle: Text(_due.isEmpty
                ? tr('vaccines_up_to_date')
                : '${tr('vaccines_due_during')}: ${_due.map((x) => '${x.name} (${app.date(x.nextDue!)})').join('، ')}'),
            value: _vaccOk,
            onChanged: (v) => setState(() => _vaccOk = v),
          ),
        ),
        gap,
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.login_rounded),
              label: Text('${tr('check_in')}\n${app.dateTime(_in)}', textAlign: TextAlign.center),
              onPressed: () => _pickDate(true),
            ),
          ),
          gap,
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout_rounded),
              label: Text('${tr('check_out')}\n${app.dateTime(_out)}', textAlign: TextAlign.center),
              onPressed: () => _pickDate(false),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            '${preview.nights()} ${tr('nights')}  ·  ${app.money(app.applyTax(preview.total()).$2)}',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, color: cs.primary),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(kennelIcons[_kennel?.kind] ?? Icons.house_rounded),
            title: Text(_kennel?.name ?? tr('choose_kennel')),
            subtitle:
                Text(_kennel == null ? tr('choose_kennel_hint') : '${tr('kk_${_kennel!.kind}')} · ${_kennel!.size}'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickKennel,
          ),
        ),
        gap,
        NumField(controller: _rate, label: tr('night_rate'), onChanged: (_) => setState(() {})),
        gap,
        TextField(
          controller: _feeding,
          maxLines: 2,
          decoration: InputDecoration(
              labelText: tr('feeding'), hintText: tr('feeding_hint'), prefixIcon: const Icon(Icons.set_meal_rounded)),
        ),
        gap,
        TextField(
          controller: _meds,
          maxLines: 2,
          decoration: InputDecoration(labelText: tr('medication'), prefixIcon: const Icon(Icons.medication_rounded)),
        ),
        gap,
        TextField(
          controller: _belongings,
          decoration: InputDecoration(
              labelText: tr('belongings'),
              hintText: tr('belongings_hint'),
              prefixIcon: const Icon(Icons.backpack_rounded)),
        ),
        gap,
        Row(children: [
          Expanded(
              child: TextField(controller: _eName, decoration: InputDecoration(labelText: tr('emergency_contact')))),
          gap,
          Expanded(
            child: TextField(
                controller: _ePhone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: tr('phone'))),
          ),
        ]),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 16),
        if (_editing)
          FilledButton.icon(
            onPressed: _saving ? null : () => _save(checkIn: false),
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save')),
          )
        else
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saving ? null : () => _save(checkIn: false),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
                icon: const Icon(Icons.event_rounded),
                label: Text(tr('book_stay')),
              ),
            ),
            gap,
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : () => _save(checkIn: true),
                style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                icon: const Icon(Icons.login_rounded),
                label: Text(tr('check_in_now')),
              ),
            ),
          ]),
      ]),
    );
  }
}

/// One stay: the pet and its care sheet, the daily log, updates to the
/// owner, and the check-out with its invoice.
class StayScreen extends StatefulWidget {
  const StayScreen({super.key, required this.id, this.justCheckedIn = false});
  final int id;
  final bool justCheckedIn;

  @override
  State<StayScreen> createState() => _StayScreenState();
}

class _StayScreenState extends State<StayScreen> {
  Stay? _s;
  Pet? _pet;
  Party? _customer;
  Sale? _sale;
  List<StayLog> _logs = [];

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.justCheckedIn && mounted && (_s?.partyPhone ?? '').isNotEmpty) _notify('boarding_in_msg');
    });
  }

  Future<void> _load() async {
    final s = await Db.stay(widget.id);
    if (s == null) return;
    final pet = await Db.pet(s.petId);
    final c = s.partyId == null ? null : await Db.party(s.partyId!);
    final sale = s.saleId == null ? null : await Db.sale(s.saleId!);
    final logs = await Db.stayLogs(s.id!);
    if (mounted) {
      setState(() {
        _s = s;
        _pet = pet;
        _customer = c;
        _sale = sale;
        _logs = logs;
      });
    }
  }

  Stay get s => _s!;

  Future<void> _notify(String key) async {
    final today = _logs.where((l) {
      final n = DateTime.now();
      return l.at.year == n.year && l.at.month == n.month && l.at.day == n.day;
    }).toList();
    final update = [
      for (final l in today.reversed)
        '• ${timeOf(l.at)} ${tr('log_${l.kind}')}${(l.note ?? '').isEmpty ? '' : ': ${l.note}'}'
    ].join('\n');
    await sendTo(context,
        phone: s.partyPhone ?? '',
        email: _customer?.email,
        text: stayMessage(s, key: key, update: update),
        topic: 'boarding',
        partyId: s.partyId,
        petId: s.petId);
  }

  Future<void> _log(String kind) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(children: [Icon(logIcons[kind]), const SizedBox(width: 8), Text(tr('log_$kind'))]),
        content: TextField(
          controller: note,
          autofocus: true,
          decoration: InputDecoration(labelText: tr('note'), hintText: tr('log_hint_$kind')),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
        ],
      ),
    );
    if (ok != true) return;
    await Db.addStayLog(StayLog(stayId: s.id!, at: DateTime.now(), kind: kind, note: note.text));
    _load();
  }

  Future<void> _checkIn() async {
    if (app.vaccinesRequired && !s.vaccinesOk && !await confirm(context, tr('vaccines_not_ok'))) return;
    await Db.setStay(s.id!, {'status': 'in', 'check_in': DateTime.now().toIso8601String()});
    await _load();
    if (mounted && (s.partyPhone ?? '').isNotEmpty) _notify('boarding_in_msg');
  }

  Future<void> _extend() async {
    final d = await showDatePicker(
      context: context,
      initialDate: s.checkOutPlan,
      firstDate: s.checkIn,
      lastDate: s.checkIn.add(const Duration(days: 365)),
    );
    if (d == null) return;
    final to = _atTime(d, app.checkoutTime);
    final clash = await Db.kennelClash(Stay(id: s.id, kennelId: s.kennelId, checkIn: s.checkIn, checkOutPlan: to));
    if (clash != null &&
        mounted &&
        !await confirm(context, tr('kennel_taken').replaceAll('{pet}', clash.petName ?? ''))) {
      return;
    }
    await Db.setStay(s.id!, {'check_out_plan': to.toIso8601String()});
    _load();
  }

  Future<void> _move() async {
    final k = await pickKennel(context, from: s.checkIn, to: s.checkOutPlan, exceptStay: s.id, species: s.petSpecies);
    if (k == null) return;
    await Db.setStay(s.id!, {'kennel_id': k.id});
    _load();
  }

  /// Takes money in advance: it goes on the customer's account as prepaid
  /// credit and is spent on the stay's invoice.
  Future<void> _deposit() async {
    if (s.partyId == null) {
      toast(context, tr('customer_required'));
      return;
    }
    final c = TextEditingController(text: numText(r2(app.applyTax(s.total()).$2 / 2)));
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('take_deposit')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('deposit_hint')),
          const SizedBox(height: 12),
          NumField(controller: c, label: tr('amount'), autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
        ],
      ),
    );
    if (amount == null || amount <= 0) return;
    await Db.topUp(s.partyId!, amount, 0);
    await Db.setStay(s.id!, {'deposit': r2(s.deposit + amount)});
    _load();
  }

  Future<void> _checkOut() async {
    if (_sale == null) {
      final cart = Cart()
        ..setCustomer(_customer)
        ..fromStay(s, at: DateTime.now())
        ..staff = await defaultStaff();
      if (!mounted) return;
      final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
      if (done != true) return;
    }
    await Db.setStay(s.id!, {'status': 'out', 'check_out': DateTime.now().toIso8601String()});
    await _load();
    if (!mounted) return;
    toast(context, tr('checked_out'));
  }

  Future<void> _cancel() async {
    if (!await confirm(context, tr('cancel_stay_confirm'))) return;
    await Db.setStay(s.id!, {'status': 'cancelled'});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final st = _s;
    final cs = Theme.of(context).colorScheme;
    if (st == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final now = DateTime.now();
    final nightsNow = st.staying ? st.nights(now) : st.nights();
    return Scaffold(
      appBar: BlueBar(
        title: Text('${st.petName ?? ''} · ${tr('boarding')}'),
        actions: [
          IconButton(
            tooltip: tr('print_care_card'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () async {
              try {
                await printStayCard(st, _pet);
              } catch (e) {
                if (context.mounted) toast(context, '${tr('print_failed')}: $e');
              }
            },
          ),
          if (st.open)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => StayForm(stay: st)));
                    _load();
                  case 'move':
                    _move();
                  case 'cancel':
                    _cancel();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
                PopupMenuItem(value: 'move', child: Text(tr('move_kennel'))),
                if (st.status == 'booked') PopupMenuItem(value: 'cancel', child: Text(tr('cancel_stay'))),
              ],
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PetAvatar(photo: st.petPhoto, species: st.petSpecies, radius: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(st.petName ?? '',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    Text('${st.kennelName ?? tr('no_kennel')}  ·  ${app.money(st.rate)} / ${tr('night')}'),
                  ]),
                ),
                StayPill(st.status, overdue: st.overdue(now)),
              ]),
              if ((st.petAllergies ?? '').isNotEmpty) AllergyBanner(st.petAllergies!),
              const SizedBox(height: 8),
              KV(tr('check_in'), app.dateTime(st.checkIn)),
              KV(st.checkOut == null ? tr('check_out_plan') : tr('check_out'),
                  app.dateTime(st.checkOut ?? st.checkOutPlan),
                  color: st.overdue(now) ? cs.error : null),
              KV(tr('nights'), '$nightsNow'),
              KV(tr('total'), app.money(app.applyTax(st.total(st.staying ? now : null)).$2), bold: true),
              if (st.deposit > 0) KV(tr('deposit'), app.money(st.deposit)),
              if ((st.feeding ?? '').isNotEmpty) KV(tr('feeding'), st.feeding!),
              if ((st.medication ?? '').isNotEmpty)
                KV(tr('medication'), st.medication!, color: const Color(0xFF8E24AA)),
              if ((st.belongings ?? '').isNotEmpty) KV(tr('belongings'), st.belongings!),
              if ((st.emergencyName ?? '').isNotEmpty || (st.emergencyPhone ?? '').isNotEmpty)
                KV(tr('emergency_contact'), '${st.emergencyName ?? ''} ${st.emergencyPhone ?? ''}'),
              KV(tr('vaccines_checked'), st.vaccinesOk ? tr('yes') : tr('no'),
                  color: st.vaccinesOk ? null : Colors.orange.shade800),
              if ((st.note ?? '').isNotEmpty) KV(tr('note'), st.note!),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_rounded),
            title: Text(st.partyName ?? tr('no_owner')),
            subtitle: Text(st.partyPhone ?? ''),
            trailing: (st.partyPhone ?? '').isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.call_rounded),
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: st.partyPhone)),
                    ),
                    IconButton(
                      tooltip: tr('send_update'),
                      icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                      onPressed: () => _notify(st.status == 'in' ? 'boarding_update_msg' : 'boarding_in_msg'),
                    ),
                  ]),
            onTap: st.partyId == null
                ? null
                : () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: st.partyId!)));
                    _load();
                  },
          ),
        ),
        if (_pet != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.pets_rounded),
              title: Text(tr('pet_file')),
              subtitle: Text(petLine(_pet!, owner: false)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: _pet!.id!)));
                _load();
              },
            ),
          ),
        const SizedBox(height: 8),
        if (st.status == 'booked')
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _deposit, icon: const Icon(Icons.savings_rounded), label: Text(tr('take_deposit'))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                  onPressed: _checkIn, icon: const Icon(Icons.login_rounded), label: Text(tr('check_in_now'))),
            ),
          ]),
        if (st.staying) ...[
          Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
            for (final k in StayLog.kinds)
              ActionChip(avatar: Icon(logIcons[k], size: 18), label: Text(tr('log_$k')), onPressed: () => _log(k)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _extend, icon: const Icon(Icons.date_range_rounded), label: Text(tr('extend_stay'))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                  onPressed: _checkOut, icon: const Icon(Icons.logout_rounded), label: Text(tr('check_out'))),
            ),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _notify('boarding_out_msg'),
            icon: const Icon(Icons.campaign_rounded),
            label: Text(tr('tell_ready_to_go')),
          ),
        ],
        if (_sale != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text('${tr('invoice')} #${_sale!.ticket}'),
              subtitle: Text(_sale!.due > 0.004 ? '${tr('due')}: ${app.money(_sale!.due)}' : tr('paid_in_full')),
              trailing: Text(app.money(_sale!.total)),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: _sale!.id!)));
                _load();
              },
            ),
          ),
        if (st.status == 'out' && _pet != null)
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CertificateForm(pet: _pet!, owner: _customer, kind: 'boarding', stay: st)));
              _load();
            },
            icon: const Icon(Icons.workspace_premium_rounded),
            label: Text(tr('boarding_certificate')),
          ),
        SectionTitle(tr('daily_log')),
        if (_logs.isEmpty) Empty(icon: Icons.event_note_rounded, message: tr('no_log')),
        for (final l in _logs)
          Card(
            child: ListTile(
              dense: true,
              leading: Icon(logIcons[l.kind], color: cs.primary),
              title: Text(tr('log_${l.kind}')),
              subtitle: Text([
                app.dateTime(l.at),
                if ((l.note ?? '').isNotEmpty) l.note!,
                if (l.staffName != null) l.staffName!
              ].join('  ·  ')),
              onLongPress: () async {
                if (await confirm(context, tr('confirm_delete'))) {
                  await Db.deleteStayLog(l.id!);
                  _load();
                }
              },
            ),
          ),
      ]),
    );
  }
}

String timeOf(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
