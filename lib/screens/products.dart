import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../care.dart';
import '../widgets.dart';
import 'pets.dart';
import 'scanner.dart';

/// An icon for an item on the price list, from its kind and name.
IconData productIcon(Product p) {
  final n = '${p.name} ${p.category ?? ''}'.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (p.kind == 'animal') return Icons.pets_rounded;
  if (p.kind == 'other') {
    if (has(['taxi', 'transport', 'نقل', 'توصيل'])) return Icons.local_taxi_rounded;
    return Icons.receipt_rounded;
  }
  if (p.isService) {
    if (has(['vet', 'check', 'exam', 'consult', 'كشف', 'فحص', 'طبيب'])) return Icons.medical_services_rounded;
    if (has(['vaccin', 'تطعيم', 'لقاح'])) return Icons.vaccines_rounded;
    if (has(['chip', 'شريحة'])) return Icons.memory_rounded;
    if (has(['board', 'night', 'hotel', 'إقامة', 'فندق', 'ليلة'])) return Icons.night_shelter_rounded;
    if (has(['daycare', 'حضانة'])) return Icons.wb_sunny_rounded;
    if (has(['train', 'تدريب'])) return Icons.sports_rounded;
    if (has(['bath', 'wash', 'استحمام', 'غسيل'])) return Icons.bathtub_rounded;
    if (has(['nail', 'أظافر'])) return Icons.back_hand_rounded;
    return Icons.content_cut_rounded;
  }
  if (has(['food', 'kibble', 'طعام', 'أكل', 'دراي', 'wet', 'رطب', 'treat', 'مكافأة', 'snack']))
    return Icons.set_meal_rounded;
  if (has(['litter', 'رمل', 'sand'])) return Icons.grain_rounded;
  if (has(['toy', 'لعبة', 'ball', 'كرة'])) return Icons.sports_baseball_rounded;
  if (has(['shampoo', 'شامبو', 'spray', 'بخاخ'])) return Icons.soap_rounded;
  if (has(['medic', 'دواء', 'drop', 'قطرة', 'tablet', 'حبوب', 'worm', 'ديدان', 'flea', 'براغيث']))
    return Icons.medication_rounded;
  if (has(['collar', 'طوق', 'leash', 'lead', 'رسن', 'harness'])) return Icons.link_rounded;
  if (has(['cage', 'قفص', 'carrier', 'حقيبة', 'bed', 'سرير', 'house', 'بيت'])) return Icons.house_siding_rounded;
  if (has(['aquarium', 'حوض', 'tank', 'فلتر', 'filter'])) return Icons.water_rounded;
  return Icons.shopping_bag_rounded;
}

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, this.lowOnly = false});
  final bool lowOnly;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _q = TextEditingController();
  List<Product> _items = [];
  List<String> _cats = [];
  String? _cat;
  String? _kind;
  late bool _low = widget.lowOnly;

  @override
  void initState() {
    super.initState();
    Db.productsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.productsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), category: _cat, lowOnly: _low, kind: _kind);
    final cats = await Db.categories();
    if (mounted) {
      setState(() {
        _items = items;
        _cats = cats;
      });
    }
  }

  Future<void> _edit([Product? p]) async {
    final saved = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => ProductForm(product: p ?? Product(name: '', kind: _kind ?? 'product'))));
    if (saved == true) _load();
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    final p = await Db.productByBarcode(code);
    if (!mounted) return;
    if (p != null) {
      _edit(p);
    } else {
      final saved = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => ProductForm(product: Product(name: '', barcode: code))));
      if (saved == true) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(_low ? 'low_stock' : 'products')),
        actions: [
          IconButton(
            tooltip: tr('low_stock'),
            icon: Icon(_low ? Icons.warning_rounded : Icons.warning_amber_rounded),
            onPressed: () {
              setState(() => _low = !_low);
              _load();
            },
          ),
          if (hasCameraScan)
            IconButton(tooltip: tr('scan'), icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _scan),
        ],
      ),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_part')),
            onChanged: (_) => _load(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: KindFilter(
            kind: _kind,
            onChanged: (k) {
              setState(() => _kind = k);
              _load();
            },
          ),
        ),
        if (_cats.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              for (final c in [null, ..._cats])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(c ?? tr('all')),
                    selected: _cat == c,
                    onSelected: (_) {
                      setState(() => _cat = c);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Empty(icon: Icons.build_circle_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = _items[i];
                    return ListTile(
                      onTap: () => _edit(p),
                      leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                      title: Text(p.name),
                      subtitle: Text([
                        kindName(p.kind),
                        if ((p.category ?? '').isNotEmpty) p.category!,
                        if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                        if ((p.brand ?? '').isNotEmpty) p.brand!,
                        if (p.species != null) speciesName(p.species),
                        if (p.guaranteeDays > 0) tr('guarantee_days_n').replaceAll('{n}', '${p.guaranteeDays}'),
                        if (p.expiry != null) '${tr('expiry')} ${app.date(p.expiry!)}',
                      ].join(' • ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(app.money(p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                          if (p.trackStock)
                            Text('${tr('stock')}: ${app.number(p.stock)} ${p.unit ?? ''}',
                                style: TextStyle(color: p.isLow ? Colors.orange.shade800 : cs.outline, fontSize: 12)),
                          if (p.expiresSoon())
                            Text(tr('expires_soon'), style: TextStyle(color: cs.error, fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

const kindIcons = {
  'product': Icons.shopping_bag_rounded,
  'service': Icons.content_cut_rounded,
  'animal': Icons.pets_rounded,
  'other': Icons.receipt_rounded,
};

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.product});
  final Product? product;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final Product p = widget.product ?? Product(name: '');
  late final _name = TextEditingController(text: p.name);
  late final _barcode = TextEditingController(text: p.barcode ?? '');
  late final _brand = TextEditingController(text: p.brand ?? '');
  late final _cat = TextEditingController(text: p.category ?? '');
  late final _price = TextEditingController(text: numText(p.price));
  late final _cost = TextEditingController(text: numText(p.cost));
  late final _stock = TextEditingController(text: numText(p.stock));
  late final _unit = TextEditingController(text: p.unit ?? '');
  late final _low = TextEditingController(text: numText(p.lowStock));
  late final _guarantee = TextEditingController(text: numText(p.guaranteeDays));
  late String _kind = p.kind;
  late String? _species = p.species;
  late DateTime? _expiry = p.expiry;
  late bool _track = p.id == null ? _stocked(p.kind) : p.trackStock;

  static bool _stocked(String kind) => kind == 'product' || kind == 'animal';
  List<String> _cats = [];

  @override
  void initState() {
    super.initState();
    Db.categories().then((c) => mounted ? setState(() => _cats = c) : null);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final stocked = _stocked(_kind);
    p
      ..name = _name.text.trim()
      ..kind = _kind
      ..barcode = _barcode.text.trim()
      ..brand = stocked ? _brand.text.trim() : null
      ..category = _cat.text.trim()
      ..price = parseNum(_price.text) ?? 0
      ..cost = parseNum(_cost.text) ?? 0
      ..stock = stocked ? parseNum(_stock.text) ?? 0 : 0
      ..unit = _unit.text.trim()
      ..lowStock = stocked ? parseNum(_low.text) ?? 0 : 0
      ..trackStock = stocked && _track
      ..species = _species
      ..guaranteeDays = _kind == 'animal' ? (parseNum(_guarantee.text) ?? 0).round() : 0
      ..expiry = _kind == 'product' ? _expiry : null;
    if (p.barcode!.isNotEmpty) {
      final other = await Db.productByBarcode(p.barcode!);
      if (other != null && other.id != p.id) {
        if (mounted) toast(context, '${tr('barcode')}: ${other.name}');
        return;
      }
    }
    await Db.saveProduct(p);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteProduct(p.id!);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final part = _stocked(_kind);
    final animal = _kind == 'animal';
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(p.id == null ? 'add_product' : 'edit_product')),
        actions: [if (p.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<String>(
            segments: [
              for (final k in itemKinds)
                ButtonSegment(value: k, icon: Icon(kindIcons[k], size: 18), label: Text(kindName(k))),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _kind = v.first;
              if (p.id == null) _track = _stocked(_kind);
            }),
          ),
          gap,
          TextFormField(
            controller: _name,
            autofocus: p.id == null,
            decoration:
                InputDecoration(labelText: tr(_kind == 'service' ? 'service_name' : (animal ? 'animal_name' : 'name'))),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: tr('barcode'),
                  suffixIcon: !hasCameraScan
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed: () async {
                            final c = await scanBarcode(context);
                            if (c != null) _barcode.text = c;
                          },
                        ),
                ),
              ),
            ),
            if (part) ...[
              gap,
              Expanded(
                  child: TextFormField(
                      controller: _brand, decoration: InputDecoration(labelText: tr(animal ? 'breed' : 'brand')))),
            ],
          ]),
          gap,
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _cat.text),
            optionsBuilder: (v) => _cats.where((c) => c.contains(v.text)),
            onSelected: (v) => _cat.text = v,
            fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(labelText: tr('category')),
              onChanged: (v) => _cat.text = v,
            ),
          ),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _price, label: tr('unit_price'), required: true)),
            gap,
            Expanded(child: NumField(controller: _cost, label: tr('cost'))),
          ]),
          gap,
          DropdownButtonFormField<String?>(
            initialValue: _species,
            decoration: InputDecoration(labelText: tr(animal ? 'species' : 'for_species')),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(tr('any_species'))),
              for (final sp in species)
                DropdownMenuItem<String?>(
                    value: sp,
                    child: Row(children: [SpeciesImage(sp), const SizedBox(width: 8), Text(speciesName(sp))])),
            ],
            onChanged: (v) => setState(() => _species = v),
          ),
          gap,
          if (part) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.inventory_2_rounded),
              title: Text(tr('track_stock')),
              value: _track,
              onChanged: (v) => setState(() => _track = v),
            ),
            if (_track) ...[
              Row(children: [
                Expanded(child: NumField(controller: _stock, label: tr('stock'))),
                gap,
                Expanded(child: TextFormField(controller: _unit, decoration: InputDecoration(labelText: tr('unit')))),
              ]),
              gap,
              NumField(controller: _low, label: tr('low_stock_alert')),
              gap,
            ],
          ],
          if (animal) ...[
            NumField(controller: _guarantee, label: tr('guarantee_days')),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('guarantee_hint'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
            ),
          ],
          if (_kind == 'product')
            OutlinedButton.icon(
              icon: const Icon(Icons.event_busy_rounded),
              label: Text(_expiry == null ? tr('expiry') : '${tr('expiry')}: ${app.date(_expiry!)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: _expiry ?? DateTime.now().add(const Duration(days: 365)),
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 10 * 365)));
                setState(() => _expiry = d);
              },
              onLongPress: () => setState(() => _expiry = null),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// Chooses an item from the price list: search by name, part number or
/// brand, filter by kind, or scan a part's barcode. Returns null when dismissed.
Future<Product?> pickProduct(BuildContext context, {String? kind}) => showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _ProductPicker(kind: kind)),
    );

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({this.kind});
  final String? kind;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _q = TextEditingController();
  late String? _kind = widget.kind;
  List<Product> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), kind: _kind);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _byCode(String code) async {
    final p = await Db.productByBarcode(code.trim());
    if (!mounted) return;
    if (p == null) {
      toast(context, tr('not_found'));
    } else {
      Navigator.pop(context, p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_part'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) _byCode(c);
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
              // A USB scanner types the part number and presses Enter.
              onSubmitted: _byCode,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('add_product'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final p = Product(name: _q.text.trim(), kind: _kind ?? 'product');
              final saved =
                  await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProductForm(product: p)));
              if (saved == true && p.id != null && context.mounted) Navigator.pop(context, p);
            },
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: KindFilter(
          kind: _kind,
          onChanged: (k) {
            setState(() => _kind = k);
            _load();
          },
        ),
      ),
      Expanded(
        child: _items.isEmpty
            ? const Empty(icon: Icons.build_circle_rounded)
            : ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final p = _items[i];
                  final out = p.trackStock && p.stock <= 0;
                  return ListTile(
                    leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                    title: Text(p.name),
                    subtitle: Text(
                        [
                          if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                          if ((p.brand ?? '').isNotEmpty) p.brand!,
                          if (p.species != null) speciesName(p.species),
                          if (p.trackStock) '${tr('stock')}: ${app.number(p.stock)}',
                        ].join(' • '),
                        style: TextStyle(color: out ? cs.error : null)),
                    trailing: Text(app.money(p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () => Navigator.pop(context, p),
                  );
                },
              ),
      ),
    ]);
  }
}

/// All, products, services, animals or other charges, as chips that scroll
/// sideways on a narrow screen.
class KindFilter extends StatelessWidget {
  const KindFilter({super.key, required this.kind, required this.onChanged});
  final String? kind;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final k in <String?>[null, ...itemKinds])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                avatar: k == null ? null : Icon(kindIcons[k], size: 18),
                label: Text(k == null ? tr('all') : kindName(k)),
                selected: kind == k,
                showCheckmark: k == null,
                onSelected: (_) => onChanged(k),
              ),
            ),
        ]),
      );
}
