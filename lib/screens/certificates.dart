import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../widgets.dart';
import 'clients.dart';
import 'pets.dart';

const certIcons = {
  'health': Icons.health_and_safety_rounded,
  'travel': Icons.flight_takeoff_rounded,
  'vaccination': Icons.vaccines_rounded,
  'microchip': Icons.memory_rounded,
  'ownership': Icons.key_rounded,
  'adoption': Icons.volunteer_activism_rounded,
  'boarding': Icons.night_shelter_rounded,
  'training': Icons.sports_rounded,
};

/// Every certificate the shop issued, newest first.
class CertificatesScreen extends StatefulWidget {
  const CertificatesScreen({super.key});

  @override
  State<CertificatesScreen> createState() => _CertificatesScreenState();
}

class _CertificatesScreenState extends State<CertificatesScreen> {
  List<Certificate>? _items;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await Db.certificates();
    final q = _q.text.trim().toLowerCase();
    if (mounted) {
      setState(() => _items = q.isEmpty
          ? all
          : all
              .where((c) =>
                  c.no.toLowerCase().contains(q) ||
                  (c.petName ?? '').toLowerCase().contains(q) ||
                  (c.partyName ?? '').toLowerCase().contains(q))
              .toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('certificates'))),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_certificate')),
        onPressed: () async {
          final pet = await pickPet(context);
          if (pet == null || !context.mounted) return;
          final owner = pet.partyId == null ? null : await Db.party(pet.partyId!);
          if (!context.mounted) return;
          await Navigator.push(context, MaterialPageRoute(builder: (_) => CertificateForm(pet: pet, owner: owner)));
          _load();
        },
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration:
                InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_certificate')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.workspace_premium_rounded, message: tr('no_certificates'))
                  : ListView(padding: const EdgeInsets.fromLTRB(8, 4, 8, 88), children: [
                      for (final c in items)
                        Card(
                          child: ListTile(
                            leading: CircleAvatar(child: Icon(certIcons[c.kind], size: 20)),
                            title: Text('${tr('cert_${c.kind}')}  ·  ${c.petName ?? ''}',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    decoration: c.voided ? TextDecoration.lineThrough : null)),
                            subtitle: Text([c.no, app.date(c.issued), if ((c.partyName ?? '').isNotEmpty) c.partyName!]
                                .join('  ·  ')),
                            trailing: c.expired && !c.voided
                                ? Text(tr('expired'), style: TextStyle(color: Theme.of(context).colorScheme.error))
                                : null,
                            onTap: () async {
                              await Navigator.push(
                                  context, MaterialPageRoute(builder: (_) => CertificateScreen(id: c.id!)));
                              _load();
                            },
                          ),
                        ),
                    ]),
        ),
      ]),
    );
  }
}

/// Issues a certificate for a pet.
class CertificateForm extends StatefulWidget {
  const CertificateForm({super.key, required this.pet, this.owner, this.kind, this.stay, this.newOwner, this.note});
  final Pet pet;
  final Party? owner;
  final String? kind;

  /// The buyer of an animal the shop sold: the shop is the seller.
  final Party? newOwner;
  final String? note;

  /// The stay a boarding certificate is for.
  final Stay? stay;

  @override
  State<CertificateForm> createState() => _CertificateFormState();
}

class _CertificateFormState extends State<CertificateForm> {
  late String _kind = widget.kind ?? 'health';
  DateTime _issued = DateTime.now();
  DateTime? _valid;
  final _issuer = TextEditingController();
  final _destination = TextEditingController();
  final _findings = TextEditingController();
  late final _note = TextEditingController(text: widget.note ?? '');
  late Party? _newOwner = widget.newOwner;
  List<Staff> _vets = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _setKind(_kind);
    Db.vets().then((v) {
      if (!mounted) return;
      setState(() => _vets = v);
      if (_issuer.text.isEmpty) {
        final first = v.firstOrNull;
        if (app.vetName.isNotEmpty) {
          _issuer.text = [app.vetName, if (app.vetLicence.isNotEmpty) '(${app.vetLicence})'].join(' ');
        } else if (first != null) {
          _issuer.text = [first.name, if ((first.licence ?? '').isNotEmpty) '(${first.licence})'].join(' ');
        }
      }
    });
  }

  void _setKind(String k) {
    _kind = k;
    final days = Certificate.validDays[k];
    _valid = days == null ? null : _issued.add(Duration(days: days));
    // A starting text for what the examination found, to edit.
    final key = 'cert_text_$k';
    final t = tr(key);
    if (_findings.text.isEmpty ||
        _findings.text.startsWith('•') ||
        Certificate.kinds.any((x) => _findings.text == tr('cert_text_$x'))) {
      _findings.text = t == key ? '' : t;
    }
    if (k == 'boarding' && widget.stay != null) {
      final st = widget.stay!;
      _findings.text = tr('cert_text_boarding_stay')
          .replaceAll('{from}', app.date(st.checkIn))
          .replaceAll('{to}', app.date(st.checkOut ?? st.checkOutPlan))
          .replaceAll('{nights}', '${st.nights()}');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if ((_kind == 'ownership' || _kind == 'adoption') && _newOwner?.id == null) {
      toast(context, tr('new_owner_required'));
      return;
    }
    if (_kind == 'microchip' && (widget.pet.microchip ?? '').isEmpty) {
      toast(context, tr('no_chip_on_file'));
      return;
    }
    setState(() => _saving = true);
    final c = Certificate(
      kind: _kind,
      petId: widget.pet.id!,
      partyId: widget.newOwner != null ? widget.owner?.id : (widget.owner?.id ?? widget.pet.partyId),
      issued: _issued,
      validUntil: _valid,
      issuer: _issuer.text,
      destination: _destination.text,
      findings: _findings.text,
      newOwnerId: _newOwner?.id,
      note: _note.text,
    );
    await Db.saveCertificate(c);
    if (!mounted) return;
    await Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => CertificateScreen(id: c.id!, print: true)));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final v = widget.pet;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('new_certificate'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: ListTile(
            leading: PetAvatar(photo: v.photo, species: v.species),
            title: Text(v.name),
            subtitle: Text([
              petLine(v, owner: false),
              if ((v.microchip ?? '').isNotEmpty) '${tr('chip')} ${v.microchip}'
            ].join('\n')),
          ),
        ),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in Certificate.kinds)
            ChoiceChip(
              avatar: Icon(certIcons[k], size: 18),
              label: Text(tr('cert_$k')),
              selected: _kind == k,
              onSelected: (_) => setState(() => _setKind(k)),
            ),
        ]),
        gap,
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text('${tr('issued_on')}: ${app.date(_issued)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _issued, firstDate: DateTime(2000), lastDate: DateTime.now());
                if (d != null) setState(() => _issued = d);
              },
            ),
          ),
          gap,
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event_busy_rounded),
              label: Text(_valid == null ? tr('no_end_date') : '${tr('valid_until')}: ${app.date(_valid!)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: _valid ?? _issued.add(const Duration(days: 30)),
                    firstDate: _issued,
                    lastDate: _issued.add(const Duration(days: 5 * 365)));
                setState(() => _valid = d);
              },
            ),
          ),
        ]),
        gap,
        if (_kind == 'ownership' || _kind == 'adoption')
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_add_alt_1_rounded),
              title: Text(_newOwner?.name ?? tr('choose_new_owner')),
              subtitle: Text(tr('new_owner_hint').replaceAll(
                  '{owner}', widget.newOwner != null ? tr('the_shop') : (widget.owner?.name ?? tr('the_shop')))),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final p = await pickClient(context);
                if (p?.id != null) setState(() => _newOwner = p);
              },
            ),
          ),
        if (_kind == 'travel') ...[
          TextField(
            controller: _destination,
            decoration: InputDecoration(labelText: tr('destination'), prefixIcon: const Icon(Icons.public_rounded)),
          ),
          gap,
        ],
        TextField(
          controller: _findings,
          minLines: 3,
          maxLines: 8,
          decoration: InputDecoration(labelText: tr('cert_findings')),
        ),
        gap,
        Autocomplete<String>(
          initialValue: TextEditingValue(text: _issuer.text),
          optionsBuilder: (x) => [
            for (final s in _vets) [s.name, if ((s.licence ?? '').isNotEmpty) '(${s.licence})'].join(' '),
          ].where((o) => x.text.isEmpty || o.toLowerCase().contains(x.text.toLowerCase())),
          onSelected: (x) => _issuer.text = x,
          fieldViewBuilder: (context, ctl, focus, _) {
            if (ctl.text.isEmpty && _issuer.text.isNotEmpty) ctl.text = _issuer.text;
            return TextField(
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(labelText: tr('issued_by'), prefixIcon: const Icon(Icons.badge_rounded)),
              onChanged: (x) => _issuer.text = x,
            );
          },
        ),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.workspace_premium_rounded),
          label: Text(tr('issue_certificate')),
        ),
      ]),
    );
  }
}

/// One certificate: print it again, send it, or void it.
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({super.key, required this.id, this.print = false});
  final int id;

  /// Opens the print preview straight away (just issued).
  final bool print;

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  Certificate? _c;
  Pet? _pet;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (widget.print && _c != null && mounted) _print();
    });
  }

  Future<void> _load() async {
    final c = await Db.certificate(widget.id);
    final pet = c == null ? null : await Db.pet(c.petId);
    if (mounted) {
      setState(() {
        _c = c;
        _pet = pet;
      });
    }
  }

  Future<void> _print() async {
    try {
      await printCertificate(_c!, _pet!);
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || _pet == null)
      return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: BlueBar(
        title: Text(c.no),
        actions: [
          IconButton(tooltip: tr('print'), icon: const Icon(Icons.print_rounded), onPressed: _print),
          IconButton(
            tooltip: tr('share'),
            icon: const Icon(Icons.share_rounded),
            onPressed: () => shareCertificate(c, _pet!),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(certIcons[c.kind], size: 36, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(tr('cert_${c.kind}'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold, decoration: c.voided ? TextDecoration.lineThrough : null)),
                ),
              ]),
              if (c.voided)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('voided'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.bold)),
                ),
              const SizedBox(height: 12),
              KV(tr('number'), c.no),
              KV(tr('pet'), _pet!.name),
              if ((c.partyName ?? '').isNotEmpty) KV(tr('owner'), c.partyName!),
              if ((c.newOwnerName ?? '').isNotEmpty) KV(tr('new_owner'), c.newOwnerName!),
              KV(tr('issued_on'), app.date(c.issued)),
              if (c.validUntil != null)
                KV(tr('valid_until'), app.date(c.validUntil!),
                    color: c.expired ? Theme.of(context).colorScheme.error : null),
              if ((c.destination ?? '').isNotEmpty) KV(tr('destination'), c.destination!),
              if ((c.issuer ?? '').isNotEmpty) KV(tr('issued_by'), c.issuer!),
              if ((c.findings ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(c.findings!),
              ],
              if ((c.note ?? '').isNotEmpty) KV(tr('note'), c.note!),
            ]),
          ),
        ),
        if (!c.voided)
          OutlinedButton.icon(
            icon: const Icon(Icons.block_rounded),
            label: Text(tr('void_certificate')),
            onPressed: () async {
              if (!await confirm(context, tr('void_certificate_confirm'))) return;
              await Db.voidCertificate(c.id!);
              _load();
            },
          ),
      ]),
    );
  }
}
