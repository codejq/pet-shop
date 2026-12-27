import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../receipt.dart';
import '../care.dart';
import '../send.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'certificates.dart';
import 'clients.dart';
import 'invoice.dart';
import 'job_form.dart';
import 'products.dart';
import 'scanner.dart';
import 'sell.dart';
import 'staff.dart';
import 'pets.dart';

/// Finds a service order by scanning its tag, or typing its number or the
/// pet's microchip, and opens it.
Future<void> findJob(BuildContext context) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('find_job')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('job_or_chip'),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: hasCameraScan
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final v = await scanBarcode(ctx);
                    if (v != null && ctx.mounted) Navigator.pop(ctx, v);
                  },
                )
              : null,
        ),
        // A USB scanner types the code and presses Enter.
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ok'))),
      ],
    ),
  );
  if (code == null || code.trim().isEmpty || !context.mounted) return;
  final j = await Db.jobByCode(code);
  if (!context.mounted) return;
  if (j != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
    return;
  }
  // A known pet with no open order: open the pet.
  final v = await Db.petByCode(code);
  if (!context.mounted) return;
  if (v != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: v.id!)));
  } else {
    toast(context, tr('job_not_found'));
  }
}

/// The board: pets in the shop on service orders, ready for pick-up, and collected.
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key, this.tab = 0, this.kind});
  final int tab;

  /// Shows one kind of order only (grooming, vet ...).
  final String? kind;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> with SingleTickerProviderStateMixin {
  static const _tabs = [
    ['received', 'diagnosis', 'approval', 'repair', 'parts'],
    ['ready'],
    ['delivered'],
  ];
  late final _tc = TabController(length: _tabs.length, vsync: this, initialIndex: widget.tab);
  final _q = TextEditingController();
  List<Job>? _items;
  BoardCounts? _b;
  String? _status;
  late String? _kind = widget.kind;

  @override
  void initState() {
    super.initState();
    _tc.addListener(() {
      if (!_tc.indexIsChanging) {
        _status = null;
        _load();
      }
    });
    Db.jobsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.jobsChanged.removeListener(_load);
    _tc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.jobs(
        statuses: _status == null ? _tabs[_tc.index] : [_status!],
        q: _q.text.trim(),
        kind: _kind,
        limit: _tc.index == 2 ? 100 : 500);
    final b = await Db.board();
    if (mounted) {
      setState(() {
        _items = items;
        _b = b;
      });
    }
  }

  Future<void> _open(Job j) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
    _load();
  }

  String _tabLabel(int i) {
    final b = _b;
    final n = b == null ? null : [b.inShop - b.ready, b.ready, null][i];
    final label = tr(['in_workshop', 'ready_cars', 'js_delivered'][i]);
    return n == null ? label : '$label ($n)';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return Scaffold(
      appBar: BlueBar(
        title: Text(_kind == null ? tr('jobs') : tr('jk_$_kind')),
        actions: [
          IconButton(
            tooltip: tr('find_job'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () async {
              await findJob(context);
              _load();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [for (var i = 0; i < _tabs.length; i++) Tab(text: _tabLabel(i))],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_job'),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => JobForm(kind: _kind)));
          _load();
        },
        child: Icon(jobKindIcons[_kind ?? 'grooming']),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_job')),
            onChanged: (_) => _load(),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final k in [null, ...jobKinds])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  avatar: k == null ? null : Icon(jobKindIcons[k], size: 16, color: jobKindColors[k]),
                  label: Text(k == null ? tr('all_services') : tr('jk_$k')),
                  selected: _kind == k,
                  onSelected: (_) {
                    setState(() => _kind = k);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        if (_tc.index == 0)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              for (final s in [null, ..._tabs[0]])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    avatar: s == null ? null : Icon(statusIcons[s], size: 16, color: statusColors[s]),
                    label: Text(s == null ? tr('all') : tr('js_$s')),
                    selected: _status == s,
                    onSelected: (_) {
                      setState(() => _status = s);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.pets_rounded, message: tr('no_jobs'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final j = items[i];
                          final late = j.isLate(now);
                          final waiting = j.readyAt == null ? 0 : now.difference(j.readyAt!).inDays;
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(22),
                              onTap: () => _open(j),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                                child: Row(children: [
                                  Column(children: [
                                    PetAvatar(species: j.petSpecies, alert: (j.petAllergies ?? '').isNotEmpty),
                                    const SizedBox(height: 6),
                                    Text('#${j.ticket}',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold, color: late ? cs.error : cs.outline)),
                                  ]),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(children: [
                                        Flexible(
                                          child: Text(
                                              [j.petName ?? '', j.partyName ?? '']
                                                  .where((x) => x.isNotEmpty)
                                                  .join('  ·  '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.w600)),
                                        ),
                                        if (j.urgent) ...[
                                          const SizedBox(width: 6),
                                          Icon(Icons.bolt_rounded, size: 18, color: Colors.orange.shade800),
                                        ],
                                        const SizedBox(width: 6),
                                        Icon(jobKindIcons[j.kind], size: 16, color: jobKindColors[j.kind]),
                                        if (j.followUp) ...[
                                          const SizedBox(width: 4),
                                          const Icon(Icons.replay_rounded, size: 16, color: Color(0xFF2E7D32)),
                                        ],
                                      ]),
                                      if ((j.complaint ?? '').isNotEmpty)
                                        Text(j.complaint!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 12)),
                                      Text(
                                        [
                                          if (j.promisedAt != null && j.inWork)
                                            '${tr('promised_at')}: ${app.dateTime(j.promisedAt!)}',
                                          if (j.deliveredAt != null) app.dateTime(j.deliveredAt!),
                                          if ((j.bay ?? '').isNotEmpty) j.bay!,
                                          if (j.handlerName != null && app.multiStaff) j.handlerName!,
                                          if (j.status == 'ready' && waiting > 0)
                                            tr('waiting_days').replaceAll('{n}', '$waiting'),
                                        ].join('  ·  '),
                                        style: TextStyle(fontSize: 12, color: cs.outline),
                                      ),
                                      const SizedBox(height: 4),
                                      StatusPill(j.status, late: late),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

/// One service order: the pet's progress through the shop, the estimate
/// and the work, the vet's findings and prescription, and the invoice.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.id, this.justOpened = false});
  final int id;
  final bool justOpened;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  Job? _j;
  Party? _customer;
  Sale? _sale;
  List<Appointment> _trips = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Db.job(widget.id);
    final c = j?.partyId == null ? null : await Db.party(j!.partyId!);
    final s = j?.saleId == null ? null : await Db.sale(j!.saleId!);
    final trips = await Db.jobAppointments(widget.id);
    if (mounted) {
      setState(() {
        _j = j;
        _customer = c;
        _sale = s;
        _trips = trips;
      });
    }
  }

  Job get j => _j!;

  /// The lines can change until the job card is invoiced.
  bool get _editable => j.open && !j.invoiced;

  Future<void> _saveLines() async {
    await Db.saveJob(j);
    await _load();
  }

  Future<void> _addLine() async {
    final p = await pickProduct(context);
    if (p == null || !mounted) return;
    final handler = _j?.handlerId == null ? null : await Db.staffMember(j.handlerId);
    final line = lineFrom(p, staff: handler);
    // On an approved order, added lines wait for the owner's yes again.
    line.approved = !(j.approvedAt != null && j.status != 'approval');
    if (j.followUp) line.price = 0;
    final edited = await _editLine(line, isNew: true);
    if (edited == null) return;
    j.items.add(edited);
    await _saveLines();
  }

  Future<void> _addTyped() async {
    final edited = await _editLine(JobItem(name: '', kind: 'service', approved: j.approvedAt == null), isNew: true);
    if (edited == null || edited.name.isEmpty) return;
    j.items.add(edited);
    await _saveLines();
  }

  /// Edits a line's description, quantity, price, who did it and approval.
  Future<JobItem?> _editLine(JobItem it, {bool isNew = false}) async {
    final l = it.copy();
    final name = TextEditingController(text: l.name);
    final qty = TextEditingController(text: app.number(l.qty));
    final price = TextEditingController(text: numText(l.price));
    final note = TextEditingController(text: l.note ?? '');
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? tr('add_line') : tr('edit_line')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [for (final k in itemKinds) ButtonSegment(value: k, label: Text(kindName(k)))],
                selected: {l.kind},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setD(() => l.kind = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                  controller: name,
                  autofocus: l.name.isEmpty,
                  decoration: InputDecoration(labelText: tr('description'))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: NumField(controller: qty, label: tr('qty'))),
                const SizedBox(width: 8),
                Expanded(child: NumField(controller: price, label: tr('unit_price'))),
              ]),
              const SizedBox(height: 12),
              TextField(controller: note, decoration: InputDecoration(labelText: tr('note'))),
              if (app.multiStaff)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.engineering_rounded),
                  title: Text(tr('done_by')),
                  subtitle: Text(l.staffName ?? tr('no_staff')),
                  onTap: () async {
                    final s = await pickStaff(ctx, technicians: true);
                    if (s != null) {
                      setD(() {
                        l.staffId = s.id;
                        l.staffName = s.id == null ? null : s.name;
                        l.commissionPct = s.commission;
                      });
                    }
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('approved_by_customer')),
                value: l.approved,
                onChanged: (v) => setD(() => l.approved = v),
              ),
            ]),
          ),
          actions: [
            if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('ok'))),
          ],
        ),
      ),
    );
    if (res == null) return null;
    if (res == 'delete') {
      j.items.remove(it);
      await _saveLines();
      return null;
    }
    l
      ..name = name.text.trim()
      ..qty = (parseNum(qty.text) ?? 1).clamp(0.01, 1e9).toDouble()
      ..price = (parseNum(price.text) ?? 0).clamp(0, 1e12).toDouble()
      ..note = note.text.trim().isEmpty ? null : note.text.trim();
    if (l.name.isEmpty) return null;
    return l;
  }

  Future<void> _tapLine(JobItem it) async {
    if (!_editable) return;
    final edited = await _editLine(it);
    if (edited == null) return;
    final i = j.items.indexOf(it);
    if (i < 0) return;
    j.items[i] = edited;
    await _saveLines();
  }

  /// The findings (a vet's diagnosis) and the treatment given, or the
  /// grooming style and products used.
  Future<void> _diagnosis() async {
    final c = TextEditingController(text: j.diagnosis ?? '');
    final t = TextEditingController(text: j.treatment ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(j.isVet ? 'diagnosis' : 'findings')),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: c,
              autofocus: true,
              maxLines: 4,
              minLines: 2,
              decoration:
                  InputDecoration(labelText: tr(j.isVet ? 'diagnosis' : 'findings'), hintText: tr('diagnosis_hint')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: t,
              maxLines: 4,
              minLines: 2,
              decoration: InputDecoration(
                  labelText: tr(j.isVet ? 'treatment' : 'groom_notes'),
                  hintText: tr(j.isVet ? 'treatment_hint' : 'groom_notes_hint')),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
        ],
      ),
    );
    if (ok != true) return;
    j.diagnosis = c.text.trim();
    j.treatment = t.text.trim();
    await Db.setJob(j.id!, {
      'diagnosis': j.diagnosis!.isEmpty ? null : j.diagnosis,
      'treatment': j.treatment!.isEmpty ? null : j.treatment,
    });
    if (j.status == 'received' && j.diagnosis!.isNotEmpty) await Db.setJobStatus(j.id!, 'diagnosis');
    await _load();
  }

  /// Adds or edits a medicine on the prescription.
  Future<void> _editMed([int? index]) async {
    final m = index == null ? Med(drug: '') : j.meds[index];
    final drug = TextEditingController(text: m.drug);
    final dose = TextEditingController(text: m.dose ?? '');
    final freq = TextEditingController(text: m.frequency ?? '');
    final dur = TextEditingController(text: m.duration ?? '');
    final note = TextEditingController(text: m.note ?? '');
    var route = m.route ?? 'oral';
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr(index == null ? 'add_medicine' : 'edit_medicine')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: drug, autofocus: index == null, decoration: InputDecoration(labelText: tr('medicine'))),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: dose,
                        decoration: InputDecoration(labelText: tr('dose'), hintText: '1 tab / 0.5 ml'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextField(
                        controller: freq,
                        decoration: InputDecoration(labelText: tr('frequency'), hintText: tr('frequency_hint')))),
              ]),
              const SizedBox(height: 8),
              TextField(
                  controller: dur,
                  decoration: InputDecoration(labelText: tr('duration'), hintText: tr('duration_hint'))),
              const SizedBox(height: 8),
              Wrap(spacing: 6, children: [
                for (final r in Med.routes)
                  ChoiceChip(
                      label: Text(tr('route_$r')), selected: route == r, onSelected: (_) => setD(() => route = r)),
              ]),
              const SizedBox(height: 8),
              TextField(controller: note, decoration: InputDecoration(labelText: tr('instructions'))),
            ]),
          ),
          actions: [
            if (index != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('save'))),
          ],
        ),
      ),
    );
    if (res == null) return;
    if (res == 'delete' && index != null) {
      j.meds.removeAt(index);
    } else if (res == 'ok' && drug.text.trim().isNotEmpty) {
      final med = Med(
          drug: drug.text.trim(),
          dose: dose.text,
          frequency: freq.text,
          duration: dur.text,
          route: route,
          note: note.text);
      if (index == null) {
        j.meds.add(med);
      } else {
        j.meds[index] = med;
      }
    } else {
      return;
    }
    await Db.saveJob(j);
    await _load();
  }

  /// A vaccine or treatment given on this visit, recorded on the pet's file.
  Future<void> _vaccinate() async {
    if (j.petId == null) return;
    final ok = await editVaccination(
        context,
        Vaccination(
            petId: j.petId!,
            petSpecies: j.petSpecies,
            name: '',
            given: DateTime.now(),
            jobId: j.id,
            vet: j.handlerName));
    if (ok && mounted) toast(context, tr('vaccination_saved'));
  }

  /// Moves the order on; asks what each step needs.
  Future<void> _advance([String? to]) async {
    final next = to ?? j.nextStatus;
    if (next == null) return;
    if (next == 'approval' && j.items.isEmpty) {
      toast(context, tr('add_lines_first'));
      return;
    }
    if (next == 'repair' && j.status == 'approval') {
      // Approving: the lines the customer said yes to.
      if (!await _approve()) return;
    }
    if (next == 'delivered') {
      await _handOver();
      return;
    }
    await Db.setJobStatus(j.id!, next);
    await _load();
    if (!mounted) return;
    toast(context, tr('status_changed').replaceAll('{status}', tr('js_$next')));
    if (next == 'approval' && (j.partyPhone ?? '').isNotEmpty && await confirm(context, tr('send_estimate_now'))) {
      if (mounted) await _send(estimateText(j), 'estimate');
    }
    if (next == 'ready' && (j.partyPhone ?? '').isNotEmpty && mounted && await confirm(context, tr('notify_ready'))) {
      if (mounted) await _send(jobMessage(j, due: _sale?.due), 'ready');
    }
  }

  /// Sends [text] to the owner, kept on their file.
  Future<void> _send(String text, String topic) => sendTo(context,
      phone: j.partyPhone ?? '', email: _customer?.email, text: text, topic: topic, partyId: j.partyId, petId: j.petId);

  /// The owner's approval of the estimate, line by line. Returns false when cancelled.
  Future<bool> _approve() async {
    final lines = [for (final i in j.items) i.copy()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final total = lines.where((l) => l.approved).fold(0.0, (a, l) => a + l.total);
          return AlertDialog(
            title: Text(tr('customer_approval')),
            content: SizedBox(
              width: 420,
              child: ListView(shrinkWrap: true, children: [
                for (final l in lines)
                  CheckboxListTile(
                    dense: true,
                    value: l.approved,
                    title: Text(l.name),
                    subtitle: Text(app.money(l.total)),
                    onChanged: (v) => setD(() => l.approved = v ?? false),
                  ),
                const Divider(),
                KV(tr('approved_total'), app.money(app.applyTax(total).$2), bold: true),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('approve'))),
            ],
          );
        },
      ),
    );
    if (ok != true) return false;
    j.items
      ..clear()
      ..addAll(lines);
    await Db.saveJob(j);
    return true;
  }

  /// The owner collects the pet: the invoice first (if not made), the
  /// payment, and the next grooming or re-check.
  Future<void> _handOver() async {
    var s = _sale;
    if (s == null && j.approvedItems.isNotEmpty) {
      final made = await _invoice();
      if (!made || !mounted) return;
      await _load();
      s = _sale;
      if (s == null) return;
    }
    if (s != null && s.due > 0.004 && mounted) {
      final go = await confirm(context, tr('hand_over_with_due').replaceAll('{due}', app.money(s.due)));
      if (!go) return;
    }
    if (!mounted) return;
    // The next grooming or re-check, from Settings.
    final now = DateTime.now();
    DateTime? date = switch (j.kind) {
      'grooming' when app.groomWeeks > 0 => now.add(Duration(days: 7 * app.groomWeeks)),
      'vet' when app.recheckDays > 0 && j.meds.isNotEmpty => now.add(Duration(days: app.recheckDays)),
      _ => null,
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr('hand_over')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr(j.kind == 'vet' ? 'recheck_on' : 'next_visit'),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final w in [0, 2, 4, 6, 8])
                ChoiceChip(
                  label: Text(w == 0 ? tr('none') : '$w ${tr('weeks')}'),
                  selected: w == 0
                      ? date == null
                      : date != null &&
                          DateTime(date!.year, date!.month, date!.day) ==
                              DateTime(now.year, now.month, now.day + 7 * w),
                  onSelected: (_) => setD(() => date = w == 0 ? null : DateTime(now.year, now.month, now.day + 7 * w)),
                ),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(date == null ? tr('no_date') : app.date(date!)),
              onPressed: () async {
                final d = await showDatePicker(
                  context: ctx,
                  initialDate: date ?? now.add(const Duration(days: 42)),
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 3 * 365)),
                );
                setD(() => date = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('hand_over'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await Db.setJob(j.id!, {'next_date': date?.toIso8601String()});
    j.nextDate = date;
    await Db.setJobStatus(j.id!, 'delivered');
    await _load();
    if (!mounted) return;
    toast(context, tr('handed_over'));
    if ((j.partyPhone ?? '').isNotEmpty && await confirm(context, tr('send_thanks'))) {
      if (mounted) await _send(jobMessage(j, key: 'thanks_msg'), 'thanks');
    }
  }

  /// Makes the invoice from the approved lines. Returns true when it was saved.
  Future<bool> _invoice() async {
    if (j.approvedItems.isEmpty) {
      toast(context, tr('nothing_to_invoice'));
      return false;
    }
    final cart = Cart()
      ..setCustomer(_customer)
      ..fromJob(j)
      ..staff = await Db.staffMember(j.staffId) ?? await defaultStaff();
    if (!mounted) return false;
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
    await _load();
    return done == true || _sale != null;
  }

  Future<void> _void() async {
    if (!await confirm(context, tr('void_job_confirm'))) return;
    final ok = await Db.voidJob(j.id!);
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('void_invoice_first'));
      return;
    }
    await _load();
  }

  Future<void> _setStatus() async {
    final s = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final st in Job.statuses)
            if (st != j.status && st != 'delivered')
              ListTile(
                leading: Icon(statusIcons[st], color: statusColors[st]),
                title: Text(tr('js_$st')),
                onTap: () => Navigator.pop(ctx, st),
              ),
        ]),
      ),
    );
    if (s == null) return;
    await Db.setJobStatus(j.id!, s);
    _load();
  }

  Future<void> _book(String kind) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AppointmentForm(
          day: DateTime.now(),
          client: _customer,
          kind: kind,
          jobId: j.id,
          petId: j.petId,
          address: _customer?.address,
        ),
      ),
    );
    _load();
  }

  Widget _progress() {
    final cs = Theme.of(context).colorScheme;
    final at = Job.steps.indexOf(j.status == 'parts' ? 'repair' : j.status);
    return Row(children: [
      for (var i = 0; i < Job.steps.length; i++)
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: i <= at ? statusColors[Job.steps[i]] : cs.surfaceContainerHighest,
              child: Icon(statusIcons[Job.steps[i]], size: 16, color: i <= at ? Colors.white : cs.outline),
            ),
            const SizedBox(height: 4),
            Text(tr('js_${Job.steps[i]}'),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(fontSize: 10, fontWeight: i == at ? FontWeight.bold : null)),
          ]),
        ),
    ]);
  }

  Widget _lines() {
    final cs = Theme.of(context).colorScheme;
    final (tax, total) = app.applyTax(j.followUp ? 0 : j.approvedTotal);
    final (_, estimate) = app.applyTax(j.estimate);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.receipt_long_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('services_and_products'), style: const TextStyle(fontWeight: FontWeight.bold))),
            if (_editable) ...[
              IconButton(tooltip: tr('add_line'), icon: const Icon(Icons.playlist_add_rounded), onPressed: _addTyped),
              FilledButton.tonalIcon(
                onPressed: _addLine,
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('add_item')),
              ),
            ],
          ]),
          if (j.items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('no_lines'), textAlign: TextAlign.center, style: TextStyle(color: cs.outline)),
            ),
          for (final it in j.items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              onTap: () => _tapLine(it),
              leading: Icon(kindIcons[it.kind], color: it.approved ? cs.primary : cs.outline),
              title: Text(it.name,
                  style: TextStyle(
                      decoration: it.approved ? null : TextDecoration.lineThrough,
                      color: it.approved ? null : cs.outline)),
              subtitle: Text([
                '${app.number(it.qty)} × ${app.money(it.price)}',
                if ((it.note ?? '').isNotEmpty) it.note!,
                if (it.staffName != null && app.multiStaff) it.staffName!,
                if (!it.approved) tr('not_approved'),
              ].join('  ·  ')),
              trailing: Text(app.money(it.total), style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (j.items.isNotEmpty) ...[
            const Divider(),
            KV(tr('services'), app.money(j.servicesTotal)),
            KV(tr('products'), app.money(j.productsTotal)),
            if (j.hasDeclined) KV(tr('estimate_total'), app.money(estimate), color: cs.outline),
            if (tax > 0) KV(tr('tax'), app.money(tax)),
            KV(j.followUp ? tr('follow_up_no_charge') : tr('total'), app.money(total), bold: true),
          ],
        ]),
      ),
    );
  }

  /// The vet's prescription: the medicines, to print or send.
  Widget _prescription() {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.medication_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('prescription'), style: const TextStyle(fontWeight: FontWeight.bold))),
            if (j.meds.isNotEmpty) ...[
              IconButton(
                  tooltip: tr('print_prescription'),
                  icon: const Icon(Icons.print_rounded),
                  onPressed: () => _guard(() => printPrescription(j))),
              if ((j.partyPhone ?? '').isNotEmpty)
                IconButton(
                    tooltip: tr('send'),
                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                    onPressed: () => _send(prescriptionText(j), 'prescription')),
            ],
            if (j.open)
              FilledButton.tonalIcon(
                  onPressed: _editMed, icon: const Icon(Icons.add_rounded), label: Text(tr('add_medicine'))),
          ]),
          if (j.meds.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('no_medicines'), textAlign: TextAlign.center, style: TextStyle(color: cs.outline)),
            ),
          for (var i = 0; i < j.meds.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
              title: Text(j.meds[i].drug, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                j.meds[i].line(tr).split(' · ').skip(1).join(' · '),
                if ((j.meds[i].note ?? '').isNotEmpty) j.meds[i].note!
              ].where((x) => x.isNotEmpty).join('\n')),
              onTap: j.open ? () => _editMed(i) : null,
            ),
        ]),
      ),
    );
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final jj = _j;
    final cs = Theme.of(context).colorScheme;
    if (jj == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final next = jj.nextStatus;
    final s = _sale;
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('job_card')} #${jj.ticket}'),
        actions: [
          if (!jj.voided)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobForm(job: jj)));
                    _load();
                  case 'status':
                    await _setStatus();
                  case 'key':
                    await _guard(() => printKeyTag(jj));
                  case 'card':
                    await _guard(() => printJobCard(jj));
                  case 'estimate':
                    await _guard(() => printJobCard(jj, estimate: true));
                  case 'pickup':
                    await _book('pickup');
                  case 'delivery':
                    await _book('delivery');
                  case 'pet':
                    if (jj.petId != null) {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: jj.petId!)));
                      _load();
                    }
                  case 'rx':
                    await _guard(() => printPrescription(jj));
                  case 'customer':
                    if (jj.partyId != null) {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: jj.partyId!)));
                      _load();
                    }
                  case 'void':
                    await _void();
                }
              },
              itemBuilder: (_) => [
                if (jj.open) PopupMenuItem(value: 'edit', child: Text(tr('edit_check_in'))),
                if (jj.open) PopupMenuItem(value: 'status', child: Text(tr('set_status'))),
                PopupMenuItem(value: 'card', child: Text(tr('print_job_card'))),
                PopupMenuItem(value: 'estimate', child: Text(tr('print_estimate'))),
                PopupMenuItem(value: 'key', child: Text(tr('print_key_tag'))),
                if (jj.open) PopupMenuItem(value: 'pickup', child: Text(tr('book_pickup'))),
                if (jj.open) PopupMenuItem(value: 'delivery', child: Text(tr('book_delivery'))),
                if (jj.meds.isNotEmpty) PopupMenuItem(value: 'rx', child: Text(tr('print_prescription'))),
                PopupMenuItem(value: 'pet', child: Text(tr('pet_file'))),
                if (jj.partyId != null) PopupMenuItem(value: 'customer', child: Text(tr('client_file'))),
                if (!jj.invoiced) PopupMenuItem(value: 'void', child: Text(tr('void_job'))),
              ],
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        if (widget.justOpened) ...[
          Icon(Icons.check_circle_rounded, size: 56, color: Colors.green.shade700),
          Text(tr('job_opened'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
        ],
        if (jj.voided)
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('voided'), textAlign: TextAlign.center, style: TextStyle(color: cs.onErrorContainer)),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                PetAvatar(species: jj.petSpecies, radius: 26, alert: (jj.petAllergies ?? '').isNotEmpty),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(jj.petName ?? '',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  Text('${tr('jk_${jj.kind}')}${(jj.petBreed ?? '').isEmpty ? '' : '  ·  ${jj.petBreed}'}'),
                ]),
                if (jj.urgent)
                  Chip(
                    avatar: Icon(Icons.bolt_rounded, color: Colors.orange.shade800, size: 18),
                    label: Text(tr('urgent')),
                    visualDensity: VisualDensity.compact,
                  ),
                if (jj.followUp)
                  Chip(
                    avatar: const Icon(Icons.replay_rounded, color: Color(0xFF2E7D32), size: 18),
                    label: Text(tr('follow_up')),
                    visualDensity: VisualDensity.compact,
                  ),
                StatusPill(jj.status, late: jj.isLate()),
              ]),
              if ((jj.petAllergies ?? '').isNotEmpty) AllergyBanner(jj.petAllergies!),
              const SizedBox(height: 12),
              if (!jj.voided) _progress(),
              if (next != null && !jj.voided) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _advance,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14), backgroundColor: statusColors[next]),
                  icon: Icon(statusIcons[next]),
                  label: Text(tr(jj.status == 'approval' ? 'js_next_approve' : 'js_next_$next')),
                ),
              ],
              if (jj.status == 'repair' && !jj.voided)
                TextButton.icon(
                  onPressed: () => _advance('parts'),
                  icon: Icon(statusIcons['parts']),
                  label: Text(tr('js_next_parts')),
                ),
            ]),
          ),
        ),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(jj.partyName ?? tr('walk_in')),
              subtitle: Text([
                if ((jj.partyPhone ?? '').isNotEmpty) jj.partyPhone!,
                if ((_customer?.note ?? '').isNotEmpty) _customer!.note!,
              ].join('\n')),
              trailing: (jj.partyPhone ?? '').isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: tr('call_customer'),
                        icon: const Icon(Icons.call_rounded),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: jj.partyPhone)),
                      ),
                      IconButton(
                        tooltip: tr('whatsapp_chat'),
                        icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                        onPressed: () => _send(
                            switch (jj.status) {
                              'approval' => estimateText(jj),
                              'ready' => jobMessage(jj, due: _sale?.due),
                              'delivered' => jobMessage(jj, key: 'thanks_msg'),
                              _ => jobMessage(jj, key: 'received_msg'),
                            },
                            jj.status),
                      ),
                    ]),
            ),
            if (jj.weight > 0)
              ListTile(
                dense: true,
                leading: const Icon(Icons.monitor_weight_rounded),
                title: Text(tr('weight')),
                trailing: Text('${app.number(jj.weight)} ${tr('kg')}'),
              ),
            if (jj.temp != null || jj.heart != null || jj.resp != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.monitor_heart_rounded),
                title: Text(tr('vitals')),
                subtitle: Text([
                  if (jj.temp != null) '${app.number(jj.temp!)} °C',
                  if (jj.heart != null) '${tr('heart_rate')} ${jj.heart}',
                  if (jj.resp != null) '${tr('resp_short')} ${jj.resp}',
                ].join('  ·  ')),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.event_available_rounded),
              title: Text(tr('promised_at')),
              trailing: Text(jj.promisedAt == null ? '-' : app.dateTime(jj.promisedAt!),
                  style: TextStyle(color: jj.isLate() ? cs.error : null)),
            ),
            if ((jj.bay ?? '').isNotEmpty)
              ListTile(
                  dense: true,
                  leading: const Icon(Icons.table_restaurant_rounded),
                  title: Text(tr('bay')),
                  trailing: Text(jj.bay!)),
            if (app.multiStaff && jj.staffName != null)
              ListTile(
                  dense: true,
                  leading: const Icon(Icons.support_agent_rounded),
                  title: Text(tr('advisor')),
                  trailing: Text(jj.staffName!)),
            if (app.multiStaff && jj.handlerName != null)
              ListTile(
                  dense: true,
                  leading: Icon(jobKindIcons[jj.kind]),
                  title: Text(tr(jj.isVet ? 'vet' : 'handled_by')),
                  trailing: Text(jj.handlerName!)),
            for (final t in _trips)
              ListTile(
                dense: true,
                leading: Icon(appointmentIcons[t.kind]),
                title: Text('${tr('ak_${t.kind}')}  ·  ${app.dateTime(t.start)}'),
                subtitle: Text([tr('st_${t.status}'), if (t.staffName != null) t.staffName!].join('  ·  ')),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.login_rounded),
              title: Text(tr('checked_in')),
              trailing: Text(app.dateTime(jj.date)),
            ),
            if (jj.approvedAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['approval']),
                  title: Text(tr('approved_at')),
                  trailing: Text(app.dateTime(jj.approvedAt!))),
            if (jj.readyAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['ready']),
                  title: Text(tr('js_ready')),
                  trailing: Text(app.dateTime(jj.readyAt!))),
            if (jj.deliveredAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['delivered']),
                  title: Text(tr('js_delivered')),
                  trailing: Text(app.dateTime(jj.deliveredAt!))),
          ]),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr(jj.isVet ? 'reason_visit' : 'complaint'), style: TextStyle(color: cs.outline, fontSize: 12)),
              Text((jj.complaint ?? '').isEmpty ? '-' : jj.complaint!),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: Text(tr(jj.isVet ? 'diagnosis' : 'findings'),
                        style: TextStyle(color: cs.outline, fontSize: 12))),
                if (jj.open)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_note_rounded),
                    onPressed: _diagnosis,
                  ),
              ]),
              Text((jj.diagnosis ?? '').isEmpty ? tr('no_diagnosis') : jj.diagnosis!),
              if ((jj.treatment ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr(jj.isVet ? 'treatment' : 'groom_notes'), style: TextStyle(color: cs.outline, fontSize: 12)),
                Text(jj.treatment!),
              ],
              if (jj.findings.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('inspection'), style: TextStyle(color: cs.outline, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final p in jj.findings)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(Icons.circle,
                          size: 12,
                          color: jj.inspection[p] == 'now' ? const Color(0xFFC62828) : const Color(0xFFEF6C00)),
                      label: Text('${tr('insp_$p')}: ${tr('insp_${jj.inspection[p]}')}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                ]),
              ],
              if ((jj.bodyNotes ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('body_notes'), style: TextStyle(color: cs.outline, fontSize: 12)),
                Text(jj.bodyNotes!),
              ],
              if ((jj.note ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('note'), style: TextStyle(color: cs.outline, fontSize: 12)),
                Text(jj.note!),
              ],
            ]),
          ),
        ),
        if (jj.isVet) _prescription(),
        _lines(),
        if (jj.status == 'approval' && jj.items.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if ((jj.partyPhone ?? '').isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => _send(estimateText(jj), 'estimate'),
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                label: Text(tr('send_estimate')),
              ),
            OutlinedButton.icon(
              onPressed: () => _guard(() => printJobCard(jj, estimate: true)),
              icon: const Icon(Icons.request_quote_rounded),
              label: Text(tr('print_estimate')),
            ),
          ]),
        if (s != null)
          Card(
            color: s.due > 0.004 ? cs.errorContainer.withValues(alpha: 0.4) : Colors.green.withValues(alpha: 0.08),
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.money(s.total)}'),
              subtitle: Text(s.due > 0.004 ? '${tr('due')}: ${app.money(s.due)}' : tr('paid_in_full')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: s.id!)));
                _load();
              },
            ),
          )
        else if (jj.open &&
            jj.approvedItems.isNotEmpty &&
            (jj.status == 'repair' || jj.status == 'ready' || jj.status == 'parts'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              onPressed: _invoice,
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(tr('make_invoice')),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(
              onPressed: () => _guard(() => printJobCard(jj)),
              icon: const Icon(Icons.description_rounded),
              label: Text(tr('print_job_card'))),
          OutlinedButton.icon(
              onPressed: () => _guard(() => printKeyTag(jj)),
              icon: const Icon(Icons.label_rounded),
              label: Text(tr('print_key_tag'))),
          if (jj.isVet && jj.open)
            OutlinedButton.icon(
                onPressed: _vaccinate, icon: const Icon(Icons.vaccines_rounded), label: Text(tr('add_vaccination'))),
          if (jj.petId != null)
            OutlinedButton.icon(
              onPressed: () async {
                final pet = await Db.pet(jj.petId);
                if (pet == null || !context.mounted) return;
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => CertificateForm(pet: pet, owner: _customer)));
              },
              icon: const Icon(Icons.workspace_premium_rounded),
              label: Text(tr('certificate')),
            ),
        ]),
        if (widget.justOpened) ...[
          const SizedBox(height: 12),
          if ((jj.partyPhone ?? '').isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => _send(jobMessage(jj, key: 'received_msg'), 'received'),
              icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
              label: Text(tr('notify_received')),
            ),
        ],
      ]),
    );
  }
}
