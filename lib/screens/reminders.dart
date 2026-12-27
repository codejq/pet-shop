import 'package:flutter/material.dart';

import '../app_state.dart';
import '../booking.dart';
import '../care.dart';
import '../db.dart';
import '../models.dart';
import '../send.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'boarding.dart';
import 'pets.dart';

/// The message templates the shop can change in Settings, in the order shown.
const messageKeys = [
  'received_msg',
  'estimate_msg',
  'ready_msg',
  'thanks_msg',
  'booking_msg',
  'remind_msg',
  'vaccine_due_msg',
  'groom_due_msg',
  'birthday_msg',
  'boarding_in_msg',
  'boarding_update_msg',
  'boarding_out_msg',
];

const messageIcons = {
  'received_msg': Icons.login_rounded,
  'estimate_msg': Icons.request_quote_rounded,
  'ready_msg': Icons.done_all_rounded,
  'thanks_msg': Icons.favorite_rounded,
  'booking_msg': Icons.mark_email_read_rounded,
  'remind_msg': Icons.notifications_active_rounded,
  'vaccine_due_msg': Icons.vaccines_rounded,
  'groom_due_msg': Icons.content_cut_rounded,
  'birthday_msg': Icons.cake_rounded,
  'boarding_in_msg': Icons.night_shelter_rounded,
  'boarding_update_msg': Icons.photo_camera_back_rounded,
  'boarding_out_msg': Icons.home_rounded,
};

/// Everyone to contact today: vaccines and treatments due, tomorrow's
/// bookings, grooming due, birthdays and pets going home from boarding,
/// each one tap from a WhatsApp, SMS or email message. Below, every
/// message sent.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> with SingleTickerProviderStateMixin {
  late final _tc = TabController(length: 2, vsync: this);
  List<Vaccination> _vacc = [];
  List<Appointment> _appts = [];
  List<Pet> _groom = [];
  List<Pet> _birthdays = [];
  List<Stay> _leaving = [];
  List<MessageLog> _log = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final vacc = await Db.vaccinesDue(by: today.add(Duration(days: app.remindDays + 1)));
    final appts = (await Db.appointments(now, today.add(const Duration(days: 2)))).where((a) => a.open).toList();
    final groom = await Db.petsDue(by: today.add(const Duration(days: 4)));
    final birthdays = await Db.birthdays(days: 7);
    final leaving = (await Db.stays(statuses: ['in']))
        .where((s) => !s.checkOutPlan.isAfter(today.add(const Duration(days: 1))))
        .toList();
    final log = await Db.messages(limit: 300);
    if (mounted) {
      setState(() {
        _vacc = vacc;
        _appts = appts;
        _groom = groom;
        _birthdays = birthdays;
        _leaving = leaving;
        _log = log;
        _loaded = true;
      });
    }
  }

  Future<Party?> _owner(int? id) async => id == null ? null : Db.party(id);

  Widget _row({
    required Widget leading,
    required String title,
    required String subtitle,
    required bool done,
    required Future<void> Function() onSend,
    VoidCallback? onTap,
  }) =>
      Card(
        color: done ? null : Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
        child: ListTile(
          leading: leading,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          onTap: onTap,
          trailing: IconButton.filledTonal(
            tooltip: tr('send_reminder'),
            icon: Icon(done ? Icons.done_all_rounded : Icons.send_rounded, color: done ? Colors.green.shade700 : null),
            onPressed: () async {
              await onSend();
              _load();
            },
          ),
        ),
      );

  List<Widget> _today() {
    final cs = Theme.of(context).colorScheme;
    final none = _vacc.isEmpty && _appts.isEmpty && _groom.isEmpty && _birthdays.isEmpty && _leaving.isEmpty;
    if (none)
      return [
        Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Empty(icon: Icons.mark_chat_read_rounded, message: tr('no_reminders')))
      ];
    return [
      if (_vacc.isNotEmpty) SectionTitle('${tr('vaccines_due')} (${_vacc.length})'),
      for (final x in _vacc)
        _row(
          leading: CircleAvatar(
            backgroundColor: const Color(0xFF8E24AA).withValues(alpha: 0.12),
            child: Icon(vaccIcons[x.kind], color: const Color(0xFF8E24AA)),
          ),
          title: '${x.petName ?? ''} · ${x.name}',
          subtitle: [
            '${tr('due')}: ${app.date(x.nextDue!)}${x.due() ? '  (${tr('overdue')})' : ''}',
            x.partyName ?? '',
            x.partyPhone ?? '',
          ].where((s) => s.isNotEmpty).join('  ·  '),
          done: x.reminded,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: x.petId))),
          onSend: () async {
            final o = await _owner(x.partyId);
            if (!mounted) return;
            final ch = await sendTo(context,
                phone: x.partyPhone ?? '',
                email: o?.email,
                text: vaccineDueMessage(x),
                topic: 'vaccine',
                partyId: x.partyId,
                petId: x.petId);
            if (ch != null) await Db.setVaccinationReminded(x.id!);
          },
        ),
      if (_appts.isNotEmpty) SectionTitle('${tr('upcoming_bookings')} (${_appts.length})'),
      for (final a in _appts)
        _row(
          leading: CircleAvatar(child: Icon(appointmentIcons[a.kind])),
          title: '${a.name}${(a.petName ?? '').isEmpty ? '' : ' · ${a.petName}'}',
          subtitle: '${tr('ak_${a.kind}')}  ·  ${app.date(a.start)} ${timeText(a.start)}',
          done: a.reminded,
          onSend: () async {
            final ch = await sendTo(context,
                phone: a.phone ?? '',
                email: a.email,
                text: bookingMessage(a, reminder: true),
                topic: 'appointment',
                partyId: a.partyId,
                petId: a.petId,
                subject: bookingSubject(a));
            if (ch != null) await Db.setAppointment(a.id!, {'reminded': 1});
          },
        ),
      if (_leaving.isNotEmpty) SectionTitle('${tr('leaving_boarding')} (${_leaving.length})'),
      for (final s in _leaving)
        _row(
          leading: PetAvatar(photo: s.petPhoto, species: s.petSpecies),
          title: '${s.petName ?? ''} · ${s.kennelName ?? ''}',
          subtitle: '${tr('check_out_plan')}: ${app.dateTime(s.checkOutPlan)}  ·  ${s.partyName ?? ''}',
          done: false,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StayScreen(id: s.id!))),
          onSend: () async {
            final o = await _owner(s.partyId);
            if (!mounted) return;
            await sendTo(context,
                phone: s.partyPhone ?? '',
                email: o?.email,
                text: stayMessage(s, key: 'boarding_out_msg'),
                topic: 'boarding',
                partyId: s.partyId,
                petId: s.petId);
          },
        ),
      if (_groom.isNotEmpty) SectionTitle('${tr('groom_due')} (${_groom.length})'),
      for (final v in _groom)
        _row(
          leading: PetAvatar(photo: v.photo, species: v.species),
          title: v.name,
          subtitle: '${tr('next_visit')}: ${app.date(v.nextDate!)}  ·  ${v.partyName ?? ''}',
          done: false,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: v.id!))),
          onSend: () async {
            final o = await _owner(v.partyId);
            if (!mounted) return;
            await sendTo(context,
                phone: v.partyPhone ?? '',
                email: o?.email,
                text: petDueMessage(v),
                topic: 'grooming',
                partyId: v.partyId,
                petId: v.id);
          },
        ),
      if (_birthdays.isNotEmpty) SectionTitle('${tr('birthdays')} (${_birthdays.length})'),
      for (final v in _birthdays)
        _row(
          leading: CircleAvatar(backgroundColor: cs.tertiaryContainer, child: const Icon(Icons.cake_rounded)),
          title: v.name,
          subtitle:
              '${app.date(DateTime(DateTime.now().year, v.birthDate!.month, v.birthDate!.day))}  ·  ${v.partyName ?? ''}',
          done: false,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PetScreen(id: v.id!))),
          onSend: () async {
            final o = await _owner(v.partyId);
            if (!mounted) return;
            await sendTo(context,
                phone: v.partyPhone ?? '',
                email: o?.email,
                text: birthdayMessage(v),
                topic: 'birthday',
                partyId: v.partyId,
                petId: v.id);
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('reminders')),
        bottom: TabBar(
          controller: _tc,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [Tab(text: tr('to_contact')), Tab(text: '${tr('sent_messages')} (${_log.length})')],
        ),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(controller: _tc, children: [
              RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 32), children: _today()),
              ),
              _log.isEmpty
                  ? Empty(icon: Icons.forum_rounded, message: tr('no_messages'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 32),
                      itemCount: _log.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final m = _log[i];
                        return ListTile(
                          leading: Icon(channelIcons[m.channel],
                              color: m.channel == 'whatsapp' ? const Color(0xFF25D366) : cs.primary),
                          title: Text(m.partyName ?? m.to, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: Text(app.dateTime(m.at), style: TextStyle(fontSize: 11, color: cs.outline)),
                        );
                      },
                    ),
            ]),
    );
  }
}
