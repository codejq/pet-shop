import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../care.dart';
import '../db.dart';
import '../models.dart';
import '../photo.dart';
import '../print_docs.dart';
import '../send.dart';
import '../widgets.dart';
import 'boarding.dart';
import 'certificates.dart';
import 'clients.dart';
import 'invoice.dart';
import 'job_form.dart';
import 'jobs.dart';
import 'scanner.dart';

/// Common breeds, offered as you type: (English, Arabic).
const commonBreeds = <String, List<(String, String)>>{
  'dog': [
    ('Mixed breed', 'هجين'),
    ('Golden Retriever', 'جولدن ريتريفر'),
    ('Labrador Retriever', 'لابرادور'),
    ('German Shepherd', 'جيرمن شيبرد'),
    ('Husky', 'هاسكي'),
    ('Pomeranian', 'بومرينيان'),
    ('Shih Tzu', 'شيتزو'),
    ('Poodle', 'بودل'),
    ('Maltese', 'مالتيز'),
    ('Chihuahua', 'شيواوا'),
    ('Yorkshire Terrier', 'يوركشاير'),
    ('French Bulldog', 'بولدوغ فرنسي'),
    ('Pug', 'باغ'),
    ('Rottweiler', 'روت وايلر'),
    ('Doberman', 'دوبرمان'),
    ('Belgian Malinois', 'مالينو'),
    ('Saluki', 'سلوقي'),
    ('Cocker Spaniel', 'كوكر سبانيل'),
    ('Beagle', 'بيغل'),
    ('Samoyed', 'سامويد'),
  ],
  'cat': [
    ('Domestic shorthair', 'قط محلي قصير الشعر'),
    ('Persian', 'شيرازي'),
    ('Himalayan', 'هيمالايا'),
    ('British Shorthair', 'بريتش شورت هير'),
    ('Scottish Fold', 'سكوتش فولد'),
    ('Maine Coon', 'ماين كون'),
    ('Siamese', 'سيامي'),
    ('Ragdoll', 'راغدول'),
    ('Bengal', 'بنغالي'),
    ('Sphynx', 'سفينكس'),
    ('Exotic Shorthair', 'إكزوتيك'),
  ],
  'bird': [
    ('Budgerigar', 'بادجي'),
    ('Cockatiel', 'كوكتيل'),
    ('Lovebird', 'روز (طيور الحب)'),
    ('African Grey', 'كاسكو'),
    ('Canary', 'كناري'),
    ('Macaw', 'مكاو'),
    ('Cockatoo', 'كوكاتو'),
    ('Finch', 'فنش (زيبرا)'),
    ('Pigeon', 'حمام'),
    ('Falcon', 'صقر'),
  ],
  'rabbit': [('Netherland Dwarf', 'أرنب قزم'), ('Holland Lop', 'هولاند لوب'), ('Lionhead', 'رأس الأسد')],
  'fish': [('Goldfish', 'سمك ذهبي'), ('Betta', 'فايتر'), ('Koi', 'كوي'), ('Guppy', 'جوبي')],
  'reptile': [('Bearded dragon', 'تنين ملتحي'), ('Leopard gecko', 'وزغة النمر'), ('Ball python', 'بايثون ملكي')],
  'horse': [('Arabian', 'عربي أصيل'), ('Thoroughbred', 'ثوروبريد')],
};

List<String> breedsFor(String species) =>
    [for (final b in commonBreeds[species] ?? const <(String, String)>[]) app.rtl ? b.$2 : b.$1];

/// A small picture of a species, the same on every device and in print.
class SpeciesImage extends StatelessWidget {
  const SpeciesImage(this.species, {super.key, this.size = 18});
  final String? species;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset(speciesAsset(species), width: size, height: size, filterQuality: FilterQuality.medium);
}

/// The pet's photo in a circle, or its species' picture on a soft colour.
class PetAvatar extends StatelessWidget {
  const PetAvatar({super.key, this.photo, this.species, this.radius = 22, this.alert = false});
  final String? photo;
  final String? species;
  final double radius;

  /// A red ring: the pet has allergies.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget child;
    if ((photo ?? '').isNotEmpty) {
      child = CircleAvatar(radius: radius, backgroundImage: MemoryImage(base64.decode(photo!)));
    } else {
      child = CircleAvatar(
        radius: radius,
        backgroundColor: cs.primaryContainer,
        child: SpeciesImage(species, size: radius * 1.15),
      );
    }
    if (!alert) return child;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(color: Color(0xFFD32F2F), shape: BoxShape.circle),
      child: child,
    );
  }
}

/// A card line for a pet: species and breed, age, owner.
String petLine(Pet v, {bool owner = true}) => [
      v.breedOr(tr),
      if (v.birthDate != null) ageText(v.birthDate),
      if (v.sex != null) tr('sex_${v.sex}'),
      if (owner && (v.partyName ?? '').isNotEmpty) v.partyName!,
    ].where((x) => x.isNotEmpty).join('  ·  ');

/// The red allergy warning shown wherever a pet with allergies appears.
class AllergyBanner extends StatelessWidget {
  const AllergyBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFD32F2F).withValues(alpha: 0.10),
          border: Border.all(color: const Color(0xFFD32F2F)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFD32F2F)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${tr('allergies')}: $text',
                style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.bold)),
          ),
        ]),
      );
}

/// Asks for a microchip, tag or passport number (typed, or scanned with
/// the camera or a USB reader) and opens that pet.
Future<void> findPet(BuildContext context) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('find_pet')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('chip_or_tag'),
          prefixIcon: const Icon(Icons.memory_rounded),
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
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ok'))),
      ],
    ),
  );
  if (code == null || code.trim().isEmpty || !context.mounted) return;
  final v = await Db.petByCode(code);
  if (!context.mounted) return;
  if (v != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: v.id!)));
    return;
  }
  // Not a pet: maybe a service order's tag.
  final j = await Db.jobByCode(code);
  if (!context.mounted) return;
  if (j != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
  } else {
    toast(context, tr('pet_not_found'));
  }
}

/// Chooses one of a customer's pets (or any pet), or adds a new one.
Future<Pet?> pickPet(BuildContext context, {Party? owner}) {
  return showModalBottomSheet<Pet>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _PetPicker(owner: owner)),
  );
}

class _PetPicker extends StatefulWidget {
  const _PetPicker({this.owner});
  final Party? owner;

  @override
  State<_PetPicker> createState() => _PetPickerState();
}

class _PetPickerState extends State<_PetPicker> {
  final _q = TextEditingController();
  List<Pet> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    // A customer's pets first; typing searches every pet.
    final items = await Db.pets(q: q, partyId: q.isEmpty ? widget.owner?.id : null, limit: 200);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: widget.owner == null,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_pet'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final v = await scanBarcode(context);
                          if (v != null) {
                            _q.text = v;
                            _load();
                          }
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_pet'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final v = await Navigator.push<Pet>(
                context,
                MaterialPageRoute(
                  builder: (_) => PetForm(
                    pet: Pet(
                        name: _q.text.trim(),
                        partyId: widget.owner?.id,
                        partyName: widget.owner?.name,
                        partyPhone: widget.owner?.phone),
                  ),
                ),
              );
              if (v != null && context.mounted) Navigator.pop(context, v);
            },
          ),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? Empty(icon: Icons.pets_rounded, message: tr('no_pets'))
            : ListView(children: [
                for (final v in _items)
                  ListTile(
                    leading: PetAvatar(photo: v.photo, species: v.species, alert: v.hasAllergies),
                    title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(petLine(v), maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(context, v),
                  ),
              ]),
      ),
    ]);
  }
}

/// Every pet, found by name, microchip, tag, breed or owner, with the
/// pets due for grooming.
class PetsScreen extends StatefulWidget {
  const PetsScreen({super.key, this.dueOnly = false});
  final bool dueOnly;

  @override
  State<PetsScreen> createState() => _PetsScreenState();
}

class _PetsScreenState extends State<PetsScreen> {
  final _q = TextEditingController();
  List<Pet>? _items;
  late bool _due = widget.dueOnly;
  String? _species;

  @override
  void initState() {
    super.initState();
    Db.petsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.petsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = _due ? await Db.petsDue() : await Db.pets(q: _q.text.trim(), species: _species);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(Pet v) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: v.id!)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(_due ? 'groom_due' : 'pets')),
        actions: [
          IconButton(
            tooltip: tr('find_pet'),
            icon: const Icon(Icons.memory_rounded),
            onPressed: () async {
              await findPet(context);
              _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_pet'),
        onPressed: () async {
          final v = await Navigator.push<Pet>(context, MaterialPageRoute(builder: (_) => const PetForm()));
          if (v != null) _open(v);
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            enabled: !_due,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_pet')),
            onChanged: (_) => _load(),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FilterChip(
                avatar: const Icon(Icons.content_cut_rounded, size: 18),
                label: Text(tr('groom_due')),
                selected: _due,
                onSelected: (v) {
                  setState(() => _due = v);
                  _load();
                },
              ),
            ),
            for (final sp in species.take(7))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  avatar: SpeciesImage(sp),
                  label: Text(speciesName(sp)),
                  selected: _species == sp,
                  onSelected: _due
                      ? null
                      : (on) {
                          setState(() => _species = on ? sp : null);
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
                  ? Empty(icon: Icons.pets_rounded, message: tr(_due ? 'no_groom_due' : 'no_pets'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final v = items[i];
                        final due = v.due();
                        return Card(
                          child: ListTile(
                            onTap: () => _open(v),
                            leading: PetAvatar(photo: v.photo, species: v.species, alert: v.hasAllergies),
                            title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                [
                                  petLine(v),
                                  if ((v.microchip ?? '').isNotEmpty) '${tr('chip')} ${v.microchip}',
                                  if (due) '${tr('due')}: ${app.date(v.nextDate!)}',
                                ].join('\n'),
                                maxLines: 3),
                            isThreeLine: (v.microchip ?? '').isNotEmpty || due,
                            trailing: due && (v.partyPhone ?? '').isNotEmpty
                                ? IconButton(
                                    tooltip: tr('send_reminder'),
                                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                                    onPressed: () => sendTo(context,
                                        phone: v.partyPhone!,
                                        text: petDueMessage(v),
                                        topic: 'grooming',
                                        partyId: v.partyId,
                                        petId: v.id),
                                  )
                                : Icon(Icons.chevron_right_rounded, color: cs.outline),
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

/// Adds or edits a pet: who it is, how to identify it, and its health notes.
class PetForm extends StatefulWidget {
  const PetForm({super.key, this.pet});
  final Pet? pet;

  @override
  State<PetForm> createState() => _PetFormState();
}

class _PetFormState extends State<PetForm> {
  final _form = GlobalKey<FormState>();
  late final Pet v = widget.pet ?? Pet(name: '');
  late final _name = TextEditingController(text: v.name);
  late final _breed = TextEditingController(text: v.breed ?? '');
  late final _color = TextEditingController(text: v.color ?? '');
  late final _markings = TextEditingController(text: v.markings ?? '');
  late final _weight = TextEditingController(text: numText(v.weight));
  late final _chip = TextEditingController(text: v.microchip ?? '');
  late final _chipSite = TextEditingController(text: v.chipSite ?? '');
  late final _tag = TextEditingController(text: v.tagNo ?? '');
  late final _tattoo = TextEditingController(text: v.tattoo ?? '');
  late final _passport = TextEditingController(text: v.passportNo ?? '');
  late final _reg = TextEditingController(text: v.registrationNo ?? '');
  late final _allergies = TextEditingController(text: v.allergies ?? '');
  late final _conditions = TextEditingController(text: v.conditions ?? '');
  late final _diet = TextEditingController(text: v.diet ?? '');
  late final _behavior = TextEditingController(text: v.behavior ?? '');
  late final _vet = TextEditingController(text: v.vetName ?? '');
  late final _vetPhone = TextEditingController(text: v.vetPhone ?? '');
  late final _insurance = TextEditingController(text: v.insurance ?? '');
  late final _note = TextEditingController(text: v.note ?? '');
  late String _species = v.species;
  late String? _sex = v.sex;
  late bool _neutered = v.neutered;
  late DateTime? _birth = v.birthDate;
  late DateTime? _chipDate = v.chipDate;
  late DateTime? _next = v.nextDate;
  late String _status = v.status;
  late String? _photo = v.photo;
  late Party? _owner =
      v.partyId == null ? null : Party(id: v.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_chip.text.trim().isNotEmpty) {
      final other = await Db.petByCode(_chip.text, except: v.id);
      if (other != null && mounted) {
        final use = await confirm(
            context, tr('chip_exists').replaceAll('{pet}', other.name).replaceAll('{owner}', other.partyName ?? '-'));
        if (use && mounted) Navigator.pop(context, other);
        return;
      }
    }
    v
      ..name = _name.text.trim()
      ..species = _species
      ..breed = _breed.text.trim()
      ..sex = _sex
      ..neutered = _neutered
      ..birthDate = _birth
      ..color = _color.text.trim()
      ..markings = _markings.text.trim()
      ..weight = parseNum(_weight.text) ?? 0
      ..microchip = _chip.text.trim().replaceAll(' ', '')
      ..chipDate = _chipDate
      ..chipSite = _chipSite.text.trim()
      ..tagNo = _tag.text.trim()
      ..tattoo = _tattoo.text.trim()
      ..passportNo = _passport.text.trim()
      ..registrationNo = _reg.text.trim()
      ..photo = _photo
      ..allergies = _allergies.text.trim()
      ..conditions = _conditions.text.trim()
      ..diet = _diet.text.trim()
      ..behavior = _behavior.text.trim()
      ..vetName = _vet.text.trim()
      ..vetPhone = _vetPhone.text.trim()
      ..insurance = _insurance.text.trim()
      ..status = _status
      ..nextDate = _next
      ..note = _note.text.trim()
      ..partyId = _owner?.id
      ..partyName = _owner?.name
      ..partyPhone = _owner?.phone;
    await Db.savePet(v);
    if (mounted) Navigator.pop(context, v);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deletePet(v.id!);
    if (mounted) Navigator.pop(context);
  }

  Future<DateTime?> _date(DateTime? cur, {bool past = true}) => showDatePicker(
        context: context,
        initialDate: cur ?? DateTime.now(),
        firstDate: DateTime(1990),
        lastDate: DateTime.now().add(Duration(days: past ? 0 : 3 * 365)),
      );

  Widget _dateButton(String label, DateTime? value, ValueChanged<DateTime?> set, {bool past = true}) =>
      OutlinedButton.icon(
        icon: const Icon(Icons.event_rounded),
        label: Text(value == null ? label : '$label: ${app.date(value)}', overflow: TextOverflow.ellipsis),
        onPressed: () async {
          final d = await _date(value, past: past);
          if (d != null) setState(() => set(d));
        },
        onLongPress: () => setState(() => set(null)),
      );

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final age = _birth == null ? '' : ageText(_birth);
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(v.id == null ? 'new_pet' : 'edit_pet')),
        actions: [
          if (v.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
          IconButton(icon: const Icon(Icons.check_rounded), onPressed: _save),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: Stack(children: [
              GestureDetector(
                onTap: () async {
                  final p = await pickPhoto(context);
                  if (p != null) setState(() => _photo = p);
                },
                child: PetAvatar(photo: _photo, species: _species, radius: 52),
              ),
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: IconButton.filled(
                  tooltip: tr('photo'),
                  icon: Icon((_photo ?? '').isEmpty ? Icons.add_a_photo_rounded : Icons.close_rounded, size: 18),
                  onPressed: () async {
                    if ((_photo ?? '').isNotEmpty) {
                      setState(() => _photo = null);
                      return;
                    }
                    final p = await pickPhoto(context);
                    if (p != null) setState(() => _photo = p);
                  },
                ),
              ),
            ]),
          ),
          gap,
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(_owner?.name ?? tr('choose_client')),
              subtitle: Text(tr('owner')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final p = await pickClient(context);
                if (p != null && p.id != null) setState(() => _owner = p);
              },
            ),
          ),
          gap,
          TextFormField(
            controller: _name,
            autofocus: v.id == null && v.name.isEmpty,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('pet_name'), prefixIcon: const Icon(Icons.pets_rounded)),
            validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final sp in species)
              ChoiceChip(
                avatar: SpeciesImage(sp),
                label: Text(speciesName(sp)),
                selected: _species == sp,
                onSelected: (_) => setState(() => _species = sp),
              ),
          ]),
          gap,
          Autocomplete<String>(
            key: ValueKey(_species),
            initialValue: TextEditingValue(text: _breed.text),
            optionsBuilder: (x) {
              final all = breedsFor(_species);
              return x.text.isEmpty ? all : all.where((m) => m.toLowerCase().contains(x.text.toLowerCase()));
            },
            onSelected: (x) => _breed.text = x,
            fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(labelText: tr('breed')),
              onChanged: (x) => _breed.text = x,
            ),
          ),
          gap,
          Row(children: [
            Expanded(
              child: SegmentedButton<String>(
                segments: [
                  for (final s in Pet.sexes)
                    ButtonSegment(
                        value: s, label: Text(tr('sex_$s')), icon: Icon(s == 'male' ? Icons.male : Icons.female)),
                ],
                emptySelectionAllowed: true,
                selected: {if (_sex != null) _sex!},
                showSelectedIcon: false,
                onSelectionChanged: (x) => setState(() => _sex = x.firstOrNull),
              ),
            ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('neutered')),
            value: _neutered,
            onChanged: (x) => setState(() => _neutered = x),
          ),
          Row(children: [
            Expanded(child: _dateButton(tr('birth_date'), _birth, (d) => _birth = d)),
            if (age.isNotEmpty) ...[gap, Text(age, style: const TextStyle(fontWeight: FontWeight.bold))],
          ]),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _weight, label: '${tr('weight')} (${tr('kg')})')),
            gap,
            Expanded(child: TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color')))),
          ]),
          gap,
          TextFormField(controller: _markings, decoration: InputDecoration(labelText: tr('markings'))),
          _section(tr('identification')),
          TextFormField(
            controller: _chip,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: tr('microchip'),
              helperText: tr('microchip_hint'),
              prefixIcon: const Icon(Icons.memory_rounded),
              suffixIcon: hasCameraScan
                  ? IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final c = await scanBarcode(context);
                        if (c != null) setState(() => _chip.text = c);
                      },
                    )
                  : null,
            ),
            validator: (x) => (x ?? '').trim().isEmpty || validMicrochip(x) ? null : tr('bad_chip'),
          ),
          gap,
          Row(children: [
            Expanded(child: _dateButton(tr('chip_date'), _chipDate, (d) => _chipDate = d)),
            gap,
            Expanded(
              child: TextFormField(
                controller: _chipSite,
                decoration: InputDecoration(labelText: tr('chip_site'), hintText: tr('chip_site_hint')),
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(child: TextFormField(controller: _tag, decoration: InputDecoration(labelText: tr('tag_no')))),
            gap,
            Expanded(child: TextFormField(controller: _tattoo, decoration: InputDecoration(labelText: tr('tattoo')))),
          ]),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _passport,
                decoration: InputDecoration(
                  labelText: tr('passport_no'),
                  suffixIcon: IconButton(
                    tooltip: tr('issue_passport_no'),
                    icon: const Icon(Icons.auto_awesome_rounded),
                    onPressed: _passport.text.isNotEmpty
                        ? null
                        : () async {
                            final n = await Db.nextPassportNo();
                            setState(() => _passport.text = n);
                          },
                  ),
                ),
              ),
            ),
            gap,
            Expanded(
                child: TextFormField(controller: _reg, decoration: InputDecoration(labelText: tr('registration_no')))),
          ]),
          _section(tr('health')),
          TextFormField(
            controller: _allergies,
            decoration: InputDecoration(
                labelText: tr('allergies'),
                prefixIcon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD32F2F))),
          ),
          gap,
          TextFormField(controller: _conditions, maxLines: 2, decoration: InputDecoration(labelText: tr('conditions'))),
          gap,
          TextFormField(controller: _diet, decoration: InputDecoration(labelText: tr('diet'))),
          gap,
          TextFormField(
              controller: _behavior,
              decoration: InputDecoration(labelText: tr('behavior'), hintText: tr('behavior_hint'))),
          gap,
          Row(children: [
            Expanded(child: TextFormField(controller: _vet, decoration: InputDecoration(labelText: tr('own_vet')))),
            gap,
            Expanded(
              child: TextFormField(
                  controller: _vetPhone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: tr('phone'))),
            ),
          ]),
          gap,
          TextFormField(controller: _insurance, decoration: InputDecoration(labelText: tr('pet_insurance'))),
          _section(tr('other')),
          _dateButton(tr('next_visit'), _next, (d) => _next = d, past: false),
          gap,
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: InputDecoration(labelText: tr('status')),
            items: [for (final s in Pet.statuses) DropdownMenuItem(value: s, child: Text(tr('ps_$s')))],
            onChanged: (x) => setState(() => _status = x ?? 'active'),
          ),
          gap,
          TextFormField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// Adds or edits a vaccine or treatment. Returns true when saved.
Future<bool> editVaccination(BuildContext context, Vaccination x) async {
  final names = await Db.vaccineNames();
  if (!context.mounted) return false;
  final name = TextEditingController(text: x.name);
  final batch = TextEditingController(text: x.batch ?? '');
  final maker = TextEditingController(text: x.maker ?? '');
  final vet = TextEditingController(text: x.vet ?? (app.vetName.isNotEmpty ? app.vetName : ''));
  final note = TextEditingController(text: x.note ?? '');
  var kind = x.kind;
  var given = x.given;
  DateTime? next = x.nextDue;
  final suggestions = {...names, ...vaccineSuggestions(x.petSpecies)}.toList();
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(tr(x.id == null ? 'add_vaccination' : 'edit_vaccination')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: [for (final k in Vaccination.kinds) ButtonSegment(value: k, label: Text(tr('vk_$k')))],
              selected: {kind},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setD(() => kind = v.first),
            ),
            const SizedBox(height: 12),
            Autocomplete<String>(
              initialValue: TextEditingValue(text: name.text),
              optionsBuilder: (t) =>
                  suggestions.where((s) => t.text.isEmpty || s.toLowerCase().contains(t.text.toLowerCase())),
              onSelected: (s) => name.text = s,
              fieldViewBuilder: (context, ctl, focus, _) => TextField(
                controller: ctl,
                focusNode: focus,
                autofocus: x.id == null,
                decoration: InputDecoration(labelText: tr('vaccine_name')),
                onChanged: (s) => name.text = s,
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: batch, decoration: InputDecoration(labelText: tr('batch_no')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: maker, decoration: InputDecoration(labelText: tr('maker')))),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_available_rounded),
              label: Text('${tr('given_on')}: ${app.date(given)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: ctx, initialDate: given, firstDate: DateTime(2000), lastDate: DateTime.now());
                if (d != null) setD(() => given = d);
              },
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              Text(tr('next_due'), style: const TextStyle(fontWeight: FontWeight.bold)),
              for (final m in [0, 1, 3, 6, 12])
                ChoiceChip(
                  label: Text(m == 0 ? tr('none') : '$m ${tr('months')}'),
                  selected: m == 0 ? next == null : next == DateTime(given.year, given.month + m, given.day),
                  onSelected: (_) =>
                      setD(() => next = m == 0 ? null : DateTime(given.year, given.month + m, given.day)),
                ),
            ]),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_repeat_rounded),
              label: Text(next == null ? tr('next_due') : '${tr('next_due')}: ${app.date(next!)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: ctx,
                    initialDate: next ?? given.add(const Duration(days: 365)),
                    firstDate: given,
                    lastDate: given.add(const Duration(days: 5 * 365)));
                if (d != null) setD(() => next = d);
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: vet, decoration: InputDecoration(labelText: tr('given_by'))),
            const SizedBox(height: 12),
            TextField(controller: note, decoration: InputDecoration(labelText: tr('note'))),
          ]),
        ),
        actions: [
          if (x.id != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('save'))),
        ],
      ),
    ),
  );
  if (res == null) return false;
  if (res == 'delete') {
    await Db.deleteVaccination(x.id!);
    return true;
  }
  if (name.text.trim().isEmpty) return false;
  x
    ..kind = kind
    ..name = name.text.trim()
    ..batch = batch.text
    ..maker = maker.text
    ..given = given
    ..nextDue = next
    ..vet = vet.text
    ..note = note.text
    ..reminded = false;
  await Db.saveVaccination(x);
  return true;
}

/// Usual vaccines and treatments for a species, offered as you type.
List<String> vaccineSuggestions(String? species) => switch (species) {
      'dog' => [
          'Rabies',
          'DHPPi (5 in 1)',
          'DHPPi + L (7 in 1)',
          'Leptospirosis',
          'Kennel cough (Bordetella)',
          'Parvovirus',
          'Drontal Plus',
          'NexGard',
          'Bravecto',
          'Frontline'
        ],
      'cat' => ['Rabies', 'Tricat (RCP)', 'FeLV', 'FIP', 'Milbemax', 'Revolution', 'Bravecto', 'Frontline'],
      'bird' => ['Polyomavirus', 'Avian pox', 'Newcastle', 'Ivermectin'],
      'rabbit' => ['Myxomatosis', 'RHD (VHD)', 'Ivermectin'],
      'horse' => ['Tetanus', 'Equine influenza', 'Rabies', 'Strangles', 'Ivermectin paste'],
      _ => ['Rabies', 'Deworming', 'Flea and tick treatment'],
    };

/// One pet: its profile and identification, vaccinations, visits,
/// boarding stays, certificates and invoices.
class PetScreen extends StatefulWidget {
  const PetScreen({super.key, required this.id});
  final int id;

  @override
  State<PetScreen> createState() => _PetScreenState();
}

class _PetScreenState extends State<PetScreen> {
  Pet? _v;
  Party? _owner;
  List<Vaccination> _vacc = [];
  List<Job> _jobs = [];
  List<Stay> _stays = [];
  List<Certificate> _certs = [];
  List<Sale> _sales = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await Db.pet(widget.id);
    if (v == null) return;
    final owner = v.partyId == null ? null : await Db.party(v.partyId!);
    final vacc = await Db.vaccinations(v.id!);
    final jobs = await Db.jobs(petId: v.id, limit: 200);
    final stays = await Db.stays(petId: v.id);
    final certs = await Db.certificates(petId: v.id);
    final sales = await Db.sales(DateTime(2000), DateTime.now().add(const Duration(days: 1)), petId: v.id);
    if (mounted) {
      setState(() {
        _v = v;
        _owner = owner;
        _vacc = vacc;
        _jobs = jobs;
        _stays = stays;
        _certs = certs;
        _sales = sales.where((s) => !s.voided).toList();
      });
    }
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _vaccinate([Vaccination? x]) async {
    final v = _v!;
    final ok = await editVaccination(
        context, x ?? Vaccination(petId: v.id!, petSpecies: v.species, name: '', given: DateTime.now()));
    if (ok) _load();
  }

  Future<void> _printMenu() async {
    final v = _v!;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.menu_book_rounded),
            title: Text(tr('pet_passport')),
            subtitle: Text(v.passportNo ?? tr('passport_no_will_issue')),
            onTap: () => Navigator.pop(ctx, 'passport'),
          ),
          ListTile(
            leading: const Icon(Icons.badge_rounded),
            title: Text(tr('id_card')),
            subtitle: Text(tr('id_card_hint')),
            onTap: () => Navigator.pop(ctx, 'card'),
          ),
          ListTile(
            leading: const Icon(Icons.vaccines_rounded),
            title: Text(tr('vaccination_record')),
            onTap: () => Navigator.pop(ctx, 'vacc'),
          ),
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(tr('pet_history')),
            onTap: () => Navigator.pop(ctx, 'history'),
          ),
        ]),
      ),
    );
    if (choice == null) return;
    if (choice == 'passport' && (v.passportNo ?? '').isEmpty) {
      v.passportNo = await Db.nextPassportNo();
      await Db.setPet(v.id!, {'passport_no': v.passportNo});
    }
    try {
      switch (choice) {
        case 'passport':
          await printPassport(v);
        case 'card':
          await printPetCard(v);
        case 'vacc':
          await printVaccinationRecord(v);
        case 'history':
          await printPetHistory(v);
      }
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
    _load();
  }

  Widget _action(IconData icon, Color color, String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            width: 78,
            child: Column(children: [
              IconBadge(icon, color, size: 44),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final cs = Theme.of(context).colorScheme;
    if (v == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final human = humanYears(v);
    final origin = chipOrigin(v.microchip);
    final spent = _sales.fold(0.0, (a, s) => a + s.total);
    final staying = _stays.where((s) => s.staying).firstOrNull;
    return Scaffold(
      appBar: BlueBar(
        title: Text(v.name),
        actions: [
          IconButton(tooltip: tr('print'), icon: const Icon(Icons.print_rounded), onPressed: _printMenu),
          IconButton(
            tooltip: tr('edit'),
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => _go(PetForm(pet: v)),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PetAvatar(photo: v.photo, species: v.species, radius: 40),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v.name,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                    Row(children: [
                      SpeciesImage(v.species),
                      const SizedBox(width: 6),
                      Flexible(child: Text('${speciesName(v.species)}  ·  ${v.breedOr(tr)}')),
                    ]),
                    if (v.birthDate != null)
                      Text(
                          [
                            ageText(v.birthDate),
                            if (human != null) tr('human_years').replaceAll('{n}', '$human'),
                          ].join('  ·  '),
                          style: TextStyle(color: cs.outline)),
                    if (v.status != 'active')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Chip(label: Text(tr('ps_${v.status}')), visualDensity: VisualDensity.compact),
                      ),
                  ]),
                ),
              ]),
              if (v.hasAllergies) AllergyBanner(v.allergies!),
              const SizedBox(height: 8),
              if (v.sex != null) KV(tr('sex'), '${tr('sex_${v.sex}')}${v.neutered ? '  ·  ${tr('neutered')}' : ''}'),
              if (v.birthDate != null) KV(tr('birth_date'), app.date(v.birthDate!)),
              if (v.weight > 0) KV(tr('weight'), '${app.number(v.weight)} ${tr('kg')}'),
              if ((v.color ?? '').isNotEmpty) KV(tr('color'), v.color!),
              if ((v.markings ?? '').isNotEmpty) KV(tr('markings'), v.markings!),
              if ((v.conditions ?? '').isNotEmpty) KV(tr('conditions'), v.conditions!),
              if ((v.diet ?? '').isNotEmpty) KV(tr('diet'), v.diet!),
              if ((v.behavior ?? '').isNotEmpty) KV(tr('behavior'), v.behavior!, color: Colors.orange.shade800),
              if (v.nextDate != null)
                KV(tr('next_visit'), app.date(v.nextDate!), color: v.due() ? cs.error : null, bold: v.due()),
              KV(tr('total_spent'), app.money(spent)),
              if ((v.note ?? '').isNotEmpty) KV(tr('note'), v.note!),
            ]),
          ),
        ),
        // Identification: chip, tag, tattoo, passport and pedigree.
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.fingerprint_rounded, color: cs.primary),
                const SizedBox(width: 8),
                Text(tr('identification'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 6),
              KV(tr('microchip'), (v.microchip ?? '').isEmpty ? tr('none') : v.microchip!,
                  bold: (v.microchip ?? '').isNotEmpty),
              if (origin != null) KV(tr('chip_origin'), '${tr('chip_${origin.$1}')} ${origin.$2}'),
              if (v.chipDate != null || (v.chipSite ?? '').isNotEmpty)
                KV(tr('chip_date'), [if (v.chipDate != null) app.date(v.chipDate!), v.chipSite ?? ''].join('  ·  ')),
              if ((v.tagNo ?? '').isNotEmpty) KV(tr('tag_no'), v.tagNo!),
              if ((v.tattoo ?? '').isNotEmpty) KV(tr('tattoo'), v.tattoo!),
              KV(tr('passport_no'), (v.passportNo ?? '').isEmpty ? tr('none') : v.passportNo!),
              if ((v.registrationNo ?? '').isNotEmpty) KV(tr('registration_no'), v.registrationNo!),
              if ((v.insurance ?? '').isNotEmpty) KV(tr('pet_insurance'), v.insurance!),
              if ((v.vetName ?? '').isNotEmpty) KV(tr('own_vet'), '${v.vetName} ${v.vetPhone ?? ''}'),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_rounded),
            title: Text(_owner?.name ?? tr('no_owner')),
            subtitle: Text(_owner?.phone ?? ''),
            trailing: (_owner?.phone ?? '').isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.call_rounded),
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: _owner!.phone)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                      onPressed: () => sendTo(context,
                          phone: _owner!.phone!, text: '', partyId: _owner!.id, petId: v.id, email: _owner!.email),
                    ),
                  ]),
            onTap: v.partyId == null ? null : () => _go(ClientScreen(id: v.partyId!)),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _action(Icons.content_cut_rounded, const Color(0xFF00897B), tr('jk_grooming'),
                () => _go(JobForm(customer: _owner, pet: v, kind: 'grooming'))),
            _action(Icons.medical_services_rounded, const Color(0xFF1E88E5), tr('jk_vet'),
                () => _go(JobForm(customer: _owner, pet: v, kind: 'vet'))),
            _action(Icons.night_shelter_rounded, const Color(0xFF6D4C41), tr('board_pet'),
                () => staying != null ? _go(StayScreen(id: staying.id!)) : _go(StayForm(customer: _owner, pet: v))),
            _action(Icons.vaccines_rounded, const Color(0xFF8E24AA), tr('add_vaccination'), _vaccinate),
            _action(Icons.workspace_premium_rounded, const Color(0xFFEF6C00), tr('certificate'),
                () => _go(CertificateForm(pet: v, owner: _owner))),
            _action(Icons.menu_book_rounded, const Color(0xFF3949AB), tr('pet_passport'), _printMenu),
          ]),
        ),
        if (staying != null)
          Card(
            color: const Color(0xFF6D4C41).withValues(alpha: 0.10),
            child: ListTile(
              leading: const Icon(Icons.night_shelter_rounded, color: Color(0xFF6D4C41)),
              title: Text('${tr('boarding_now')}: ${staying.kennelName ?? ''}'),
              subtitle: Text('${app.date(staying.checkIn)} - ${app.date(staying.checkOutPlan)}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _go(StayScreen(id: staying.id!)),
            ),
          ),
        SectionTitle(tr('vaccinations'),
            trailing:
                TextButton.icon(onPressed: _vaccinate, icon: const Icon(Icons.add_rounded), label: Text(tr('add')))),
        if (_vacc.isEmpty) Empty(icon: Icons.vaccines_rounded, message: tr('no_vaccinations')),
        for (final x in _vacc)
          Card(
            child: ListTile(
              dense: true,
              leading: CircleAvatar(
                backgroundColor: const Color(0xFF8E24AA).withValues(alpha: 0.12),
                child: Icon(vaccIcons[x.kind], color: const Color(0xFF8E24AA), size: 20),
              ),
              title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                '${tr('given_on')} ${app.date(x.given)}',
                if ((x.batch ?? '').isNotEmpty) '${tr('batch_no')} ${x.batch}',
                if ((x.vet ?? '').isNotEmpty) x.vet!,
              ].join('  ·  ')),
              trailing: x.nextDue == null
                  ? null
                  : Text(app.date(x.nextDue!),
                      style: TextStyle(
                          color:
                              x.due() ? cs.error : (x.due(null, app.remindDays) ? Colors.orange.shade800 : cs.outline),
                          fontWeight: x.due(null, app.remindDays) ? FontWeight.bold : null)),
              onTap: () => _vaccinate(x),
            ),
          ),
        SectionTitle(tr('visits')),
        if (_jobs.isEmpty) Empty(icon: Icons.history_rounded, message: tr('no_history')),
        for (final j in _jobs)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (jobKindColors[j.kind] ?? Colors.grey).withValues(alpha: 0.15),
                child: Icon(jobKindIcons[j.kind], color: jobKindColors[j.kind], size: 20),
              ),
              title: Text('${tr('jk_${j.kind}')}  #${j.ticket}', maxLines: 1),
              subtitle: Text(
                  [
                    app.date(j.date),
                    if (j.weight > 0) '${app.number(j.weight)} ${tr('kg')}',
                    if ((j.diagnosis ?? '').isNotEmpty)
                      j.diagnosis!
                    else if ((j.complaint ?? '').isNotEmpty)
                      j.complaint!,
                  ].join('  ·  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              trailing: StatusPill(j.status, late: j.isLate()),
              onTap: () => _go(JobScreen(id: j.id!)),
            ),
          ),
        if (_stays.isNotEmpty) ...[
          SectionTitle(tr('boarding')),
          for (final s in _stays)
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.night_shelter_rounded, size: 20)),
                title: Text('${s.kennelName ?? '-'}  ·  ${s.nights()} ${tr('nights')}'),
                subtitle: Text('${app.date(s.checkIn)} - ${app.date(s.checkOut ?? s.checkOutPlan)}'),
                trailing: StayPill(s.status, overdue: s.overdue()),
                onTap: () => _go(StayScreen(id: s.id!)),
              ),
            ),
        ],
        if (_certs.isNotEmpty) ...[
          SectionTitle(tr('certificates')),
          for (final c in _certs)
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.workspace_premium_rounded, size: 20)),
                title: Text('${tr('cert_${c.kind}')}  ·  ${c.no}',
                    style: TextStyle(decoration: c.voided ? TextDecoration.lineThrough : null)),
                subtitle: Text([
                  app.date(c.issued),
                  if (c.validUntil != null) '${tr('valid_until')} ${app.date(c.validUntil!)}',
                ].join('  ·  ')),
                trailing: const Icon(Icons.print_rounded),
                onTap: () => _go(CertificateScreen(id: c.id!)),
              ),
            ),
        ],
        // Invoices for this pet that have no order or stay.
        for (final s in _sales.where((s) => s.jobId == null && s.stayId == null))
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.receipt_long_rounded, size: 20)),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.date(s.date)}'),
              trailing: Text(app.money(s.total)),
              onTap: () => _go(InvoiceScreen(id: s.id!)),
            ),
          ),
      ]),
    );
  }
}

const vaccIcons = {
  'vaccine': Icons.vaccines_rounded,
  'deworm': Icons.medication_rounded,
  'flea': Icons.bug_report_rounded,
  'other': Icons.healing_rounded,
};
