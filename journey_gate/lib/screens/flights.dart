import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../data/mock.dart';
import '../data/places.dart';
import '../widgets/common.dart';
import 'checkout.dart';
import 'pickers.dart';

String get arrow => app.isAr ? '←' : '→';

class Leg {
  Leg({this.from, this.to, this.date});
  String? from, to;
  DateTime? date;
  Leg copy() => Leg(from: from, to: to, date: date);
  String get route => '${airportOf(from!).city} $arrow ${airportOf(to!).city}';
}

class FlightSearch {
  FlightSearch(this.legs, this.pax, this.openReturn);
  final List<Leg> legs;
  final Pax pax;
  final bool openReturn;

  static const _cabinFactor = [1.0, 2.2, 3.6];

  /// Adult fare for one flight in the chosen cabin.
  int fareOf(int base) =>
      (base * _cabinFactor[pax.cabin] / 1000).round() * 1000;
  /// Live fares already cover every traveler and the cabin.
  int fare(Flight f) => f.total ?? fareOf(f.price);
  bool isLive(List<Flight> fs) => fs.isNotEmpty && fs.every((f) => f.live);

  int adultTotal(List<Flight> fs) => fs.fold(0, (s, f) => s + fare(f));
  int childTotal(List<Flight> fs) =>
      (adultTotal(fs) * .75 / 1000).round() * 1000;
  int infantTotal(List<Flight> fs) =>
      (adultTotal(fs) * .1 / 1000).round() * 1000;
  int total(List<Flight> fs) => isLive(fs)
      ? adultTotal(fs)
      : adultTotal(fs) * pax.adults +
      childTotal(fs) * pax.children +
      infantTotal(fs) * pax.infants;
}

void openResults(BuildContext context, FlightSearch s) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => ResultsPage(search: s)));

// ------------------------------------------------------------------- results

class ResultsPage extends StatefulWidget {
  const ResultsPage(
      {super.key, required this.search, this.leg = 0, this.picked = const []});
  final FlightSearch search;
  final int leg;
  final List<Flight> picked;
  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  bool loading = true;
  bool live = false;
  int sort = 0; // 0 cheapest, 1 earliest, 2 fastest
  bool directOnly = false;
  String? airline;
  List<Flight> all = [];
  late final _strip = ScrollController(initialScrollOffset: 0);

  Leg get leg => widget.search.legs[widget.leg];
  DateTime get _minDate => widget.leg == 0
      ? dateOnly(DateTime.now())
      : widget.search.legs[widget.leg - 1].date!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    final p = widget.search.pax;
    final offers = await Api.flights(
        from: leg.from!,
        to: leg.to!,
        date: leg.date!,
        adults: p.adults,
        children: p.children,
        infants: p.infants,
        cabin: p.cabin);
    if (!mounted) return;
    setState(() {
      // Sample fares are used while live prices are off or unreachable.
      live = offers != null;
      all = live
          ? [for (final o in offers!) liveFlight(o as Map<String, dynamic>)]
          : genFlights(leg.from!, leg.to!, leg.date!);
      airline = null;
      loading = false;
    });
  }

  List<Flight> get shown {
    final list = all
        .where((f) =>
            (!directOnly || f.direct) &&
            (airline == null || f.airline.code == airline))
        .toList();
    switch (sort) {
      case 1:
        list.sort((a, b) => a.dep.compareTo(b.dep));
      case 2:
        list.sort((a, b) => a.minutes.compareTo(b.minutes));
      default:
        list.sort((a, b) => a.price.compareTo(b.price));
    }
    return list;
  }

  void _pick(Flight f) {
    final picked = [...widget.picked, f];
    final next = widget.leg + 1;
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => next < widget.search.legs.length
                ? ResultsPage(search: widget.search, leg: next, picked: picked)
                : ReviewPage(search: widget.search, flights: picked)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.search;
    final n = s.legs.length;
    final legLabel = n == 1
        ? null
        : n == 2 && s.legs[1].from == s.legs[0].to && s.legs[1].to == s.legs[0].from
            ? (widget.leg == 0
                ? t('رحلة الذهاب', 'Outbound')
                : t('رحلة العودة', 'Return'))
            : '${t('الرحلة', 'Flight')} ${widget.leg + 1}/$n';
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(leg.route),
          Text(
              [
                ?legLabel,
                fmtDate(leg.date!),
                s.pax.label
              ].join(' · '),
              style: const TextStyle(
                  fontSize: 12, color: C.muted, fontWeight: FontWeight.w500)),
        ]),
      ),
      body: Column(children: [
        _dateStrip(),
        if (loading)
          const LinearProgressIndicator(
              minHeight: 3, color: C.gold, backgroundColor: C.goldSoft),
        if (!loading && all.isNotEmpty) _filters(),
        if (!loading && all.isNotEmpty && !live)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
                color: C.goldSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(
                t('أسعار تقديرية، يؤكد فريقنا السعر النهائي بعد الحجز',
                    'Estimated fares; our team confirms the final price after booking'),
                style: const TextStyle(fontSize: 12.5, color: C.ink)),
          ),
        Expanded(
          child: loading
              ? const Skeleton()
              : shown.isEmpty
                  ? EmptyState(
                      icon: Icons.airplanemode_inactive_rounded,
                      title: t('لم نجد رحلات', 'No flight found'),
                      subtitle: t(
                          'لم نعثر على رحلات مطابقة في ${fmtDate(leg.date!)}. جرّب تاريخاً آخر أو عدّل الفلاتر.',
                          'We couldn\'t find matching flights on ${fmtDate(leg.date!)}. Try another date or change the filters.'),
                      action: all.isEmpty
                          ? t('تعديل البحث', 'Modify search')
                          : t('إزالة الفلاتر', 'Clear filters'),
                      onAction: all.isEmpty
                          ? () => Navigator.pop(context)
                          : () => setState(() {
                                directOnly = false;
                                airline = null;
                              }),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => FlightCard(
                          flight: shown[i],
                          price: s.fare(shown[i]),
                          travelers: shown[i].live ? s.pax.total : 1,
                          best: sort == 0 && i == 0,
                          onTap: () => _pick(shown[i])),
                    ),
        ),
      ]),
    );
  }

  Widget _dateStrip() {
    final min = _minDate;
    var start = leg.date!.subtract(const Duration(days: 3));
    if (start.isBefore(min)) start = min;
    return Container(
      height: 66,
      color: Colors.white,
      child: ListView.separated(
        controller: _strip,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: 10,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final d = start.add(Duration(days: i));
          final on = d == leg.date;
          // Sample prices would mislead next to live ones.
          final p = live ? null : cheapestOn(leg.from!, leg.to!, d);
          return GestureDetector(
            onTap: on
                ? null
                : () {
                    leg.date = d;
                    _load();
                  },
            child: Container(
              width: 92,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: on ? C.navy : C.bg,
                  borderRadius: BorderRadius.circular(12)),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${dayName(d)} ${fmtShort(d)}',
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : C.ink)),
                    if (p != null)
                      Text('${widget.search.fareOf(p) ~/ 1000}K',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: on ? C.gold : C.green)),
                  ]),
            ),
          );
        },
      ),
    );
  }

  Widget _filters() {
    final sorts = [
      t('الأرخص', 'Cheapest'),
      t('الأبكر', 'Earliest'),
      t('الأسرع', 'Fastest')
    ];
    final codes = <String>{for (final f in all) f.airline.code};
    Widget chip(String label, bool on, VoidCallback f, {IconData? icon}) =>
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: FilterChip(
            label: Text(label),
            avatar: icon == null
                ? null
                : Icon(icon, size: 16, color: on ? Colors.white : C.navy),
            selected: on,
            showCheckmark: false,
            onSelected: (_) => f(),
            selectedColor: C.navy,
            backgroundColor: Colors.white,
            side: BorderSide(color: on ? C.navy : C.line),
            labelStyle: TextStyle(
                fontFamily: 'Almarai',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: on ? Colors.white : C.ink),
          ),
        );
    return SizedBox(
      height: 52,
      child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          children: [
            chip('${t('ترتيب', 'Sort')}: ${sorts[sort]}', true,
                () => setState(() => sort = (sort + 1) % 3),
                icon: Icons.swap_vert_rounded),
            chip(t('مباشرة فقط', 'Direct only'), directOnly,
                () => setState(() => directOnly = !directOnly)),
            for (final c in codes)
              chip(
                  all.firstWhere((f) => f.airline.code == c).airline.name,
                  airline == c,
                  () => setState(() => airline = airline == c ? null : c)),
          ]),
    );
  }
}

class AirlineBadge extends StatelessWidget {
  const AirlineBadge(this.airline, {super.key, this.size = 30});
  final Airline airline;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: Color(airline.tint),
            borderRadius: BorderRadius.circular(size / 3.2)),
        child: Text(airline.code,
            style: TextStyle(
                color: Colors.white,
                fontSize: size * .38,
                fontWeight: FontWeight.w800)),
      );
}

class FlightCard extends StatelessWidget {
  const FlightCard(
      {super.key,
      required this.flight,
      required this.price,
      this.travelers = 1,
      this.best = false,
      this.onTap});
  final Flight flight;
  final int price;

  /// How many travelers [price] covers.
  final int travelers;
  final bool best;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final f = flight;
    return AppCard(
      onTap: onTap,
      border: best ? C.gold : null,
      child: Column(children: [
        Row(children: [
          AirlineBadge(f.airline),
          const SizedBox(width: 10),
          Expanded(
              child: Text(f.airline.name,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          if (best) _tag(t('أفضل سعر', 'Best price'), C.gold, C.goldSoft),
          if (f.refundable) ...[
            const SizedBox(width: 6),
            _tag(t('قابلة للاسترداد', 'Refundable'), C.green,
                const Color(0xFFE6F3EC)),
          ],
        ]),
        const SizedBox(height: 14),
        RouteLine(flight: f),
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 10),
        Row(children: [
          Icon(Icons.luggage_outlined, size: 16, color: C.muted),
          const SizedBox(width: 4),
          Text(f.baggageLabel,
              style: const TextStyle(fontSize: 12.5, color: C.muted)),
          if (f.seatsLeft <= 5) ...[
            const SizedBox(width: 12),
            Text(
                t('بقي ${f.seatsLeft} مقاعد بهذا السعر',
                    '${f.seatsLeft} seats left at this price'),
                style: const TextStyle(
                    fontSize: 12, color: C.red, fontWeight: FontWeight.w700)),
          ],
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(price),
                style: const TextStyle(
                    fontSize: 17.5, fontWeight: FontWeight.w800, color: C.navy)),
            if (travelers > 1)
              Text(t('لـ $travelers مسافرين', 'for $travelers travelers'),
                  style: const TextStyle(fontSize: 11.5, color: C.muted)),
          ]),
        ]),
      ]),
    );
  }

  Widget _tag(String s, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(s,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w800, color: fg)),
      );
}

/// 21:00 BGW ──✈── 22:30 DAM with duration and stops.
class RouteLine extends StatelessWidget {
  const RouteLine({super.key, required this.flight});
  final Flight flight;

  @override
  Widget build(BuildContext context) {
    final f = flight;
    Widget end(DateTime time, String code, {int shift = 0}) => Column(children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(fmtTime(time),
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            if (shift > 0)
              Text(' +$shift',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                      fontSize: 11, color: C.red, fontWeight: FontWeight.w800)),
          ]),
          Text(code,
              style: const TextStyle(
                  fontSize: 12.5, color: C.muted, fontWeight: FontWeight.w700)),
        ]);
    return Row(children: [
      end(f.dep, f.from),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(children: [
            Text(fmtDur(f.minutes),
                style: const TextStyle(fontSize: 12, color: C.muted)),
            const SizedBox(height: 2),
            Row(children: [
              const Icon(Icons.circle, size: 7, color: C.blue),
              const Expanded(child: Divider(color: C.blue, thickness: 1.4)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: RotatedBox(
                    quarterTurns: app.isAr ? 3 : 1,
                    child: const Icon(Icons.flight_rounded,
                        size: 18, color: C.navy)),
              ),
              const Expanded(child: Divider(color: C.blue, thickness: 1.4)),
              const Icon(Icons.circle, size: 7, color: C.gold),
            ]),
            const SizedBox(height: 2),
            Text(
                f.direct
                    ? t('مباشرة', 'Direct')
                    : '${t('توقف في', 'Stop in')} ${f.via} · ${fmtDur(f.layover)}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: f.direct ? C.green : C.muted)),
          ]),
        ),
      ),
      end(f.arr, f.to, shift: f.dayShift),
    ]);
  }
}

// -------------------------------------------------------------------- review

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key, required this.search, required this.flights});
  final FlightSearch search;
  final List<Flight> flights;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('راجع رحلتك', 'Review your trip'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final f in flights) ...[
          AppCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${airportOf(f.from).city} $arrow ${airportOf(f.to).city}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                      '${fmtDate(f.dep)} · ${f.direct ? t('مباشرة', 'Direct') : t('توقف واحد', '1 stop')} · ${fmtDur(f.minutes)}',
                      style: const TextStyle(fontSize: 12.5, color: C.muted)),
                  const Divider(height: 26),
                  _point(fmtTime(f.dep), airportOf(f.from), true),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 5),
                    child: Container(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                          22, 10, 0, 10),
                      decoration: const BoxDecoration(
                          border: BorderDirectional(
                              start: BorderSide(color: C.line, width: 2))),
                      child: Row(children: [
                        AirlineBadge(f.airline, size: 26),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                              '${f.airline.name} · ${f.number}${f.direct ? '' : '\n${t('توقف في', 'Stop in')} ${airportOf(f.via!).city} (${fmtDur(f.layover)})'}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: C.muted, height: 1.5)),
                        ),
                      ]),
                    ),
                  ),
                  _point(fmtTime(f.arr), airportOf(f.to), false),
                ]),
          ),
          const SizedBox(height: 12),
        ],
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('معلومات إضافية', 'More information'),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            _info(Icons.airline_seat_recline_normal_rounded,
                Pax.cabins[search.pax.cabin]),
            for (final f in flights)
              _info(Icons.luggage_rounded,
                  '${f.from}–${f.to}: ${f.bags == null ? '${t('أمتعة مسجّلة', 'Checked baggage')} ' : ''}${f.baggageLabel}'),
            _info(
                Icons.policy_outlined,
                flights.every((f) => f.refundable)
                    ? t('قابلة للاسترداد وفق شروط الناقل',
                        'Refundable under the carrier\'s rules')
                    : t('تتضمن رحلة غير قابلة للاسترداد',
                        'Includes a non-refundable flight')),
            if (search.openReturn)
              _info(Icons.event_repeat_rounded,
                  t('عودة مفتوحة: نتواصل معك لتحديد التاريخ',
                      'Open return: we will contact you to set the date')),
          ]),
        ),
      ]),
      bottomNavigationBar: TotalBar(
          total: search.total(flights),
          label: t('متابعة', 'Continue'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      TravelersPage(search: search, flights: flights)))),
    );
  }

  Widget _point(String time, Airport a, bool dep) => Row(children: [
        Icon(Icons.circle, size: 12, color: dep ? C.blue : C.gold),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.airport} (${a.code})',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            Text(a.city, style: const TextStyle(fontSize: 12, color: C.muted)),
          ]),
        ),
        Text(time,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ]);

  Widget _info(IconData i, String s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(i, size: 18, color: C.blue),
          const SizedBox(width: 10),
          Expanded(child: Text(s, style: const TextStyle(fontSize: 13.5))),
        ]),
      );
}

// ----------------------------------------------------------------- travelers

Future<Traveler?> editTraveler(BuildContext context, [Traveler? existing]) {
  final first = TextEditingController(text: existing?.first);
  final last = TextEditingController(text: existing?.last);
  final passport = TextEditingController(text: existing?.passport);
  final nationality = TextEditingController(
      text: existing?.nationality ?? (existing == null ? t('عراقي', 'Iraqi') : ''));
  var type = existing?.type ?? 'adult';
  var gender = existing?.gender ?? '';
  DateTime? birth = existing?.birth, expiry = existing?.expiry;
  String? dateError;
  final form = GlobalKey<FormState>();
  String? req(String? v) =>
      (v ?? '').trim().isEmpty ? t('حقل مطلوب', 'Required') : null;
  return showModalBottomSheet<Traveler>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => Padding(
        padding: EdgeInsets.fromLTRB(
            18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: Form(
          key: form,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    existing == null
                        ? t('إضافة مسافر', 'Add traveler')
                        : t('تعديل المسافر', 'Edit traveler'),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                    t('اكتب الاسم بالإنجليزية كما في جواز السفر',
                        'Enter the name in English exactly as in the passport'),
                    style: const TextStyle(fontSize: 12.5, color: C.muted)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                        controller: first,
                        validator: req,
                        textDirection: TextDirection.ltr,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                            labelText: t('الاسم الأول', 'First name'))),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                        controller: last,
                        validator: req,
                        textDirection: TextDirection.ltr,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                            labelText: t('اللقب', 'Last name'))),
                  ),
                ]),
                const SizedBox(height: 12),
                TextFormField(
                    controller: passport,
                    validator: (v) => (v ?? '').trim().length < 6
                        ? t('رقم جواز غير صالح', 'Invalid passport number')
                        : null,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                        labelText: t('رقم جواز السفر', 'Passport number'))),
                const SizedBox(height: 12),
                TextFormField(
                    controller: nationality,
                    decoration: InputDecoration(
                        labelText: t('الجنسية', 'Nationality'))),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: _dateField(context, t('تاريخ الميلاد', 'Date of birth'), birth,
                        first: DateTime(1900),
                        last: DateTime.now(),
                        initial: DateTime(1990),
                        onPick: (d) => set(() => birth = d)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _dateField(context, t('انتهاء الجواز', 'Passport expiry'), expiry,
                        first: DateTime.now().subtract(const Duration(days: 365 * 5)),
                        last: DateTime.now().add(const Duration(days: 365 * 15)),
                        initial: DateTime.now().add(const Duration(days: 365 * 3)),
                        onPick: (d) => set(() {
                              expiry = d;
                              dateError = null;
                            })),
                  ),
                ]),
                if (expiry != null && !Traveler(id: '', first: '', last: '', passport: '', expiry: expiry).validFor(DateTime.now()))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                        t('⚠️ الجواز ينتهي خلال أقل من 6 أشهر، أغلب الدول لا تسمح بالدخول به.',
                            '⚠️ The passport expires within 6 months; most countries refuse entry.'),
                        style: const TextStyle(fontSize: 12.5, color: C.red)),
                  ),
                if (dateError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(dateError!,
                        style: const TextStyle(fontSize: 12.5, color: C.red)),
                  ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'M', label: Text(t('ذكر', 'Male'))),
                    ButtonSegment(value: 'F', label: Text(t('أنثى', 'Female'))),
                  ],
                  selected: {if (gender.isNotEmpty) gender},
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: C.navy,
                      selectedForegroundColor: Colors.white,
                      foregroundColor: C.ink,
                      side: const BorderSide(color: C.line),
                      textStyle: const TextStyle(
                          fontFamily: 'Almarai', fontWeight: FontWeight.w700)),
                  onSelectionChanged: (v) => set(() => gender = v.isEmpty ? '' : v.first),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                        value: 'adult', label: Text(t('بالغ', 'Adult'))),
                    ButtonSegment(
                        value: 'child', label: Text(t('طفل', 'Child'))),
                    ButtonSegment(
                        value: 'infant', label: Text(t('رضيع', 'Infant'))),
                  ],
                  selected: {type},
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: C.navy,
                      selectedForegroundColor: Colors.white,
                      foregroundColor: C.ink,
                      side: const BorderSide(color: C.line),
                      textStyle: const TextStyle(
                          fontFamily: 'Almarai', fontWeight: FontWeight.w700)),
                  onSelectionChanged: (v) => set(() => type = v.first),
                ),
                const SizedBox(height: 18),
                PrimaryButton(t('حفظ', 'Save'), onTap: () {
                  if (!form.currentState!.validate()) return;
                  if (expiry == null || birth == null) {
                    set(() => dateError = t(
                        'أدخل تاريخ الميلاد وتاريخ انتهاء الجواز، تطلبهما شركات الطيران',
                        'Enter the date of birth and passport expiry; airlines need them'));
                    return;
                  }
                  final tr = existing ??
                      Traveler(
                          id: DateTime.now().microsecondsSinceEpoch.toString(),
                          first: '',
                          last: '',
                          passport: '');
                  tr
                    ..first = first.text.trim()
                    ..last = last.text.trim()
                    ..passport = passport.text.trim().toUpperCase()
                    ..nationality = nationality.text.trim()
                    ..gender = gender
                    ..birth = birth
                    ..expiry = expiry
                    ..type = type;
                  app.putTraveler(tr);
                  Navigator.pop(context, tr);
                }),
              ]),
        ),
      ),
    ),
  );
}

Widget _dateField(BuildContext context, String label, DateTime? value,
        {required DateTime first,
        required DateTime last,
        required DateTime initial,
        required void Function(DateTime) onPick}) =>
    InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final d = await showDatePicker(
            context: context,
            firstDate: first,
            lastDate: last,
            initialDate: value ?? initial,
            initialEntryMode: DatePickerEntryMode.calendarOnly,
            initialDatePickerMode: DatePickerMode.year,
            helpText: label);
        if (d != null) onPick(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.calendar_month_rounded, size: 20)),
        child: Text(value == null ? '—' : '${value.day}/${value.month}/${value.year}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 15)),
      ),
    );

class TravelersPage extends StatefulWidget {
  const TravelersPage({super.key, required this.search, required this.flights});
  final FlightSearch search;
  final List<Flight> flights;
  @override
  State<TravelersPage> createState() => _TravelersPageState();
}

class _TravelersPageState extends State<TravelersPage> {
  final chosen = <String>{};

  @override
  Widget build(BuildContext context) {
    final need = widget.search.pax.total;
    final done = chosen.length == need;
    return Scaffold(
      appBar: AppBar(
          title: Text(t('اختر المسافرين', 'Choose travelers')),
          bottom: const Steps(0)),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) =>
            ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(
            color: done ? const Color(0xFFE6F3EC) : C.goldSoft,
            border: Colors.transparent,
            child: Row(children: [
              Icon(done ? Icons.check_circle_rounded : Icons.group_add_rounded,
                  color: done ? C.green : C.gold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    t('تم اختيار ${chosen.length} من $need مسافرين',
                        '${chosen.length} of $need travelers added'),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: Text(t('المسافرون المحفوظون', 'Saved travelers'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800))),
            TextButton.icon(
                onPressed: () async {
                  final tr = await editTraveler(context);
                  if (tr != null && chosen.length < need) {
                    setState(() => chosen.add(tr.id));
                  }
                },
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(t('إضافة مسافر', 'Add traveler'),
                    style: const TextStyle(
                        fontFamily: 'Almarai', fontWeight: FontWeight.w700))),
          ]),
          if (app.travelers.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: EmptyState(
                  icon: Icons.person_search_rounded,
                  title: t('لا يوجد مسافرون محفوظون', 'No saved travelers yet'),
                  subtitle: t('أضف بيانات المسافر كما في جواز السفر',
                      'Add the traveler details as in the passport')),
            ),
          for (final tr in app.travelers)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 0, 4),
                border: chosen.contains(tr.id) ? C.navy : null,
                child: Row(children: [
                  Checkbox(
                    value: chosen.contains(tr.id),
                    activeColor: C.navy,
                    onChanged: (v) => setState(() {
                      final travel = widget.flights.last.dep;
                      if (v == true && (tr.birth == null || tr.expiry == null)) {
                        toast(context, t('أكمل تاريخ الميلاد وانتهاء الجواز أولاً',
                            'Add the date of birth and passport expiry first'));
                        editTraveler(context, tr);
                      } else if (v == true && tr.expiry!.isBefore(travel)) {
                        toast(context, t('جواز هذا المسافر ينتهي قبل موعد السفر',
                            'This passport expires before the trip'));
                      } else if (v == true) {
                        if (chosen.length >= need) {
                          toast(
                              context,
                              t('اكتمل عدد المسافرين المطلوب',
                                  'You already selected all travelers'));
                        } else {
                          chosen.add(tr.id);
                        }
                      } else {
                        chosen.remove(tr.id);
                      }
                    }),
                  ),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr.name,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14)),
                          Text(
                              '${tr.typeLabel} · ${t('جواز', 'Passport')}: ${tr.passport}',
                              style: const TextStyle(
                                  fontSize: 12, color: C.muted)),
                          if (tr.birth == null || tr.expiry == null)
                            Text(t('ناقص: تاريخ الميلاد أو انتهاء الجواز', 'Missing: birth date or passport expiry'),
                                style: const TextStyle(fontSize: 12, color: C.red, fontWeight: FontWeight.w700))
                          else if (!tr.validFor(widget.flights.last.dep))
                            Text(t('⚠️ الجواز صالح أقل من 6 أشهر بعد السفر', '⚠️ Passport valid under 6 months after the trip'),
                                style: const TextStyle(fontSize: 12, color: C.red, fontWeight: FontWeight.w700)),
                        ]),
                  ),
                  IconButton(
                      onPressed: () => editTraveler(context, tr),
                      icon: const Icon(Icons.edit_outlined,
                          size: 20, color: C.muted)),
                ]),
              ),
            ),
        ]),
      ),
      bottomNavigationBar: TotalBar(
          total: widget.search.total(widget.flights),
          label: t('متابعة', 'Continue'),
          onTap: done
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ConfirmPage(
                          search: widget.search,
                          flights: widget.flights,
                          travelers: app.travelers
                              .where((x) => chosen.contains(x.id))
                              .toList())))
              : null),
    );
  }
}

// ------------------------------------------------------------------- confirm

class ConfirmPage extends StatelessWidget {
  const ConfirmPage(
      {super.key,
      required this.search,
      required this.flights,
      required this.travelers});
  final FlightSearch search;
  final List<Flight> flights;
  final List<Traveler> travelers;

  @override
  Widget build(BuildContext context) {
    final p = search.pax;
    Widget row(String a, String b, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(
                child: Text(a,
                    style: TextStyle(
                        fontSize: bold ? 15.5 : 13.5,
                        color: bold ? C.ink : C.muted,
                        fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
            Text(b,
                style: TextStyle(
                    fontSize: bold ? 16 : 13.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ]),
        );
    Widget title(String s) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(s,
              style:
                  const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        );
    return Scaffold(
      appBar: AppBar(
          title: Text(t('تأكيد الحجز', 'Confirm')), bottom: const Steps(1)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final f in flights) ...[
          AppCard(
            child: Row(children: [
              AirlineBadge(f.airline),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fmtDate(f.dep),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                          '${airportOf(f.from).city} ${fmtTime(f.dep)} $arrow ${airportOf(f.to).city} ${fmtTime(f.arr)}',
                          style:
                              const TextStyle(fontSize: 12.5, color: C.muted)),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title(t('تفاصيل السعر', 'Price details')),
            if (search.isLive(flights))
              row(p.label, money(search.total(flights)))
            else ...[
            row('${t('بالغ', 'Adult')} (${p.adults})',
                money(search.adultTotal(flights) * p.adults)),
            if (p.children > 0)
              row('${t('طفل', 'Child')} (${p.children})',
                  money(search.childTotal(flights) * p.children)),
            if (p.infants > 0)
              row('${t('رضيع', 'Infant')} (${p.infants})',
                  money(search.infantTotal(flights) * p.infants)),
            ],
            const Divider(height: 18),
            row(t('الإجمالي', 'Total'), money(search.total(flights)),
                bold: true),
          ]),
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title(t('المسافرون', 'Travelers')),
            for (final tr in travelers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  const Icon(Icons.person_rounded, size: 20, color: C.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(
                              '${tr.typeLabel} · ${t('جواز', 'Passport')}: ${tr.passport}',
                              style: const TextStyle(
                                  fontSize: 12, color: C.muted)),
                        ]),
                  ),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title(t('الأمتعة', 'Baggage')),
            for (final f in flights)
              Text(
                  '${f.from}–${f.to}: ${f.bags == null ? '${t('أمتعة مسجّلة', 'Checked baggage')} ' : ''}${f.baggageLabel}',
                  style: const TextStyle(fontSize: 13.5, height: 1.7)),
          ]),
        ),
        const SizedBox(height: 10),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            title(t('سياسة التذكرة والإلغاء', 'Ticket and cancellation policy')),
            Text(
                t('تخضع التذكرة لشروط شركة الطيران الناقلة. تأكد من صلاحية جواز السفر (6 أشهر على الأقل) ومن متطلبات الدخول إلى بلد الوجهة قبل إتمام الحجز. رسوم التغيير والإلغاء تُحتسب حسب نوع التعرفة.',
                    'The ticket is subject to the operating carrier\'s rules. Make sure the passport is valid for at least 6 months and check the entry requirements of the destination before booking. Change and cancellation fees depend on the fare type.'),
                style: const TextStyle(
                    fontSize: 13, color: C.muted, height: 1.6)),
          ]),
        ),
      ]),
      bottomNavigationBar: TotalBar(
          total: search.total(flights),
          label: t('متابعة', 'Continue'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => PaymentPage(
                      steps: true,
                      order: Order(
                        type: 'flight',
                        title: flights.length == 1
                            ? search.legs.first.route
                            : '${airportOf(flights.first.from).city} $arrow ${airportOf(flights.first.to).city} (+${flights.length - 1})',
                        subtitle:
                            '${fmtDate(flights.first.dep)} · ${p.label}',
                        date: dateOnly(flights.last.dep),
                        amount: search.total(flights),
                        extra: {
                          if (search.isLive(flights))
                            'fares': [for (final f in flights) f.fare],
                          // For tracking and the day-before reminder.
                          'segments': [
                            for (final f in flights)
                              {
                                'airline': f.airline.code,
                                'number': f.number,
                                'from': f.from,
                                'to': f.to,
                                'dep': f.dep.toIso8601String().substring(0, 16),
                              }
                          ],
                          'travelers': [for (final tr in travelers) tr.forBooking()],
                        },
                        lines: [
                          for (final f in flights)
                            '${f.airline.name} ${f.number} · ${f.from} ${fmtTime(f.dep)} $arrow ${f.to} ${fmtTime(f.arr)} · ${fmtDate(f.dep)}',
                          for (final tr in travelers)
                            '${tr.name} · ${tr.passport}',
                        ],
                      ))))),
    );
  }
}
