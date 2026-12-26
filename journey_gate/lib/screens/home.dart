import 'package:flutter/material.dart';

import '../core/app.dart';
import '../data/mock.dart';
import '../data/places.dart';
import '../widgets/common.dart';
import 'auth.dart';
import 'flights.dart';
import 'pickers.dart';
import 'profile.dart';
import 'services.dart';
import 'tours.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  int service = switch (launchParams['service']) {
    'hotels' => 1,
    'esim' => 2,
    'visa' => 3,
    'tours' => 4,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final services = [
      (Icons.flight_rounded, t('طيران', 'Flights')),
      (Icons.hotel_rounded, t('فنادق', 'Hotels')),
      (Icons.sim_card_rounded, 'eSIM'),
      (Icons.badge_rounded, t('فيزا', 'Visa')),
      (Icons.tour_rounded, t('كروبات', 'Tours')),
    ];
    return ListView(padding: EdgeInsets.zero, children: [
      SizedBox(
        height: top + 196,
        child: Stack(children: [
          Container(
            height: top + 150,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [C.navyDark, C.navy]),
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(
              painter: const ArchPainter(),
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, top + 14, 16, 0),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14)),
                        child: Image.asset('assets/logo_mark.png'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('بوابة الرحلة',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      height: 1.25,
                                      fontWeight: FontWeight.w800)),
                              Text.rich(
                                const TextSpan(children: [
                                  TextSpan(text: 'JOURNEY '),
                                  TextSpan(
                                      text: 'GATE',
                                      style: TextStyle(color: C.blue)),
                                ]),
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: .9),
                                    fontSize: 11.5,
                                    letterSpacing: 2.2,
                                    fontWeight: FontWeight.w800),
                              ),
                            ]),
                      ),
                      ListenableBuilder(
                        listenable: app,
                        builder: (context, _) => IconButton(
                          tooltip: t('الإشعارات', 'Notifications'),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const NoticesPage())),
                          icon: Badge(
                            isLabelVisible: app.unread > 0,
                            label: Text('${app.unread}'),
                            backgroundColor: C.gold,
                            child: const Icon(Icons.notifications_none_rounded,
                                color: Colors.white),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showSupport(context),
                        icon: const Icon(Icons.headset_mic_rounded, size: 17),
                        label: Text(t('الدعم', 'Support')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: C.gold),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                              fontFamily: 'Almarai',
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ]),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                      color: C.navy.withValues(alpha: .14),
                      blurRadius: 22,
                      offset: const Offset(0, 8))
                ],
              ),
              child: Row(children: [
                for (var i = 0; i < services.length; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => service = i),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                            color: i == service ? C.navy : Colors.transparent,
                            borderRadius: BorderRadius.circular(16)),
                        child: Column(children: [
                          Icon(services[i].$1,
                              size: 26,
                              color: i == service ? C.gold : C.navy),
                          const SizedBox(height: 6),
                          Text(services[i].$2,
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      i == service ? Colors.white : C.ink)),
                        ]),
                      ),
                    ),
                  )
              ]),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      switch (service) {
        0 => const FlightsHome(),
        1 => const HotelsHome(),
        2 => const EsimHome(),
        3 => const VisaHome(),
        _ => const ToursHome(),
      },
      const SizedBox(height: 28),
    ]);
  }
}

// ------------------------------------------------------------- flights form

class FlightsHome extends StatefulWidget {
  const FlightsHome({super.key});
  @override
  State<FlightsHome> createState() => _FlightsHomeState();
}

class _FlightsHomeState extends State<FlightsHome> {
  int mode = 0; // 0 one way, 1 round trip, 2 multi city
  String? from, to;
  DateTime? depart, ret;
  bool openReturn = false;
  Pax pax = Pax();
  List<Leg> multi = [Leg(), Leg()];

  @override
  void initState() {
    super.initState();
    // Prefill from the landing page's search box.
    String? code(String key) {
      final v = launchParams[key];
      return airports.any((a) => a.code == v) ? v : null;
    }

    from = code('from');
    to = code('to');
    depart = launchDate('date');
    final back = launchDate('ret');
    if (depart != null && back != null && !back.isBefore(depart!)) {
      ret = back;
      mode = 1;
    }
  }

  void _swap() => setState(() {
        final x = from;
        from = to;
        to = x;
      });

  Future<void> _pickDates() async {
    final r = await pickDates(context,
        title: t('تاريخ المغادرة', 'Departure date'),
        range: mode == 1,
        start: depart,
        end: mode == 1 ? ret : null);
    if (r == null) return;
    setState(() {
      depart = r[0];
      if (r.length > 1) ret = r[1];
    });
  }

  void _search() {
    List<Leg> legs;
    if (mode == 2) {
      legs = multi;
    } else {
      legs = [
        Leg(from: from, to: to, date: depart),
        if (mode == 1) Leg(from: to, to: from, date: ret),
      ];
    }
    if (legs.any((l) => l.from == null || l.to == null)) {
      return toast(context,
          t('اختر مدينة المغادرة والوجهة', 'Choose origin and destination'));
    }
    if (legs.any((l) => l.from == l.to)) {
      return toast(context,
          t('المغادرة والوجهة متطابقتان', 'Origin and destination are the same'));
    }
    if (legs.any((l) => l.date == null)) {
      return toast(context, t('اختر تاريخ السفر', 'Choose your travel date'));
    }
    for (var i = 1; i < legs.length; i++) {
      if (legs[i].date!.isBefore(legs[i - 1].date!)) {
        return toast(context,
            t('تواريخ الرحلات غير مرتّبة', 'Flight dates are out of order'));
      }
    }
    app.addRecent(Recent(legs.first.from!, legs.first.to!, legs.first.date!));
    openResults(context,
        FlightSearch([for (final l in legs) l.copy()], pax.copy(), openReturn));
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      t('ذهاب فقط', 'One Way'),
      t('ذهاب وعودة', 'Round Trip'),
      t('وجهات متعددة', 'Multi City')
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: C.line)),
          child: Row(children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => mode = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                        color: i == mode ? C.goldSoft : Colors.transparent,
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(tabs[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                i == mode ? FontWeight.w800 : FontWeight.w500,
                            color: i == mode ? C.navy : C.muted)),
                  ),
                ),
              )
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          if (mode == 2) ..._multiForm() else ..._simpleForm(),
          const SizedBox(height: 10),
          AppCard(
            padding: EdgeInsets.zero,
            child: FieldTile(
                icon: Icons.group_rounded,
                label: t('المسافرون والدرجة', 'Travelers & class'),
                value: pax.label,
                onTap: () async {
                  final p = await pickPax(context, pax);
                  if (p != null) setState(() => pax = p);
                }),
          ),
          const SizedBox(height: 14),
          PrimaryButton(t('ابحث عن رحلات', 'Search flights'),
              icon: Icons.search_rounded, onTap: _search),
        ]),
      ),
      ListenableBuilder(
          listenable: app,
          builder: (context, _) => app.recents.isEmpty
              ? const SizedBox()
              : Column(children: [
                  SectionTitle(t('عمليات البحث الأخيرة', 'Recent searches'),
                      action: t('مسح', 'Clear'), onAction: () {
                    app.recents.clear();
                    app.save();
                  }),
                  SizedBox(
                    height: 64,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: app.recents.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final r = app.recents[i];
                        return AppCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          onTap: () => setState(() {
                            mode = 0;
                            from = r.from;
                            to = r.to;
                            if (!r.date
                                .isBefore(dateOnly(DateTime.now()))) {
                              depart = r.date;
                            }
                          }),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                    '${airportOf(r.from).city} $arrow ${airportOf(r.to).city}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                                Text(fmtDate(r.date),
                                    style: const TextStyle(
                                        fontSize: 11.5, color: C.muted)),
                              ]),
                        );
                      },
                    ),
                  ),
                ])),
      SectionTitle(t('رحلات بأقل من 300,000 د.ع', 'Flights under IQD 300,000')),
      _deals(dealsBudget),
      const SizedBox(height: 6),
      const PromoBanners(),
      SectionTitle(t('رحلات خلال 24 ساعة', 'Flights in the next 24 hours')),
      _deals(dealsSoon),
    ]);
  }

  List<Widget> _simpleForm() => [
        AppCard(
          padding: EdgeInsets.zero,
          child: Stack(children: [
            Column(children: [
              FieldTile(
                  icon: Icons.flight_takeoff_rounded,
                  label: t('المغادرة من', 'Fly from'),
                  value: from == null ? null : _label(from!),
                  onTap: () async {
                    final a = await pickAirport(context, origin: true);
                    if (a != null) setState(() => from = a.code);
                  }),
              const Divider(indent: 64),
              FieldTile(
                  icon: Icons.flight_land_rounded,
                  label: t('الوجهة', 'Flying to'),
                  value: to == null ? null : _label(to!),
                  onTap: () async {
                    final a = await pickAirport(context, origin: false);
                    if (a != null) setState(() => to = a.code);
                  }),
            ]),
            PositionedDirectional(
              end: 14,
              top: 0,
              bottom: 0,
              child: Center(
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(side: BorderSide(color: C.gold)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _swap,
                    child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.swap_vert_rounded,
                            size: 20, color: C.navy)),
                  ),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            Row(children: [
              Expanded(
                child: FieldTile(
                    icon: Icons.calendar_month_rounded,
                    label: t('تاريخ المغادرة', 'Departure date'),
                    value: depart == null ? null : _date(depart!),
                    onTap: _pickDates),
              ),
              if (mode == 1)
                Expanded(
                  child: FieldTile(
                      icon: Icons.event_repeat_rounded,
                      label: t('تاريخ العودة', 'Return date'),
                      value: ret == null ? null : _date(ret!),
                      onTap: _pickDates),
                ),
            ]),
            if (mode == 0) ...[
              const Divider(indent: 14, endIndent: 14),
              CheckboxListTile(
                value: openReturn,
                onChanged: (v) => setState(() => openReturn = v ?? false),
                dense: true,
                activeColor: C.navy,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(t('عودة مفتوحة', 'Open return'),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text(
                    t('تذكرة عودة يُحدَّد تاريخها لاحقاً',
                        'Return ticket, date decided later'),
                    style: const TextStyle(fontSize: 11.5, color: C.muted)),
              ),
            ],
          ]),
        ),
      ];

  List<Widget> _multiForm() => [
        for (var i = 0; i < multi.length; i++) ...[
          AppCard(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
            child: Column(children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 4, 0),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                        color: C.goldSoft,
                        borderRadius: BorderRadius.circular(8)),
                    child: Text('${t('الرحلة', 'Flight')} ${i + 1}',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: C.navy)),
                  ),
                  const Spacer(),
                  if (multi.length > 2)
                    IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => multi.removeAt(i)),
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 20, color: C.red))
                  else
                    const SizedBox(height: 36),
                ]),
              ),
              Row(children: [
                Expanded(
                  child: FieldTile(
                      icon: Icons.flight_takeoff_rounded,
                      label: t('من', 'From'),
                      value: multi[i].from == null
                          ? null
                          : airportOf(multi[i].from!).city,
                      onTap: () async {
                        final a = await pickAirport(context, origin: true);
                        if (a != null) setState(() => multi[i].from = a.code);
                      }),
                ),
                Expanded(
                  child: FieldTile(
                      icon: Icons.flight_land_rounded,
                      label: t('إلى', 'To'),
                      value: multi[i].to == null
                          ? null
                          : airportOf(multi[i].to!).city,
                      onTap: () async {
                        final a = await pickAirport(context, origin: false);
                        if (a == null) return;
                        setState(() {
                          multi[i].to = a.code;
                          // The next flight usually starts where this one ends.
                          if (i + 1 < multi.length) {
                            multi[i + 1].from ??= a.code;
                          }
                        });
                      }),
                ),
              ]),
              FieldTile(
                  icon: Icons.calendar_month_rounded,
                  label: t('التاريخ', 'Date'),
                  value: multi[i].date == null ? null : fmtDate(multi[i].date!),
                  onTap: () async {
                    final r = await pickDates(context,
                        title: t('تاريخ الرحلة', 'Flight date'),
                        start: multi[i].date,
                        notBefore: i > 0 ? multi[i - 1].date : null);
                    if (r != null) setState(() => multi[i].date = r[0]);
                  }),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        if (multi.length < 4)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(
                  () => multi.add(Leg(from: multi.last.to))),
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: Text(t('إضافة رحلة', 'Add flight'),
                  style: const TextStyle(
                      fontFamily: 'Almarai', fontWeight: FontWeight.w700)),
            ),
          ),
      ];

  /// Two date fields share the row in round-trip mode, so keep them short.
  String _date(DateTime d) =>
      mode == 1 ? '${dayName(d)} ${fmtShort(d)}' : fmtDate(d);

  String _label(String code) {
    final a = airportOf(code);
    return '${a.city} ($code)';
  }

  Widget _deals(List<Deal> deals) {
    final today = dateOnly(DateTime.now());
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: deals.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final d = deals[i];
          final date = today.add(Duration(days: d.inDays));
          final price = cheapestOn(d.from, d.to, date) ?? 0;
          final a = airportOf(d.to);
          final tints = [C.navy, C.blue, C.gold];
          return SizedBox(
            width: 250,
            child: AppCard(
              padding: EdgeInsets.zero,
              onTap: () => openResults(
                  context,
                  FlightSearch(
                      [Leg(from: d.from, to: d.to, date: date)], Pax(), false)),
              child: Row(children: [
                Container(
                  width: 84,
                  color: tints[i % 3],
                  child: CustomPaint(
                    painter: const ArchPainter(opacity: .16),
                    child: Center(
                        child: Text(countryOf(a.country).flag,
                            style: const TextStyle(fontSize: 34))),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(a.city,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          Text(
                              '${t('من', 'from')} ${airportOf(d.from).city} · ${fmtShort(date)}',
                              style: const TextStyle(
                                  fontSize: 12, color: C.muted)),
                          const Spacer(),
                          Text(t('يبدأ من', 'From'),
                              style: const TextStyle(
                                  fontSize: 11, color: C.muted)),
                          Text(money(price),
                              style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: C.navy)),
                        ]),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------- banners

class PromoBanners extends StatefulWidget {
  const PromoBanners({super.key});
  @override
  State<PromoBanners> createState() => _PromoBannersState();
}

class _PromoBannersState extends State<PromoBanners> {
  int page = 0;
  final _pages = PageController(viewportFraction: .92);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.airline_seat_recline_extra_rounded,
          t('عالمك، بوابتك للسفر', 'Your world, your gateway to travel'),
          t('طيران، فنادق، كروبات، فيزا وشرائح eSIM في مكان واحد',
              'Flights, hotels, tours, visas and eSIMs in one place'),
          [C.navyDark, C.navy]),
      (Icons.sim_card_rounded,
          t('ابقَ متصلاً أينما سافرت', 'Stay connected wherever you go'),
          t('شرائح eSIM تُفعَّل خلال دقائق', 'eSIMs activated within minutes'),
          [const Color(0xFF3F74A6), C.blue]),
      (Icons.badge_rounded,
          t('فيزتك بدون عناء', 'Your visa, hassle free'),
          t('نتابع طلبك من التقديم حتى الاستلام',
              'We follow your request from submission to delivery'),
          [const Color(0xFF857545), C.gold]),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(children: [
        SizedBox(
          height: 112,
          child: PageView.builder(
            controller: _pages,
            onPageChanged: (i) => setState(() => page = i),
            itemCount: items.length,
            itemBuilder: (_, i) => Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(colors: items[i].$4)),
              child: CustomPaint(
                painter: const ArchPainter(opacity: .1),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(items[i].$2,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(items[i].$3,
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: .88),
                                    fontSize: 12.5)),
                          ]),
                    ),
                    Icon(items[i].$1,
                        size: 46, color: Colors.white.withValues(alpha: .9)),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < items.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                  color: i == page ? C.gold : C.line,
                  borderRadius: BorderRadius.circular(3)),
            )
        ]),
      ]),
    );
  }
}
