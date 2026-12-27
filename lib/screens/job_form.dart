import 'package:flutter/material.dart';

import '../app_state.dart';
import '../care.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../widgets.dart';
import 'clients.dart';
import 'jobs.dart';
import 'pets.dart';
import 'staff.dart';

/// What owners usually ask for, by kind of order, offered as one-tap chips.
const commonComplaints = {
  'grooming': [
    'cc_full_groom',
    'cc_bath',
    'cc_haircut',
    'cc_nails',
    'cc_ears',
    'cc_teeth',
    'cc_deshed',
    'cc_flea_bath',
    'cc_dematt'
  ],
  'vet': [
    'cc_checkup',
    'cc_vaccine',
    'cc_not_eating',
    'cc_vomiting',
    'cc_diarrhea',
    'cc_limping',
    'cc_itching',
    'cc_eye',
    'cc_wound',
    'cc_chip'
  ],
  'daycare': ['cc_daycare_full', 'cc_daycare_half', 'cc_play', 'cc_walk'],
  'training': ['cc_obedience', 'cc_puppy', 'cc_behaviour', 'cc_leash'],
  'other': ['cc_taxi', 'cc_consult'],
};

/// Checking a pet in for grooming, a vet visit, daycare or training: the
/// owner, the pet and its weight, what they ask for, the health check, what
/// came with it, and when it will be ready. Also edits these details on an
/// open order.
class JobForm extends StatefulWidget {
  const JobForm({super.key, this.customer, this.pet, this.job, this.booking, this.kind});
  final Party? customer;
  final Pet? pet;

  /// An open order to edit.
  final Job? job;

  /// The booking the pet came in for: marked done and linked.
  final Appointment? booking;

  /// grooming, vet, daycare, training or other.
  final String? kind;

  @override
  State<JobForm> createState() => _JobFormState();
}

class _JobFormState extends State<JobForm> {
  late final Job j =
      widget.job ?? Job(date: DateTime.now(), kind: widget.kind ?? widget.booking?.jobKind ?? 'grooming');
  late final _weight = TextEditingController(text: numText(j.weight));
  late final _temp = TextEditingController(text: j.temp == null ? '' : app.number(j.temp!));
  late final _heart = TextEditingController(text: j.heart == null ? '' : '${j.heart}');
  late final _resp = TextEditingController(text: j.resp == null ? '' : '${j.resp}');
  late final _complaint = TextEditingController(text: j.complaint ?? widget.booking?.note ?? '');
  late final _body = TextEditingController(text: j.bodyNotes ?? '');
  late final _bay = TextEditingController(text: j.bay ?? '');
  late final _note = TextEditingController(text: j.note ?? '');
  late final Map<String, String> _insp = {...j.inspection};
  late String _kind = j.kind;
  Party? _customer;
  Pet? _pet;
  Staff? _advisor;
  Staff? _handler;
  late bool _urgent = j.urgent;
  late DateTime? _promised = j.promisedAt;
  int? _followUpOf;
  Job? _lastVet;
  List<Vaccination> _due = [];
  bool _saving = false;

  bool get _editing => j.id != null;

  @override
  void initState() {
    super.initState();
    _followUpOf = j.followUpOf;
    _start();
  }

  Future<void> _start() async {
    final b = widget.booking;
    final c = widget.customer ?? await Db.party(j.partyId ?? b?.partyId ?? -1);
    final v = widget.pet ?? await Db.pet(j.petId ?? b?.petId);
    final adv = j.staffId != null ? await Db.staffMember(j.staffId) : await defaultStaff();
    final h = await Db.staffMember(j.handlerId ?? b?.staffId);
    if (!mounted) return;
    setState(() {
      _customer = c ??
          (v?.partyId == null ? null : Party(id: v!.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone));
      _advisor = adv;
      _handler = h;
    });
    if (v != null) await _setPet(v);
  }

  Future<void> _setPet(Pet v) async {
    Job? lastVet;
    var due = <Vaccination>[];
    if (v.id != null) {
      final last = await Db.jobs(petId: v.id, kind: 'vet', statuses: ['delivered'], limit: 1);
      lastVet = last.firstOrNull;
      due = (await Db.vaccinesDue(by: DateTime.now().add(Duration(days: app.remindDays))))
          .where((x) => x.petId == v.id)
          .toList();
    }
    if (!mounted) return;
    setState(() {
      _pet = v;
      _lastVet = lastVet;
      _due = due;
      if (!_editing && (parseNum(_weight.text) ?? 0) == 0 && v.weight > 0) _weight.text = numText(v.weight);
    });
    if (_customer == null && v.partyId != null) {
      final c = await Db.party(v.partyId!);
      if (mounted) setState(() => _customer = c);
    }
  }

  Future<void> _pickCustomer() async {
    final p = await pickClient(context);
    if (p == null || p.id == null) return;
    setState(() => _customer = p);
    if (_pet == null || _pet!.partyId != p.id) {
      final pets = await Db.pets(partyId: p.id);
      if (pets.length == 1) {
        await _setPet(pets.first);
      } else if (mounted) {
        setState(() => _pet = null);
        await _pickPet();
      }
    }
  }

  Future<void> _pickPet() async {
    final v = await pickPet(context, owner: _customer);
    if (v == null) return;
    // A pet with no owner yet becomes this customer's.
    if (v.partyId == null && _customer?.id != null) {
      v
        ..partyId = _customer!.id
        ..partyName = _customer!.name;
      await Db.savePet(v);
    }
    await _setPet(v);
  }

  Future<void> _pickPromised() async {
    final cur = _promised ?? promisedAt(DateTime.now(), urgent: _urgent, kind: _kind);
    final d = await showDatePicker(
        context: context,
        initialDate: cur,
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 60)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() => _promised = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_customer?.id == null) {
      toast(context, tr('customer_required'));
      return;
    }
    if (_pet?.id == null) {
      toast(context, tr('pet_required'));
      return;
    }
    if (!_editing) {
      final open = await Db.jobs(petId: _pet!.id, statuses: Job.statuses.where((s) => s != 'delivered').toList());
      if (open.isNotEmpty && mounted) {
        final go = await confirm(context, tr('pet_has_open_job').replaceAll('{job}', open.first.ticket));
        if (!mounted) return;
        if (go) {
          await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobScreen(id: open.first.id!)));
        }
        return;
      }
    }
    setState(() => _saving = true);
    final vet = _kind == 'vet';
    j
      ..kind = _kind
      ..partyId = _customer!.id
      ..partyName = _customer!.name
      ..partyPhone = _customer!.phone
      ..petId = _pet!.id
      ..petName = _pet!.name
      ..petSpecies = _pet!.species
      ..petBreed = _pet!.breed
      ..petAllergies = _pet!.allergies
      ..weight = parseNum(_weight.text) ?? 0
      ..temp = vet ? parseNum(_temp.text) : null
      ..heart = vet ? parseNum(_heart.text)?.round() : null
      ..resp = vet ? parseNum(_resp.text)?.round() : null
      ..complaint = _complaint.text.trim()
      ..bodyNotes = _body.text.trim()
      ..inspection = _insp
      ..bay = _bay.text.trim()
      ..note = _note.text.trim()
      ..urgent = _urgent
      ..promisedAt = _promised ?? promisedAt(j.date, urgent: _urgent, kind: _kind)
      ..staffId = _advisor?.id
      ..staffName = _advisor?.name
      ..handlerId = _handler?.id
      ..handlerName = _handler?.name
      ..followUpOf = _followUpOf;
    try {
      await Db.saveJob(j);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    if (widget.booking?.id != null) {
      await Db.setAppointment(widget.booking!.id!, {'status': 'done', 'job_id': j.id, 'pet_id': j.petId});
      Db.appointmentsChanged.value++;
    }
    if (!mounted) return;
    if (_editing) {
      Navigator.pop(context, true);
      return;
    }
    if (app.printTags) {
      try {
        await printKeyTag(j, direct: true);
      } catch (e) {
        if (mounted) toast(context, '${tr('print_failed')}: $e');
      }
    }
    if (!mounted) return;
    await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!, justOpened: true)),
        result: true);
  }

  Widget _inspection() {
    final cs = Theme.of(context).colorScheme;
    const colors = {'ok': Color(0xFF2E7D32), 'soon': Color(0xFFEF6C00), 'now': Color(0xFFC62828)};
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.fact_check_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('inspection'), style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton(
              onPressed: () => setState(() {
                for (final p in inspectionPoints) {
                  _insp.putIfAbsent(p, () => 'ok');
                }
              }),
              child: Text(tr('all_ok')),
            ),
          ]),
          for (final p in inspectionPoints)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(tr('insp_$p'))),
                for (final st in inspectionStates)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      showCheckmark: false,
                      label: Text(tr('insp_$st'),
                          style: TextStyle(fontSize: 12, color: _insp[p] == st ? Colors.white : null)),
                      selectedColor: colors[st],
                      selected: _insp[p] == st,
                      onSelected: (on) => setState(() => on ? _insp[p] = st : _insp.remove(p)),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final promised = _promised ?? promisedAt(j.date, urgent: _urgent, kind: _kind);
    final recent = _lastVet != null &&
        _lastVet!.deliveredAt != null &&
        DateTime.now().difference(_lastVet!.deliveredAt!).inDays <= (app.recheckDays < 1 ? 14 : app.recheckDays);
    return Scaffold(
      appBar: BlueBar(
        title: Text(_editing ? '${tr('job_card')} #${j.ticket}' : tr('new_job')),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SegmentedButton<String>(
          segments: [
            for (final k in jobKinds)
              ButtonSegment(
                  value: k,
                  icon: Icon(jobKindIcons[k], size: 18),
                  label: Text(tr('jk_$k'), overflow: TextOverflow.ellipsis)),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() {
            _kind = v.first;
            if (!_editing) _promised = null;
          }),
        ),
        gap,
        Card(
          color: _customer == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
            title: Text(_customer?.name ?? tr('choose_client')),
            subtitle: Text(_customer == null ? tr('quick_customer') : clientLine(_customer!)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickCustomer,
          ),
        ),
        Card(
          color: _pet == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: PetAvatar(photo: _pet?.photo, species: _pet?.species, alert: _pet?.hasAllergies ?? false),
            title: Text(_pet?.name ?? tr('choose_pet')),
            subtitle: Text(_pet == null ? tr('choose_pet_hint') : petLine(_pet!, owner: false)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickPet,
          ),
        ),
        if (_pet?.hasAllergies ?? false) AllergyBanner(_pet!.allergies!),
        if ((_pet?.behavior ?? '').isNotEmpty)
          Card(
            color: Colors.orange.withValues(alpha: 0.10),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.psychology_alt_rounded, color: Colors.orange.shade800),
              title: Text(_pet!.behavior!),
              subtitle: Text(tr('behavior')),
            ),
          ),
        if (_due.isNotEmpty)
          Card(
            color: const Color(0xFF8E24AA).withValues(alpha: 0.08),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.vaccines_rounded, color: Color(0xFF8E24AA)),
              title: Text(tr('vaccines_due')),
              subtitle: Text(_due.map((x) => '${x.name} (${app.date(x.nextDue!)})').join('، ')),
            ),
          ),
        if (_kind == 'vet' && (recent || _followUpOf != null))
          Card(
            color: Colors.green.withValues(alpha: 0.08),
            child: SwitchListTile(
              secondary: const Icon(Icons.replay_rounded, color: Color(0xFF2E7D32)),
              title: Text(tr('follow_up')),
              subtitle: Text(_lastVet == null
                  ? ''
                  : '#${_lastVet!.ticket}  ·  ${app.date(_lastVet!.date)}  ·  ${_lastVet!.diagnosis ?? _lastVet!.complaint ?? ''}'),
              value: _followUpOf != null,
              onChanged: (on) => setState(() => _followUpOf = on ? (_lastVet?.id ?? 0) : null),
            ),
          ),
        gap,
        Row(children: [
          Expanded(child: NumField(controller: _weight, label: '${tr('weight')} (${tr('kg')})')),
          gap,
          Expanded(
            child: TextField(
              controller: _bay,
              decoration: InputDecoration(
                  labelText: tr('bay'),
                  hintText: tr('bay_hint'),
                  prefixIcon: const Icon(Icons.table_restaurant_rounded)),
            ),
          ),
        ]),
        if (_kind == 'vet') ...[
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _temp, label: '${tr('temp')} (°C)')),
            gap,
            Expanded(child: NumField(controller: _heart, label: tr('heart_rate'))),
            gap,
            Expanded(child: NumField(controller: _resp, label: tr('resp_rate'))),
          ]),
        ],
        gap,
        TextField(
          controller: _complaint,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(
              labelText: tr(_kind == 'vet' ? 'reason_visit' : 'complaint'), hintText: tr('complaint_hint')),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final c in commonComplaints[_kind] ?? const <String>[])
            ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text(tr(c), style: const TextStyle(fontSize: 12)),
              onPressed: () {
                final t = _complaint.text.trim();
                if (t.contains(tr(c))) return;
                _complaint.text = t.isEmpty ? tr(c) : '$t، ${tr(c)}';
              },
            ),
        ]),
        gap,
        _inspection(),
        gap,
        TextField(
          controller: _body,
          maxLines: 2,
          decoration: InputDecoration(
              labelText: tr('body_notes'),
              hintText: tr('body_notes_hint'),
              prefixIcon: const Icon(Icons.backpack_rounded)),
        ),
        gap,
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: Icon(Icons.bolt_rounded, color: _urgent ? Colors.orange.shade800 : null),
              title: Text(tr('urgent')),
              subtitle: Text(tr('urgent_hint')),
              value: _urgent,
              onChanged: (v) => setState(() {
                _urgent = v;
                if (!_editing) _promised = null;
              }),
            ),
            ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: Text(tr('promised_at')),
              subtitle: Text(app.dateTime(promised)),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: _pickPromised,
            ),
            if (app.multiStaff) ...[
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: Text(tr('advisor')),
                subtitle: Text(_advisor?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context);
                  if (s != null) setState(() => _advisor = s.id == null ? null : s);
                },
              ),
              ListTile(
                leading: Icon(jobKindIcons[_kind]),
                title: Text(tr(_kind == 'vet' ? 'vet' : 'handled_by')),
                subtitle: Text(_handler?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context, technicians: true);
                  if (s != null) setState(() => _handler = s.id == null ? null : s);
                },
              ),
            ],
          ]),
        ),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: Text(tr(_editing ? 'save' : 'check_in'), style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }
}
