import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'care.dart';
import 'screens/pdf_preview.dart';

/// A4 papers for customers: the service order, the estimate, the
/// statement, the prescription, the pet passport, certificates, the pet's
/// ID card and the boarding care card. They use the print language from
/// Settings, which can differ from the app's.

pw.Font? _lalezar;
Future<pw.Font> _titleFont(String lang) async =>
    lang == 'ar' ? _lalezar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf')) : cairoFont();

const _accent = PdfColor.fromInt(0xFF00796B);
const _line = PdfColor.fromInt(0xFFCFE3E0);
const _shade = PdfColor.fromInt(0xFFF1F8F7);
const _gold = PdfColor.fromInt(0xFFB8860B);
const _red = PdfColor.fromInt(0xFFC62828);
const _small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const _normal = pw.TextStyle(fontSize: 10.5);
final _bold = pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold);
final _head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

/// Everything a printout needs about who and when.
class PrintContext {
  final Party? client;
  final DateTime date;
  final String lang;
  PrintContext(this.client, this.date, {String? lang}) : lang = lang ?? app.printLang;

  String t(String key) => app.tIn(lang, key);
  bool get rtl => lang == 'ar';
}

pw.Widget _letterhead(PrintContext c, pw.Font title) {
  final logo = logoImage();
  final store = app.storeName.isEmpty ? c.t('app') : app.storeName;
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store, style: pw.TextStyle(font: title, fontSize: 18, color: _accent)),
          if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
          if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
          if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
          if (app.taxNumber.isNotEmpty) pw.Text('${c.t('vat_number')}: ${app.taxNumber}', style: _small),
        ]),
      ),
      if (logo != null) pw.Image(logo, height: 70, width: 120, fit: pw.BoxFit.contain),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 2, color: _accent),
  ]);
}

pw.Widget _titleBand(String text, pw.Font title) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 17, color: _accent)),
    );

pw.Widget _kv(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text('$k: ', style: _small),
        pw.Flexible(child: pw.Text(v, style: _bold)),
      ]),
    );

/// The customer: who the paper is for.
pw.Widget _clientBox(PrintContext c, {String? number, List<(String, String)> extra = const []}) {
  final p = c.client;
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (p != null) _kv(c.t('customer'), p.name),
          if ((p?.code ?? '').isNotEmpty) _kv(c.t('client_no'), p!.code!),
          if ((p?.contact ?? '').isNotEmpty) _kv(c.t('contact_person'), p!.contact!),
          if ((p?.vatNo ?? '').isNotEmpty) _kv(c.t('vat_number'), p!.vatNo!),
          if ((p?.phone ?? '').isNotEmpty) _kv(c.t('phone'), p!.phone!),
          if ((p?.address ?? '').isNotEmpty) _kv(c.t('address'), p!.address!),
        ]),
      ),
      pw.Expanded(
        flex: 2,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (number != null) _kv(c.t('number'), number),
          _kv(c.t('date'), app.date(c.date)),
          for (final e in extra) _kv(e.$1, e.$2),
        ]),
      ),
    ]),
  );
}

pw.Widget _signatures(PrintContext c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 36),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(c.t('stamp'), style: _small),
        ),
      ]),
    );

Future<Uint8List> _page(PrintContext c, String heading, List<pw.Widget> Function(pw.Font title) body,
    {String? number,
    List<(String, String)> extra = const [],
    pw.Widget? signatures,
    pw.Widget? box,
    PdfPageFormat format = PdfPageFormat.a4}) async {
  final font = await cairoFont();
  final title = await _titleFont(c.lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: heading);
  doc.addPage(pw.MultiPage(
    pageFormat: format,
    margin: format == PdfPageFormat.a4
        ? const pw.EdgeInsets.fromLTRB(36, 32, 36, 28)
        : const pw.EdgeInsets.fromLTRB(24, 22, 24, 20),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (ctx) =>
        ctx.pageNumber == 1 ? pw.SizedBox() : pw.Text('${c.client?.name ?? ''}  •  $heading', style: _small),
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: _small)),
        pw.Text(c.t('page'), style: _small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      _letterhead(c, title),
      _titleBand(heading, title),
      box ?? _clientBox(c, number: number, extra: extra),
      pw.SizedBox(height: 12),
      ...body(title),
      signatures ?? _signatures(c),
    ],
  ));
  return doc.save();
}

pw.Widget _cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(text, style: style ?? _normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
      ),
    );

pw.Widget _total(String k, String v, {bool strong = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
      color: strong ? _accent : null,
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: strong ? _head.copyWith(fontSize: 11) : _normal)),
        pw.Text(v, style: strong ? _head.copyWith(fontSize: 11) : _normal),
      ]),
    );

/// A customer's statement: their invoices, what was paid, and payments and
/// prepaid credit on account, with the balance.
Future<Uint8List> statementPdf(Party p) async {
  final c = PrintContext(p, DateTime.now());
  final rows = (await Db.partyLedger(p)).reversed.toList();
  final head = _head;
  return _page(
    c,
    c.t('customer_statement'),
    extra: [(c.t('balance'), app.money(p.balance))],
    signatures: _signatures(c),
    (title) => [
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(c.t('date'), flex: 3, style: head),
          _cell(c.t('description'), flex: 5, style: head),
          _cell(c.t('total'), flex: 3, style: head, num: true),
          _cell(c.t('paid'), flex: 3, style: head, num: true),
        ]),
      ),
      for (var i = 0; i < rows.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(children: [
            _cell(app.date(DateTime.parse(rows[i]['date'] as String)), flex: 3),
            _cell(
                switch (rows[i]['type']) {
                  'sale' => '${c.t('invoice')} #${ticketOf(rows[i]['id'] as int)}',
                  'topup' => c.t('top_up'),
                  'bonus' => c.t('top_up_bonus'),
                  _ => c.t('payment'),
                },
                flex: 5),
            _cell(rows[i]['type'] == 'sale' ? app.money((rows[i]['amount'] as num).toDouble()) : '',
                flex: 3, num: true),
            _cell(
                app.money(((rows[i]['type'] == 'sale' ? rows[i]['paid'] : rows[i]['amount']) as num?)?.toDouble() ?? 0),
                flex: 3,
                num: true),
          ]),
        ),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        pw.Expanded(child: pw.SizedBox()),
        pw.SizedBox(
          width: 230,
          child: _total(p.balance >= 0 ? c.t('client_owes') : c.t('credit_balance'), app.money(p.balance.abs()),
              strong: true),
        ),
      ]),
    ],
  );
}

/// Opens a customer's statement in the preview, to print or share.
Future<void> printStatement(Party p) async =>
    previewPdf(await statementPdf(p), 'statement-${p.code ?? p.id}', title: tr('customer_statement'));

/// Every paper opens in the preview first; print or share from there.
Future<void> printPdf(Uint8List bytes, String name, {String? title}) => previewPdf(bytes, name, title: title);

Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: '$name.pdf');

pw.ImageProvider? _photo(String? b64) {
  if ((b64 ?? '').isEmpty) return null;
  try {
    return pw.MemoryImage(base64.decode(b64!));
  } catch (_) {
    return null;
  }
}

pw.Widget _section(String title, String text, {PdfColor? color}) => pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: color ?? _line, width: color == null ? 1 : 1.4),
          borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(title, style: color == null ? _small : _small.copyWith(color: color, fontWeight: pw.FontWeight.bold)),
        pw.Text(text.isEmpty ? '-' : text, style: color == null ? _normal : _normal.copyWith(color: color)),
      ]),
    );

/// The pet's box on a paper: its photo and who it is, beside the owner.
pw.Widget _petBox(PrintContext c, Pet v, {String? number, List<(String, String)> extra = const []}) {
  final photo = _photo(v.photo);
  final p = c.client;
  String t(String k) => c.t(k);
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (photo != null) ...[
        pw.ClipRRect(
          horizontalRadius: 6,
          verticalRadius: 6,
          child: pw.Image(photo, width: 78, height: 78, fit: pw.BoxFit.cover),
        ),
        pw.SizedBox(width: 10),
      ],
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          _kv(t('pet'), v.name),
          _kv(t('species'), '${speciesName(v.species, t)} · ${v.breedOr(t)}'),
          if (v.sex != null) _kv(t('sex'), '${t('sex_${v.sex}')}${v.neutered ? ' · ${t('neutered')}' : ''}'),
          if (v.birthDate != null)
            _kv(t('birth_date'), '${app.date(v.birthDate!)} (${ageText(v.birthDate, null, c.lang)})'),
          if ((v.microchip ?? '').isNotEmpty) _kv(t('microchip'), v.microchip!),
        ]),
      ),
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (p != null) _kv(t('owner'), p.name),
          if ((p?.phone ?? '').isNotEmpty) _kv(t('phone'), p!.phone!),
          if (number != null) _kv(t('number'), number),
          _kv(t('date'), app.date(c.date)),
          for (final e in extra) _kv(e.$1, e.$2),
        ]),
      ),
    ]),
  );
}

pw.Widget _signLine(String label, {String? name}) =>
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (name != null && name.isNotEmpty) pw.Text(name, style: _bold),
      pw.SizedBox(height: name == null || name.isEmpty ? 30 : 16),
      pw.Container(width: 180, height: 0.8, color: PdfColors.grey600),
      pw.Text(label, style: _small),
    ]);

pw.Widget _stamp(PrintContext c) => pw.Container(
      width: 110,
      height: 70,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
      child: pw.Text(c.t('stamp'), style: _small),
    );

/// The service order on A4, signed by the owner at check-in: the pet, what
/// they asked for, the health check, the findings and the work. With
/// [estimate], the paper is the estimate the owner approves, line by line.
Future<Uint8List> jobCardPdf(Job j, {bool estimate = false}) async {
  final client = j.partyId == null ? null : await Db.party(j.partyId!);
  final v = await Db.pet(j.petId);
  final c = PrintContext(client, j.date);
  String t(String k) => c.t(k);
  final lines = j.items;
  final billed = estimate ? j.estimate : j.approvedTotal;
  final (tax, total) = app.applyTax(j.followUp && !estimate ? 0 : billed);
  final stateText = {'ok': t('insp_ok'), 'soon': t('insp_soon'), 'now': t('insp_now')};
  final stateColor = {
    'ok': const PdfColor.fromInt(0xFF2E7D32),
    'soon': const PdfColor.fromInt(0xFFEF6C00),
    'now': const PdfColor.fromInt(0xFFC62828),
  };
  final checked = [
    for (final p in inspectionPoints)
      if (j.inspection.containsKey(p)) p
  ];
  final extra = [
    (t('service_kind'), t('jk_${j.kind}')),
    if (j.weight > 0) (t('weight'), '${app.number(j.weight)} ${t('kg')}'),
    if (j.promisedAt != null) (t('ready_at'), app.dateTime(j.promisedAt!)),
  ];
  return _page(
    c,
    t(estimate ? 'estimate' : 'job_card'),
    number: j.ticket,
    box: v == null ? null : _petBox(c, v, number: j.ticket, extra: extra),
    extra: extra,
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 28),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(t(estimate ? 'estimate_approval' : 'authorise_work'), style: _small),
            pw.SizedBox(height: 6),
            _signLine(t('customer_signature')),
          ]),
        ),
        _stamp(c),
      ]),
    ),
    (title) => [
      if ((v?.allergies ?? '').isNotEmpty) _section(t('allergies'), v!.allergies!, color: _red),
      if ((v?.behavior ?? '').isNotEmpty) _section(t('behavior'), v!.behavior!),
      _section(t('complaint'), j.complaint ?? ''),
      if (j.isVet && (j.temp != null || j.heart != null || j.resp != null))
        _section(
            t('vitals'),
            [
              if (j.temp != null) '${t('temp')}: ${app.number(j.temp!)} °C',
              if (j.heart != null) '${t('heart_rate')}: ${j.heart}/min',
              if (j.resp != null) '${t('resp_rate')}: ${j.resp}/min',
              if (j.weight > 0) '${t('weight')}: ${app.number(j.weight)} ${t('kg')}',
            ].join('   ·   ')),
      if (!estimate && checked.isNotEmpty) ...[
        pw.Text(t('inspection'), style: _bold),
        pw.SizedBox(height: 4),
        pw.Wrap(spacing: 6, runSpacing: 4, children: [
          for (final p in checked)
            pw.Container(
              width: 120,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration:
                  pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(3)),
              child: pw.Row(children: [
                pw.Container(
                    width: 7,
                    height: 7,
                    decoration: pw.BoxDecoration(color: stateColor[j.inspection[p]], shape: pw.BoxShape.circle)),
                pw.SizedBox(width: 4),
                pw.Expanded(child: pw.Text(t('insp_$p'), style: const pw.TextStyle(fontSize: 8.5))),
                pw.Text(stateText[j.inspection[p]] ?? '',
                    style: pw.TextStyle(fontSize: 7.5, color: stateColor[j.inspection[p]])),
              ]),
            ),
        ]),
        pw.SizedBox(height: 8),
      ],
      if (!estimate && (j.bodyNotes ?? '').isNotEmpty) _section(t('body_notes'), j.bodyNotes!),
      if ((j.diagnosis ?? '').isNotEmpty) _section(t(j.isVet ? 'diagnosis' : 'findings'), j.diagnosis!),
      if (!estimate && (j.treatment ?? '').isNotEmpty) _section(t(j.isVet ? 'treatment' : 'groom_notes'), j.treatment!),
      if (!estimate && j.meds.isNotEmpty)
        _section(
            t('prescription'), [for (var i = 0; i < j.meds.length; i++) '${i + 1}. ${j.meds[i].line(t)}'].join('\n')),
      if (lines.isNotEmpty) ...[
        pw.Container(
          color: _accent,
          child: pw.Row(children: [
            _cell('#', flex: 1, style: _head),
            _cell(t('description'), flex: 7, style: _head),
            _cell(t('qty'), flex: 2, style: _head, num: true),
            _cell(t('unit_price'), flex: 3, style: _head, num: true),
            _cell(t('total'), flex: 3, style: _head, num: true),
            if (estimate) _cell(t('approve_short'), flex: 2, style: _head),
          ]),
        ),
        for (var i = 0; i < lines.length; i++)
          pw.Container(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _shade : null,
              border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
            ),
            child: pw.Row(children: [
              _cell('${i + 1}', flex: 1),
              _cell(
                  [
                    '${lines[i].name}${(lines[i].note ?? '').isEmpty ? '' : ' (${lines[i].note})'}',
                    '${c.t('kind_${lines[i].kind}')}${!estimate && !lines[i].approved ? ' · ${t('declined')}' : ''}',
                  ].join('\n'),
                  flex: 7),
              _cell(app.number(lines[i].qty), flex: 2, num: true),
              _cell(app.money(lines[i].price), flex: 3, num: true),
              _cell(app.money(lines[i].total), flex: 3, num: true),
              if (estimate) _cell('[   ]', flex: 2),
            ]),
          ),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          pw.Expanded(child: j.followUp && !estimate ? pw.Text(t('follow_up_note'), style: _bold) : pw.SizedBox()),
          pw.SizedBox(
            width: 230,
            child: pw.Column(children: [
              _total(
                  t('services'),
                  app.money(lines
                      .where((l) => l.kind == 'service' && (estimate || l.approved))
                      .fold(0.0, (a, l) => a + l.total))),
              _total(
                  t('products'),
                  app.money(lines
                      .where((l) => l.kind != 'service' && (estimate || l.approved))
                      .fold(0.0, (a, l) => a + l.total))),
              if (tax > 0) _total(t('tax'), app.money(tax)),
              pw.SizedBox(height: 4),
              _total(t(estimate ? 'estimate_total' : 'total'), app.money(total), strong: true),
            ]),
          ),
        ]),
      ],
      if (estimate)
        pw.Padding(padding: const pw.EdgeInsets.only(top: 10), child: pw.Text(t('estimate_terms'), style: _small)),
      if (!estimate && j.kind == 'grooming')
        pw.Padding(padding: const pw.EdgeInsets.only(top: 10), child: pw.Text(t('groom_terms'), style: _small)),
    ],
  );
}

Future<void> printJobCard(Job j, {bool estimate = false}) async =>
    previewPdf(await jobCardPdf(j, estimate: estimate), '${estimate ? 'estimate' : 'order'}-${j.ticket}',
        title: '${tr(estimate ? 'estimate' : 'job_card')} #${j.ticket}');

/// The vet's prescription on A5: the pet, the medicines and how to give them.
Future<Uint8List> prescriptionPdf(Job j) async {
  final client = j.partyId == null ? null : await Db.party(j.partyId!);
  final v = await Db.pet(j.petId);
  final c = PrintContext(client, j.date);
  String t(String k) => c.t(k);
  final vet = j.handlerId == null ? null : await Db.staffMember(j.handlerId);
  final vetName = vet?.name ?? (app.vetName.isNotEmpty ? app.vetName : '');
  final licence = (vet?.licence ?? '').isNotEmpty ? vet!.licence! : app.vetLicence;
  return _page(
    c,
    t('prescription'),
    format: PdfPageFormat.a5,
    number: j.ticket,
    box: v == null
        ? null
        : _petBox(c, v,
            number: j.ticket, extra: [if (j.weight > 0) (t('weight'), '${app.number(j.weight)} ${t('kg')}')]),
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 20),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
            child: _signLine('${t('vet_signature')}${licence.isEmpty ? '' : ' · ${t('licence')} $licence'}',
                name: vetName)),
        _stamp(c),
      ]),
    ),
    (title) => [
      if ((v?.allergies ?? '').isNotEmpty) _section(t('allergies'), v!.allergies!, color: _red),
      if ((j.diagnosis ?? '').isNotEmpty) _section(t('diagnosis'), j.diagnosis!),
      pw.Text('Rx', style: pw.TextStyle(font: title, fontSize: 22, color: _accent)),
      pw.SizedBox(height: 4),
      for (var i = 0; i < j.meds.length; i++)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 6),
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(color: i.isOdd ? _shade : null, borderRadius: pw.BorderRadius.circular(3)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('${i + 1}. ${j.meds[i].drug}', style: _bold),
            pw.Text(
                [
                  if ((j.meds[i].dose ?? '').isNotEmpty) '${t('dose')}: ${j.meds[i].dose}',
                  if ((j.meds[i].frequency ?? '').isNotEmpty) '${t('frequency')}: ${j.meds[i].frequency}',
                  if ((j.meds[i].duration ?? '').isNotEmpty) '${t('duration')}: ${j.meds[i].duration}',
                  if ((j.meds[i].route ?? '').isNotEmpty) t('route_${j.meds[i].route}'),
                ].join('   ·   '),
                style: _normal),
            if ((j.meds[i].note ?? '').isNotEmpty) pw.Text(j.meds[i].note!, style: _small),
          ]),
        ),
      if (j.nextDate != null) pw.Text('${t('recheck_on')}: ${app.date(j.nextDate!)}', style: _bold),
    ],
  );
}

Future<void> printPrescription(Job j) async =>
    previewPdf(await prescriptionPdf(j), 'prescription-${j.ticket}', title: tr('prescription'));

/// A table of vaccines or treatments for the passport and the record.
pw.Widget _vaccTable(PrintContext c, List<Vaccination> rows) {
  String t(String k) => c.t(k);
  if (rows.isEmpty)
    return pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8), child: pw.Text('-', style: _normal));
  return pw.Column(children: [
    pw.Container(
      color: _accent,
      child: pw.Row(children: [
        _cell(t('vaccine_name'), flex: 5, style: _head),
        _cell(t('batch_no'), flex: 3, style: _head),
        _cell(t('given_on'), flex: 3, style: _head),
        _cell(t('next_due'), flex: 3, style: _head),
        _cell(t('given_by'), flex: 4, style: _head),
      ]),
    ),
    for (var i = 0; i < rows.length; i++)
      pw.Container(
        decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null, border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
        child: pw.Row(children: [
          _cell('${rows[i].name}${(rows[i].maker ?? '').isEmpty ? '' : '\n${rows[i].maker}'}', flex: 5),
          _cell(rows[i].batch ?? '', flex: 3),
          _cell(app.date(rows[i].given), flex: 3),
          _cell(rows[i].nextDue == null ? '' : app.date(rows[i].nextDue!), flex: 3),
          _cell(rows[i].vet ?? '', flex: 4),
        ]),
      ),
    pw.SizedBox(height: 10),
  ]);
}

pw.Widget _band(String text, pw.Font title) => pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 6, bottom: 6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration:
          pw.BoxDecoration(color: _shade, border: const pw.Border(left: pw.BorderSide(color: _accent, width: 3))),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 13, color: _accent)),
    );

/// The pet passport: the owner, the pet and its photo, its microchip and
/// marks, rabies and other vaccinations, parasite treatments, health
/// certificates, and the issuing shop, with a QR code to check it.
Future<Uint8List> passportPdf(Pet v) async {
  final client = v.partyId == null ? null : await Db.party(v.partyId!);
  final c = PrintContext(client, DateTime.now());
  String t(String k) => c.t(k);
  final all = (await Db.vaccinations(v.id!)).reversed.toList();
  final rabies =
      all.where((x) => x.kind == 'vaccine' && RegExp('rabi|سعار|كلب', caseSensitive: false).hasMatch(x.name)).toList();
  final vaccines = all.where((x) => x.kind == 'vaccine' && !rabies.contains(x)).toList();
  final parasites = all.where((x) => x.kind == 'deworm' || x.kind == 'flea').toList();
  final certs = (await Db.certificates(petId: v.id))
      .where((x) => !x.voided && (x.kind == 'health' || x.kind == 'travel'))
      .toList();
  final photo = _photo(v.photo);
  final store = app.storeName.isEmpty ? t('app') : app.storeName;
  final qr = [
    'PASSPORT ${v.passportNo ?? ''}',
    v.name,
    if ((v.microchip ?? '').isNotEmpty) 'CHIP ${v.microchip}',
    if ((client?.phone ?? '').isNotEmpty) 'TEL ${client!.phone}',
    store,
  ].join('\n');
  return _page(
    c,
    t('pet_passport'),
    number: v.passportNo,
    box: pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _accent, width: 1.2), borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          width: 96,
          height: 112,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
          alignment: pw.Alignment.center,
          child: photo == null
              ? pw.Text(t('photo'), style: _small)
              : pw.Image(photo, width: 96, height: 112, fit: pw.BoxFit.cover),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _kv(t('passport_no'), v.passportNo ?? '-'),
            _kv(t('pet'), v.name),
            _kv(t('species'), speciesName(v.species, t)),
            _kv(t('breed'), v.breedOr(t)),
            if (v.sex != null) _kv(t('sex'), '${t('sex_${v.sex}')}${v.neutered ? ' · ${t('neutered')}' : ''}'),
            if (v.birthDate != null) _kv(t('birth_date'), app.date(v.birthDate!)),
            if ((v.color ?? '').isNotEmpty) _kv(t('color'), v.color!),
          ]),
        ),
        pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 84, height: 84, drawText: false),
      ]),
    ),
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 22),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('${t('issued_by')}: $store', style: _bold),
            pw.Text('${t('issued_on')}: ${app.date(DateTime.now())}', style: _small),
            pw.SizedBox(height: 8),
            _signLine(t('authorised_signature'), name: app.vetName),
          ]),
        ),
        _stamp(c),
      ]),
    ),
    (title) => [
      _band('I. ${t('pp_owner')}', title),
      pw.Wrap(spacing: 18, runSpacing: 2, children: [
        _kv(t('name'), client?.name ?? '-'),
        if ((client?.idNo ?? '').isNotEmpty) _kv(t('id_no'), client!.idNo!),
        if ((client?.phone ?? '').isNotEmpty) _kv(t('phone'), client!.phone!),
        if ((client?.email ?? '').isNotEmpty) _kv(t('email'), client!.email!),
        if ((client?.address ?? '').isNotEmpty) _kv(t('address'), client!.address!),
      ]),
      _band('II. ${t('pp_marking')}', title),
      pw.Wrap(spacing: 18, runSpacing: 2, children: [
        _kv(t('microchip'), (v.microchip ?? '').isEmpty ? '-' : v.microchip!),
        if (v.chipDate != null) _kv(t('chip_date'), app.date(v.chipDate!)),
        if ((v.chipSite ?? '').isNotEmpty) _kv(t('chip_site'), v.chipSite!),
        if ((v.tattoo ?? '').isNotEmpty) _kv(t('tattoo'), v.tattoo!),
        if ((v.tagNo ?? '').isNotEmpty) _kv(t('tag_no'), v.tagNo!),
        if ((v.registrationNo ?? '').isNotEmpty) _kv(t('registration_no'), v.registrationNo!),
        if ((v.markings ?? '').isNotEmpty) _kv(t('markings'), v.markings!),
      ]),
      _band('III. ${t('pp_rabies')}', title),
      _vaccTable(c, rabies),
      _band('IV. ${t('pp_vaccines')}', title),
      _vaccTable(c, vaccines),
      _band('V. ${t('pp_parasites')}', title),
      _vaccTable(c, parasites),
      _band('VI. ${t('pp_exams')}', title),
      if (certs.isEmpty) pw.Text('-', style: _normal),
      for (final x in certs)
        pw.Text(
            '• ${t('cert_${x.kind}')} ${x.no} · ${app.date(x.issued)}${(x.destination ?? '').isEmpty ? '' : ' · ${x.destination}'}${(x.issuer ?? '').isEmpty ? '' : ' · ${x.issuer}'}',
            style: _normal),
      if ((v.allergies ?? '').isNotEmpty) ...[
        pw.SizedBox(height: 8),
        _section(t('allergies'), v.allergies!, color: _red)
      ],
    ],
  );
}

Future<void> printPassport(Pet v) async =>
    previewPdf(await passportPdf(v), 'passport-${v.passportNo ?? v.id}', title: tr('pet_passport'));

/// The vaccination record on A4: every vaccine and treatment the pet had.
Future<Uint8List> vaccinationRecordPdf(Pet v) async {
  final client = v.partyId == null ? null : await Db.party(v.partyId!);
  final c = PrintContext(client, DateTime.now());
  String t(String k) => c.t(k);
  final all = (await Db.vaccinations(v.id!)).reversed.toList();
  return _page(
    c,
    t('vaccination_record'),
    box: _petBox(c, v),
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 24),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(child: _signLine(t('vet_signature'), name: app.vetName)),
        _stamp(c),
      ]),
    ),
    (title) => [
      for (final k in Vaccination.kinds)
        if (all.any((x) => x.kind == k)) ...[
          _band(t('vk_$k'), title),
          _vaccTable(c, all.where((x) => x.kind == k).toList()),
        ],
      if (all.isEmpty) pw.Text(t('no_vaccinations'), style: _normal),
    ],
  );
}

Future<void> printVaccinationRecord(Pet v) async =>
    previewPdf(await vaccinationRecordPdf(v), 'vaccinations-${v.id}', title: tr('vaccination_record'));

/// The pet's history on A4: every visit with what was found and done, and
/// every invoice.
Future<Uint8List> petHistoryPdf(Pet v) async {
  final client = v.partyId == null ? null : await Db.party(v.partyId!);
  final c = PrintContext(client, DateTime.now());
  String t(String k) => c.t(k);
  final jobs = <Job>[];
  for (final j in await Db.jobs(petId: v.id, limit: 500)) {
    if (j.voided) continue;
    final full = await Db.job(j.id);
    if (full != null) jobs.add(full);
  }
  final stays = (await Db.stays(petId: v.id)).where((s) => s.status != 'cancelled').toList();
  return _page(
    c,
    t('pet_history'),
    box: _petBox(c, v),
    signatures: pw.SizedBox(),
    (title) => [
      if (jobs.isEmpty && stays.isEmpty) pw.Text(t('nothing'), style: _normal),
      for (final j in jobs)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 8),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              pw.Text('${app.date(j.date)}  ·  ${t('jk_${j.kind}')} #${j.ticket}', style: _bold),
              pw.Spacer(),
              if (j.weight > 0) pw.Text('${app.number(j.weight)} ${t('kg')}', style: _bold),
            ]),
            if ((j.complaint ?? '').isNotEmpty) pw.Text('${t('complaint')}: ${j.complaint}', style: _normal),
            if ((j.diagnosis ?? '').isNotEmpty)
              pw.Text('${t(j.isVet ? 'diagnosis' : 'findings')}: ${j.diagnosis}', style: _normal),
            if ((j.treatment ?? '').isNotEmpty)
              pw.Text('${t(j.isVet ? 'treatment' : 'groom_notes')}: ${j.treatment}', style: _normal),
            for (final m in j.meds) pw.Text('Rx: ${m.line(t)}', style: _normal),
            for (final it in j.approvedItems)
              pw.Text('• ${it.name}${it.qty != 1 ? ' × ${app.number(it.qty)}' : ''}', style: _small),
          ]),
        ),
      for (final s in stays)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 8),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Text(
              '${t('boarding')}: ${app.date(s.checkIn)} - ${app.date(s.checkOut ?? s.checkOutPlan)} · ${s.nights()} ${t('nights')} · ${s.kennelName ?? ''}',
              style: _bold),
        ),
    ],
  );
}

Future<void> printPetHistory(Pet v) async =>
    previewPdf(await petHistoryPdf(v), 'history-${v.id}', title: tr('pet_history'));

/// The pet's ID card, credit card size (85.6 × 54 mm), front and back: the
/// photo, name and microchip, and on the back the owner's phone and a QR
/// code that finds the pet in the app and tells a finder who to call.
Future<Uint8List> petCardPdf(Pet v) async {
  final client = v.partyId == null ? null : await Db.party(v.partyId!);
  final lang = app.printLang;
  String t(String k) => app.tIn(lang, k);
  final font = await cairoFont();
  final title = await _titleFont(lang);
  final rtl = lang == 'ar';
  const format = PdfPageFormat(85.6 * PdfPageFormat.mm, 54 * PdfPageFormat.mm, marginAll: 0);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: t('id_card'));
  final photo = _photo(v.photo);
  final store = app.storeName.isEmpty ? t('app') : app.storeName;
  const small = pw.TextStyle(fontSize: 6.2, color: PdfColors.grey800);
  final value = pw.TextStyle(fontSize: 7.4, fontWeight: pw.FontWeight.bold);
  pw.Widget row(String k, String val) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 1.2),
        child: pw.Row(
            children: [pw.Text('$k: ', style: small), pw.Flexible(child: pw.Text(val, style: value, maxLines: 1))]),
      );
  pw.Widget frame(List<pw.Widget> children) => pw.Container(
        decoration: pw.BoxDecoration(
          gradient: const pw.LinearGradient(
              begin: pw.Alignment.topLeft,
              end: pw.Alignment.bottomRight,
              colors: [PdfColors.white, PdfColor.fromInt(0xFFE0F2F1)]),
          border: pw.Border.all(color: _accent, width: 1.2),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        padding: const pw.EdgeInsets.all(6),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
      );
  doc.addPage(pw.Page(
    pageFormat: format,
    textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    build: (_) => frame([
      pw.Row(children: [
        pw.Expanded(child: pw.Text(store, style: pw.TextStyle(font: title, fontSize: 9, color: _accent), maxLines: 1)),
        pw.Text(t('pet_id_card'), style: const pw.TextStyle(fontSize: 6.5, color: _gold)),
      ]),
      pw.SizedBox(height: 3),
      pw.Expanded(
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            width: 52,
            height: 62,
            alignment: pw.Alignment.center,
            decoration:
                pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
            child: photo == null
                ? pw.Text(t('photo'), style: small)
                : pw.Image(photo, width: 52, height: 62, fit: pw.BoxFit.cover),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(v.name, style: pw.TextStyle(font: title, fontSize: 12), maxLines: 1),
              row(t('species'), '${speciesName(v.species, t)} · ${v.breedOr(t)}'),
              if (v.sex != null) row(t('sex'), t('sex_${v.sex}')),
              if (v.birthDate != null) row(t('birth_date'), app.date(v.birthDate!)),
              if ((v.color ?? '').isNotEmpty) row(t('color'), v.color!),
              row(t('microchip'), (v.microchip ?? '').isEmpty ? '-' : v.microchip!),
              if ((v.passportNo ?? '').isNotEmpty) row(t('passport_no'), v.passportNo!),
            ]),
          ),
        ]),
      ),
    ]),
  ));
  final qr = [
    'PET${v.id}',
    v.name,
    if ((v.microchip ?? '').isNotEmpty) 'CHIP ${v.microchip}',
    if ((client?.phone ?? '').isNotEmpty) 'OWNER ${client!.phone}',
    if (app.storePhone.isNotEmpty) 'SHOP ${app.storePhone}',
  ].join('\n');
  doc.addPage(pw.Page(
    pageFormat: format,
    textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    build: (_) => frame([
      pw.Expanded(
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  pw.Text(t('if_found'), style: pw.TextStyle(font: title, fontSize: 9, color: _red)),
                  pw.SizedBox(height: 3),
                  if (client != null) row(t('owner'), client.name),
                  if ((client?.phone ?? '').isNotEmpty) row(t('phone'), client!.phone!),
                  pw.SizedBox(height: 3),
                  row(t('shop'), store),
                  if (app.storePhone.isNotEmpty) row(t('phone'), app.storePhone),
                  if ((v.allergies ?? '').isNotEmpty)
                    pw.Text('${t('allergies')}: ${v.allergies}',
                        style: const pw.TextStyle(fontSize: 6.5, color: _red), maxLines: 2),
                ]),
          ),
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 70, height: 70, drawText: false),
        ]),
      ),
    ]),
  ));
  return doc.save();
}

Future<void> printPetCard(Pet v) async => previewPdf(await petCardPdf(v), 'pet-card-${v.id}', title: tr('id_card'));

/// A boarding pet's care card on A5, for its kennel door: the pet and its
/// photo, the owner and emergency phones, feeding, medicines, allergies and
/// a tick sheet for each day of the stay.
Future<Uint8List> stayCardPdf(Stay s, Pet? v) async {
  final client = s.partyId == null ? null : await Db.party(s.partyId!);
  final c = PrintContext(client, s.checkIn);
  String t(String k) => c.t(k);
  final days = s.nights();
  final from = DateTime(s.checkIn.year, s.checkIn.month, s.checkIn.day);
  final checks = ['fed', 'walk', 'meds', 'potty'];
  return _page(
    c,
    '${t('care_card')} · ${s.kennelName ?? ''}',
    format: PdfPageFormat.a5,
    box: v == null
        ? null
        : _petBox(c, v, extra: [
            (t('check_in'), app.dateTime(s.checkIn)),
            (t('check_out_plan'), app.dateTime(s.checkOutPlan)),
          ]),
    signatures: pw.SizedBox(),
    (title) => [
      if ((v?.allergies ?? s.petAllergies ?? '').isNotEmpty)
        _section(t('allergies'), v?.allergies ?? s.petAllergies!, color: _red),
      _section(t('feeding'), s.feeding ?? ''),
      if ((s.medication ?? '').isNotEmpty)
        _section(t('medication'), s.medication!, color: const PdfColor.fromInt(0xFF6A1B9A)),
      if ((v?.behavior ?? '').isNotEmpty) _section(t('behavior'), v!.behavior!),
      if ((s.belongings ?? '').isNotEmpty) _section(t('belongings'), s.belongings!),
      _section(
          t('emergency_contact'),
          [
            if ((s.emergencyName ?? '').isNotEmpty) '${s.emergencyName} ${s.emergencyPhone ?? ''}',
            '${client?.name ?? ''} ${client?.phone ?? ''}'
          ].join('\n')),
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(t('date'), flex: 3, style: _head),
          for (final k in checks) _cell(t('log_$k'), flex: 2, style: _head),
        ]),
      ),
      for (var i = 0; i < days && i < 21; i++)
        pw.Container(
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
          child: pw.Row(children: [
            _cell(app.date(from.add(Duration(days: i))), flex: 3),
            for (final _ in checks)
              pw.Expanded(
                flex: 2,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
                    for (var n = 0; n < 2; n++)
                      pw.Container(
                        width: 11,
                        height: 11,
                        margin: const pw.EdgeInsets.symmetric(horizontal: 3),
                        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 0.7)),
                      ),
                  ]),
                ),
              ),
          ]),
        ),
    ],
  );
}

Future<void> printStayCard(Stay s, Pet? v) async =>
    previewPdf(await stayCardPdf(s, v), 'care-card-${s.id}', title: tr('care_card'));

/// A certificate on A4 inside a double border: its kind and number, the
/// pet and its photo, the owner (and the new owner for a sale or an
/// adoption), what it certifies, the dates, signatures and a QR code.
Future<Uint8List> certificatePdf(Certificate cert, Pet v) async {
  final client = cert.partyId == null ? null : await Db.party(cert.partyId!);
  final newOwner = cert.newOwnerId == null ? null : await Db.party(cert.newOwnerId!);
  final lang = app.printLang;
  final c = PrintContext(client, cert.issued, lang: lang);
  String t(String k) => c.t(k);
  final font = await cairoFont();
  final title = await _titleFont(lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: t('cert_${cert.kind}'));
  final photo = _photo(v.photo);
  final logo = logoImage();
  final store = app.storeName.isEmpty ? t('app') : app.storeName;
  final vacc = cert.kind == 'vaccination' || cert.kind == 'travel'
      ? (await Db.vaccinations(v.id!)).reversed.toList()
      : <Vaccination>[];
  final qr = [
    'CERT ${cert.no}',
    t('cert_${cert.kind}'),
    v.name,
    if ((v.microchip ?? '').isNotEmpty) 'CHIP ${v.microchip}',
    app.date(cert.issued),
    if (cert.validUntil != null) '- ${app.date(cert.validUntil!)}',
    store,
  ].join('\n');
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(22),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    build: (_) => pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _gold, width: 3)),
      padding: const pw.EdgeInsets.all(4),
      child: pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _accent, width: 1)),
        padding: const pw.EdgeInsets.fromLTRB(24, 18, 24, 18),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(store, style: pw.TextStyle(font: title, fontSize: 16, color: _accent)),
                if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
                if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
                if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
              ]),
            ),
            if (logo != null) pw.Image(logo, height: 56, width: 100, fit: pw.BoxFit.contain),
          ]),
          pw.SizedBox(height: 14),
          pw.Center(
              child: pw.Text(t('cert_${cert.kind}'), style: pw.TextStyle(font: title, fontSize: 26, color: _accent))),
          pw.Center(child: pw.Text('${t('number')}: ${cert.no}', style: _bold.copyWith(color: _gold))),
          if (cert.voided)
            pw.Center(child: pw.Text(t('voided'), style: pw.TextStyle(font: title, fontSize: 20, color: _red))),
          pw.SizedBox(height: 14),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (photo != null) ...[
              pw.ClipRRect(
                  horizontalRadius: 6,
                  verticalRadius: 6,
                  child: pw.Image(photo, width: 100, height: 100, fit: pw.BoxFit.cover)),
              pw.SizedBox(width: 14),
            ],
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                _kv(t('pet'), v.name),
                _kv(t('species'), '${speciesName(v.species, t)} · ${v.breedOr(t)}'),
                if (v.sex != null) _kv(t('sex'), '${t('sex_${v.sex}')}${v.neutered ? ' · ${t('neutered')}' : ''}'),
                if (v.birthDate != null)
                  _kv(t('birth_date'), '${app.date(v.birthDate!)} (${ageText(v.birthDate, cert.issued, lang)})'),
                if ((v.color ?? '').isNotEmpty) _kv(t('color'), v.color!),
                _kv(t('microchip'), (v.microchip ?? '').isEmpty ? '-' : v.microchip!),
                if (cert.kind == 'microchip' && v.chipDate != null) _kv(t('chip_date'), app.date(v.chipDate!)),
                if (cert.kind == 'microchip' && (v.chipSite ?? '').isNotEmpty) _kv(t('chip_site'), v.chipSite!),
                if ((v.passportNo ?? '').isNotEmpty) _kv(t('passport_no'), v.passportNo!),
                if ((v.registrationNo ?? '').isNotEmpty) _kv(t('registration_no'), v.registrationNo!),
              ]),
            ),
            pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 80, height: 80, drawText: false),
          ]),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
            child: pw.Row(children: [
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(t(newOwner == null ? 'owner' : 'previous_owner'), style: _small),
                  pw.Text(client?.name ?? store, style: _bold),
                  if ((client?.idNo ?? '').isNotEmpty) pw.Text('${t('id_no')}: ${client!.idNo}', style: _small),
                  if ((client?.phone ?? '').isNotEmpty) pw.Text(client!.phone!, style: _small),
                ]),
              ),
              if (newOwner != null)
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(t('new_owner'), style: _small),
                    pw.Text(newOwner.name, style: _bold),
                    if ((newOwner.idNo ?? '').isNotEmpty) pw.Text('${t('id_no')}: ${newOwner.idNo}', style: _small),
                    if ((newOwner.phone ?? '').isNotEmpty) pw.Text(newOwner.phone!, style: _small),
                  ]),
                ),
            ]),
          ),
          pw.SizedBox(height: 12),
          if ((cert.destination ?? '').isNotEmpty) _kv(t('destination'), cert.destination!),
          pw.Text(t('cert_intro_${cert.kind}'), style: _normal),
          pw.SizedBox(height: 6),
          if ((cert.findings ?? '').isNotEmpty) pw.Text(cert.findings!, style: _normal.copyWith(fontSize: 11)),
          if (vacc.isNotEmpty) ...[pw.SizedBox(height: 8), _vaccTable(c, vacc.take(8).toList())],
          if ((cert.note ?? '').isNotEmpty)
            pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(cert.note!, style: _small)),
          pw.Spacer(),
          pw.Row(children: [
            _kv(t('issued_on'), app.date(cert.issued)),
            pw.SizedBox(width: 24),
            if (cert.validUntil != null) _kv(t('valid_until'), app.date(cert.validUntil!)),
          ]),
          pw.SizedBox(height: 18),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Expanded(child: _signLine(t('authorised_signature'), name: cert.issuer)),
            if (newOwner != null) pw.Expanded(child: _signLine(t('new_owner_signature'))),
            _stamp(c),
          ]),
        ]),
      ),
    ),
  ));
  return doc.save();
}

Future<void> printCertificate(Certificate c, Pet v) async =>
    previewPdf(await certificatePdf(c, v), 'certificate-${c.no}', title: tr('cert_${c.kind}'));

Future<void> shareCertificate(Certificate c, Pet v) async =>
    sharePdf(await certificatePdf(c, v), 'certificate-${c.no}');
