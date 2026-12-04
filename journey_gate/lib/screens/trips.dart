import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../main.dart';
import '../widgets/common.dart';
import 'checkout.dart';

class TripsTab extends StatefulWidget {
  const TripsTab({super.key});
  @override
  State<TripsTab> createState() => _TripsTabState();
}

class _TripsTabState extends State<TripsTab> {
  int type = 0, bucket = 0;
  static const _types = ['flight', 'hotel', 'visa', 'esim'];
  static const _buckets = ['active', 'past', 'canceled'];

  @override
  void initState() {
    super.initState();
    // Refresh booking statuses whenever the user opens this tab.
    shellTab.addListener(_onTab);
  }

  void _onTab() {
    if (shellTab.value == 1) app.sync();
  }

  @override
  void dispose() {
    shellTab.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final types = [
      (Icons.flight_rounded, t('طيران', 'Flights')),
      (Icons.hotel_rounded, t('فنادق', 'Hotels')),
      (Icons.badge_rounded, t('فيزا', 'Visa')),
      (Icons.sim_card_rounded, 'eSIM'),
    ];
    final buckets = [
      t('نشطة', 'Active'),
      t('سابقة', 'Past'),
      t('ملغاة', 'Canceled')
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('رحلاتي', 'My Trips'))),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final list = app.bookings
              .where(
                  (b) => b.type == _types[type] && b.bucket == _buckets[bucket])
              .toList();
          return Column(children: [
            Container(
              color: Colors.white,
              child: Row(children: [
                for (var i = 0; i < types.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => type = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(
                                    width: 3,
                                    color: i == type ? C.gold : C.line))),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(types[i].$1,
                                  size: 18, color: i == type ? C.navy : C.muted),
                              const SizedBox(width: 5),
                              Text(types[i].$2,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: i == type
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: i == type ? C.navy : C.muted)),
                            ]),
                      ),
                    ),
                  )
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Pills(
                    labels: buckets,
                    selected: bucket,
                    onSelect: (i) => setState(() => bucket = i)),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? EmptyState(
                      icon: Icons.luggage_rounded,
                      title: t('لا توجد حجوزات بعد', 'There are no records yet'),
                      subtitle: t('ستظهر حجوزاتك هنا بعد إتمامها',
                          'Your bookings will appear here once made'),
                      action: bucket == 0 ? t('ابدأ البحث', 'Start searching') : null,
                      onAction: () => shellTab.value = 0,
                    )
                  : RefreshIndicator(
                    onRefresh: app.sync,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => _card(list[i], types[type].$1),
                    ),
                  ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _card(Booking b, IconData icon) => AppCard(
        onTap: () => _details(b),
        child: Column(children: [
          Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                  color: C.blueSoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: C.navy),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(b.subtitle,
                        style: const TextStyle(fontSize: 12.5, color: C.muted)),
                  ]),
            ),
          ]),
          const Divider(height: 22),
          Row(children: [
            Text(b.id,
                style: const TextStyle(
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w800,
                    color: C.gold)),
            if (b.ticket) ...[
              const SizedBox(width: 8),
              const Icon(Icons.picture_as_pdf_rounded, size: 18, color: C.gold),
            ],
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                  color: switch (b.status) {
                    'active' => C.goldSoft,
                    'canceled' => C.bg,
                    _ => const Color(0xFFE6F4EC),
                  },
                  borderRadius: BorderRadius.circular(20)),
              child: Text(b.statusLabel,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: switch (b.status) {
                        'active' => C.gold,
                        'canceled' => C.muted,
                        _ => C.green,
                      })),
            ),
            const Spacer(),
            Text(money(b.amount),
                style: const TextStyle(
                    fontSize: 15.5, fontWeight: FontWeight.w800, color: C.navy)),
          ]),
        ]),
      );

  void _details(Booking b) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                Text(b.subtitle, style: const TextStyle(color: C.muted)),
                const SizedBox(height: 12),
                for (final l in [
                  '${t('رقم المرجع', 'Reference')}: ${b.id}',
                  '${t('الحالة', 'Status')}: ${b.statusLabel}',
                  ...b.lines,
                  '${t('طريقة الدفع', 'Payment method')}: ${b.method}',
                  '${t('المبلغ', 'Amount')}: ${money(b.amount)}',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(l,
                        style: const TextStyle(fontSize: 13.5, height: 1.4)),
                  ),
                const SizedBox(height: 14),
                if (b.ticket) ...[
                  PrimaryButton(t('تحميل التذكرة (PDF)', 'Download ticket (PDF)'),
                      icon: Icons.download_rounded,
                      onTap: () async {
                    final ok = await launchUrl(Api.ticketUrl(b),
                            mode: LaunchMode.externalApplication)
                        .catchError((_) => false);
                    if (!ok && context.mounted) {
                      toast(context, t('تعذّر فتح التذكرة', 'Could not open the ticket'));
                    }
                  }),
                  const SizedBox(height: 8),
                ],
                PrimaryButton(t('تواصل بخصوص الحجز', 'Contact us about it'),
                    icon: Icons.chat_rounded,
                    gold: true,
                    onTap: () => sendWhatsApp(context, bookingMessage(b))),
                if (b.bucket == 'active') ...[
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton(
                        onPressed: () {
                          app.cancelBooking(b);
                          Navigator.pop(context);
                        },
                        child: Text(t('إلغاء الحجز', 'Cancel booking'),
                            style: const TextStyle(
                                fontFamily: 'Almarai',
                                color: C.red,
                                fontWeight: FontWeight.w700))),
                  ),
                ],
              ]),
        ),
      ),
    );
  }
}
