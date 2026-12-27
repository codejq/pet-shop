import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mailer/mailer.dart' as m;
import 'package:mailer/smtp_server.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'save_file.dart';
import 'widgets.dart';

const _secure = FlutterSecureStorage();
const _smtpPasswordKey = 'smtp_password';

Future<String?> smtpPassword() => _secure.read(key: _smtpPasswordKey);
Future<void> setSmtpPassword(String v) => _secure.write(key: _smtpPasswordKey, value: v);

bool get _desktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// The PDF format last chosen for sending: 'a4' or 'receipt'.
bool get sendA4 => app.get('send_format', 'receipt') == 'a4';

Future<File> _invoiceFile(Sale s, bool a4) async {
  final f = File(p.join((await getTemporaryDirectory()).path, 'invoice-${s.id}${a4 ? '-a4' : ''}.pdf'));
  return f.writeAsBytes(a4 ? await invoiceA4Pdf(s) : await receiptPdf(s));
}

String invoiceSummary(Sale s) {
  final store = app.storeName.isEmpty ? tr('app') : app.storeName;
  return [
    '$store - ${tr('invoice')} #${s.ticket}',
    app.dateTime(s.date),
    if ((s.petName ?? '').isNotEmpty) '${tr('pet')}: ${s.petName}',
    '${tr('total')}: ${app.money(s.total)}',
    if (s.due > 0.004) '${tr('due')}: ${app.money(s.due)}',
  ].join('\n');
}

/// Android share sheet with the PDF: WhatsApp, Gmail, Telegram, Drive, ...
/// On a computer the PDF is saved where the user chooses, then opened.
Future<void> shareInvoice(Sale s, {bool? a4}) async {
  final f = await _invoiceFile(s, a4 ?? sendA4);
  if (_desktop) {
    final target = await saveBytesAs(p.basename(f.path), await f.readAsBytes());
    if (target != null) await launchUrl(Uri.file(target));
    return;
  }
  await SharePlus.instance.share(ShareParams(
    files: [XFile(f.path, mimeType: 'application/pdf')],
    text: invoiceSummary(s),
    subject: '${tr('invoice')} #${s.id}',
  ));
}

/// Digits only, with the country's dialling code when the number is local.
String waNumber(String phone) {
  var d = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) return d.substring(1);
  if (d.startsWith('00')) return d.substring(2);
  const codes = {
    'SA': '966',
    'EG': '20',
    'AE': '971',
    'KW': '965',
    'QA': '974',
    'BH': '973',
    'OM': '968',
    'JO': '962',
    'YE': '967',
    'IQ': '964',
    'MA': '212',
    'DZ': '213',
    'TN': '216',
    'US': '1',
    'GB': '44',
    'ES': '34',
    'FR': '33',
    'IT': '39',
    'CN': '86'
  };
  final cc = codes[app.country];
  if (cc != null && d.startsWith('0')) d = cc + d.substring(1);
  return d;
}

/// Opens the customer's WhatsApp chat with the invoice summary as text.
Future<bool> whatsappText(String phone, Sale s) async {
  final ok = await whatsapp(phone, invoiceSummary(s));
  if (ok) {
    await Db.logMessage(MessageLog(
        at: DateTime.now(),
        partyId: s.partyId,
        petId: s.petId,
        channel: 'whatsapp',
        topic: 'invoice',
        to: phone,
        text: invoiceSummary(s)));
  }
  return ok;
}

/// Opens the phone's messages app with [text] ready to send to [phone].
Future<bool> sms(String phone, String text) => launchUrl(
      Uri.parse('sms:${phone.replaceAll(RegExp(r'[^0-9+]'), '')}?body=${Uri.encodeComponent(text)}'),
      mode: LaunchMode.externalApplication,
    );

/// Opens the email app with [text] ready to send to [to].
Future<bool> mailto(String to, String subject, String text) => launchUrl(
      Uri.parse('mailto:$to?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(text)}'),
      mode: LaunchMode.externalApplication,
    );

const channelIcons = {
  'whatsapp': Icons.chat_rounded,
  'sms': Icons.sms_rounded,
  'email': Icons.alternate_email_rounded,
};

/// A sheet to send [text] to a customer: edit the words, then WhatsApp, a
/// text message (SMS) or an email (by the shop's SMTP server when it is
/// set, otherwise the email app). Each message is kept on the customer's
/// file. Returns the channel used, or null.
Future<String?> sendTo(
  BuildContext context, {
  required String phone,
  required String text,
  String? email,
  String topic = 'other',
  int? partyId,
  int? petId,
  String? subject,
}) async {
  final c = TextEditingController(text: text);
  final store = app.storeName.isEmpty ? tr('app') : app.storeName;
  final channel = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('send_message'), style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            Text([if (phone.isNotEmpty) phone, if ((email ?? '').isNotEmpty) email!].join('  ·  '),
                style: TextStyle(color: Theme.of(ctx).colorScheme.outline)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              minLines: 4,
              maxLines: 10,
              autofocus: text.isEmpty,
              decoration: InputDecoration(hintText: tr('message_hint')),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                onPressed: phone.isEmpty ? null : () => Navigator.pop(ctx, 'whatsapp'),
                icon: const Icon(Icons.chat_rounded),
                label: Text(tr('whatsapp')),
              ),
              FilledButton.tonalIcon(
                onPressed: phone.isEmpty ? null : () => Navigator.pop(ctx, 'sms'),
                icon: const Icon(Icons.sms_rounded),
                label: Text(tr('sms')),
              ),
              FilledButton.tonalIcon(
                onPressed: (email ?? '').isEmpty ? null : () => Navigator.pop(ctx, 'email'),
                icon: const Icon(Icons.alternate_email_rounded),
                label: Text(tr('email')),
              ),
              IconButton(
                tooltip: tr('copy'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: c.text));
                  Navigator.pop(ctx);
                  toast(context, tr('copied'));
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ]),
          ]),
        ),
      ),
    ),
  );
  if (channel == null || c.text.trim().isEmpty) return null;
  final body = c.text.trim();
  var ok = false;
  try {
    switch (channel) {
      case 'whatsapp':
        ok = await whatsapp(phone, body);
      case 'sms':
        ok = await sms(phone, body);
      case 'email':
        final subj = subject ?? store;
        if (smtpConfigured) {
          if (context.mounted) toast(context, tr('sending'));
          await smtpSend(to: email!, subject: subj, body: body);
          ok = true;
          if (context.mounted) toast(context, tr('sent'));
        } else {
          ok = await mailto(email!, subj, body);
        }
    }
  } catch (e) {
    if (context.mounted) toast(context, '${tr('send_failed')}: $e');
    return null;
  }
  if (!ok) return null;
  await Db.logMessage(MessageLog(
      at: DateTime.now(),
      partyId: partyId,
      petId: petId,
      channel: channel,
      topic: topic,
      to: channel == 'email' ? email! : phone,
      text: body));
  return channel;
}

/// Opens a WhatsApp chat with [phone], [text] ready to send.
Future<bool> whatsapp(String phone, String text) => launchUrl(
      Uri.parse('https://wa.me/${waNumber(phone)}?text=${Uri.encodeComponent(text)}'),
      mode: LaunchMode.externalApplication,
    );

bool get smtpConfigured => app.get('smtp_host').isNotEmpty && app.get('smtp_user').isNotEmpty;

/// Sends [file] by SMTP using the settings; throws on failure.
Future<void> smtpSend({required String to, required String subject, required String body, File? file}) async {
  final host = app.get('smtp_host');
  final port = int.tryParse(app.get('smtp_port')) ?? 465;
  final user = app.get('smtp_user');
  final pass = await smtpPassword() ?? '';
  final security = app.get('smtp_security', 'ssl');
  final server = SmtpServer(
    host,
    port: port,
    ssl: security == 'ssl',
    allowInsecure: security == 'none',
    username: user,
    password: pass,
  );
  final from = app.get('smtp_from_name', app.storeName);
  final msg = m.Message()
    ..from = m.Address(user, from.isEmpty ? null : from)
    ..recipients.add(to)
    ..subject = subject
    ..text = body;
  if (file != null) msg.attachments = [m.FileAttachment(file, contentType: 'application/pdf')];
  await m.send(msg, server, timeout: const Duration(seconds: 30));
}

/// Bottom sheet with every way to send an invoice.
Future<void> showSendSheet(BuildContext context, Sale s) async {
  final customer = s.partyId == null ? null : await Db.party(s.partyId!);
  if (!context.mounted) return;
  final phone = customer?.phone ?? '';
  final email = customer?.email ?? '';
  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(
          builder: (ctx, setSheet) => Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(children: [
                    Expanded(child: Text(tr('pdf_format'))),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                            value: false, icon: const Icon(Icons.receipt_long_rounded), label: Text(tr('receipt_pdf'))),
                        ButtonSegment(
                            value: true, icon: const Icon(Icons.description_rounded), label: Text(tr('a4_invoice'))),
                      ],
                      selected: {sendA4},
                      showSelectedIcon: false,
                      onSelectionChanged: (v) async {
                        await app.set('send_format', v.first ? 'a4' : 'receipt');
                        setSheet(() {});
                      },
                    ),
                  ]),
                ),
                ListTile(
                  leading: Icon(_desktop ? Icons.save_alt_rounded : Icons.share_rounded),
                  title: Text(tr(_desktop ? 'save_pdf' : 'send_pdf')),
                  subtitle: _desktop ? null : Text(tr('send_pdf_hint')),
                  onTap: () {
                    Navigator.pop(ctx);
                    shareInvoice(s);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                  title: Text(tr('whatsapp_chat')),
                  subtitle: Text(phone.isEmpty ? tr('no_phone') : phone),
                  enabled: phone.isNotEmpty,
                  onTap: () {
                    Navigator.pop(ctx);
                    whatsappText(phone, s);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.alternate_email_rounded),
                  title: Text(tr('email_smtp')),
                  subtitle: Text(!smtpConfigured ? tr('smtp_not_set') : (email.isEmpty ? tr('no_email') : email)),
                  enabled: smtpConfigured,
                  onTap: () async {
                    Navigator.pop(ctx);
                    final to = await askEmail(context, email);
                    if (to == null || !context.mounted) return;
                    toast(context, tr('sending'));
                    try {
                      await smtpSend(
                        to: to,
                        subject: '${app.storeName.isEmpty ? tr('app') : app.storeName} - ${tr('invoice')} #${s.id}',
                        body: invoiceSummary(s),
                        file: await _invoiceFile(s, sendA4),
                      );
                      if (context.mounted) toast(context, tr('sent'));
                    } catch (e) {
                      if (context.mounted) toast(context, '${tr('send_failed')}: $e');
                    }
                  },
                ),
              ])),
    ),
  );
}

Future<String?> askEmail(BuildContext context, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('email')),
      content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.emailAddress),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text.trim().contains('@') ? c.text.trim() : null),
          child: Text(tr('send')),
        ),
      ],
    ),
  );
}
