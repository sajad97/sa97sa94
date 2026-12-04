import 'package:flutter/material.dart';

import '../core/app.dart';
import '../data/places.dart';
import '../widgets/common.dart';

// ------------------------------------------------------------ airport picker

Future<Airport?> pickAirport(BuildContext context,
        {required bool origin, bool cityOnly = false}) =>
    Navigator.push<Airport>(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => AirportPicker(origin: origin, cityOnly: cityOnly)));

class AirportPicker extends StatefulWidget {
  const AirportPicker({super.key, required this.origin, this.cityOnly = false});
  final bool origin, cityOnly;
  @override
  State<AirportPicker> createState() => _AirportPickerState();
}

class _AirportPickerState extends State<AirportPicker> {
  String q = '';
  String region = 'me';

  @override
  Widget build(BuildContext context) {
    final title = widget.cityOnly
        ? t('إلى أين تذهب؟', 'Where are you going?')
        : widget.origin
            ? t('المغادرة من', 'Fly from')
            : t('الوجهة', 'Flying to');
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          SheetHeader(title),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
                hintText: widget.cityOnly
                    ? t('ابحث عن مدينة', 'Search a city')
                    : widget.origin
                        ? t('أدخل مدينة المغادرة', 'Enter your origin')
                        : t('أدخل وجهتك', 'Enter your destination'),
              ),
            ),
          ),
          Expanded(child: q.isEmpty ? _browse() : _results()),
        ]),
      ),
    );
  }

  Widget _results() {
    final hits = airports
        .where((a) =>
            a.cityAr.contains(q) ||
            a.cityEn.toLowerCase().contains(q) ||
            a.code.toLowerCase().contains(q) ||
            a.airEn.toLowerCase().contains(q) ||
            a.airAr.contains(q))
        .toList();
    if (hits.isEmpty) {
      return EmptyState(
          icon: Icons.travel_explore_rounded,
          title: t('لا توجد نتائج', 'No results'),
          subtitle: t('جرّب اسم مدينة أو رمز مطار آخر',
              'Try another city name or airport code'));
    }
    return ListView.separated(
      itemCount: hits.length,
      separatorBuilder: (_, _) => const Divider(indent: 60),
      itemBuilder: (_, i) {
        final a = hits[i];
        return ListTile(
          leading: const Icon(Icons.flight_takeoff_rounded, color: C.blue),
          title: Text('${a.airport} (${a.code})',
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
          subtitle: Text('${a.city}، ${countryOf(a.country).name}',
              style: const TextStyle(color: C.muted, fontSize: 12.5)),
          onTap: () => Navigator.pop(context, a),
        );
      },
    );
  }

  Widget _browse() {
    final popular = widget.origin ? popularFrom : popularTo;
    final recent = <String>{
      for (final r in app.recents) widget.origin ? r.from : r.to
    }.take(3).toList();
    final inRegion = countries.where((c) => c.region == region).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (recent.isNotEmpty) ...[
        _label(t('عمليات البحث الأخيرة', 'Recent searches')),
        for (final code in recent)
          ListTile(
            dense: true,
            leading: const Icon(Icons.history_rounded, color: C.muted),
            title: Text('${airportOf(code).city} ($code)',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () => Navigator.pop(context, airportOf(code)),
          ),
      ],
      _label(t('المدن الأكثر طلباً', 'Popular cities')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final code in popular)
            ActionChip(
              label: Text(airportOf(code).city),
              backgroundColor: C.goldSoft,
              side: BorderSide.none,
              labelStyle: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                  color: C.navy),
              onPressed: () => Navigator.pop(context, airportOf(code)),
            )
        ]),
      ),
      const SizedBox(height: 14),
      const Divider(thickness: 6, color: C.bg, height: 6),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 112,
            color: C.bg,
            child: ListView(children: [
              for (final r in regions)
                InkWell(
                  onTap: () => setState(() => region = r.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 8),
                    decoration: BoxDecoration(
                      color: r.id == region ? Colors.white : null,
                      border: BorderDirectional(
                          start: BorderSide(
                              width: 3,
                              color: r.id == region
                                  ? C.gold
                                  : Colors.transparent)),
                    ),
                    child: Text(r.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: r.id == region
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: r.id == region ? C.navy : C.muted)),
                  ),
                )
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              for (final c in inRegion) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: Row(children: [
                    Text(c.flag, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    Text(c.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14.5)),
                  ]),
                ),
                for (final a in airports.where((a) => a.country == c.code))
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.place_outlined,
                        size: 20, color: C.blue),
                    title: Text(a.city,
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w500)),
                    trailing: Text(a.code,
                        style: const TextStyle(
                            color: C.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.pop(context, a),
                  ),
              ]
            ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: Text(s,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      );
}

// ------------------------------------------------------------------ calendar

/// Returns the picked dates: one for single mode, two for range mode.
Future<List<DateTime>?> pickDates(BuildContext context,
        {required String title,
        bool range = false,
        DateTime? start,
        DateTime? end,
        DateTime? notBefore}) =>
    Navigator.push<List<DateTime>>(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => CalendarPage(
                title: title,
                range: range,
                start: start,
                end: end,
                notBefore: notBefore)));

class CalendarPage extends StatefulWidget {
  const CalendarPage(
      {super.key,
      required this.title,
      this.range = false,
      this.start,
      this.end,
      this.notBefore});
  final String title;
  final bool range;
  final DateTime? start, end, notBefore;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime? a = widget.start, b = widget.end;
  late final today = dateOnly(DateTime.now());
  late final first = widget.notBefore ?? today;

  void _tap(DateTime d) {
    setState(() {
      if (!widget.range) {
        a = d;
      } else if (a == null || b != null || d.isBefore(a!)) {
        a = d;
        b = null;
      } else if (d != a) {
        b = d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Week starts on Sunday; Friday and Saturday are the weekend.
    final heads = app.isAr
        ? ['أحد', 'اثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت']
        : ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
    final ready = a != null && (!widget.range || b != null);
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(children: [
          SheetHeader(widget.title),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                    child: Text(heads[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: i >= 5 ? C.gold : C.muted)))
            ]),
          ),
          const SizedBox(height: 6),
          const Divider(),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: 12,
              itemBuilder: (_, i) =>
                  _month(DateTime(today.year, today.month + i)),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: C.line))),
            child: Column(children: [
              Row(children: [
                _pill(widget.range ? t('الذهاب', 'Departure') : widget.title, a),
                if (widget.range) ...[
                  const SizedBox(width: 10),
                  _pill(t('العودة', 'Return'), b),
                ]
              ]),
              const SizedBox(height: 12),
              PrimaryButton(t('تأكيد التاريخ', 'Confirm date'),
                  onTap: ready
                      ? () => Navigator.pop(
                          context, [a!, if (widget.range) b!])
                      : null),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _pill(String label, DateTime? d) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
              color: C.bg,
              borderRadius: BorderRadius.circular(12),
              border: BorderDirectional(
                  start: BorderSide(
                      color: d == null ? C.line : C.gold, width: 3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11.5, color: C.muted)),
            Text(d == null ? t('اختر', 'Select') : fmtDate(d),
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
      );

  Widget _month(DateTime m) {
    final days = DateUtils.getDaysInMonth(m.year, m.month);
    final lead = DateTime(m.year, m.month, 1).weekday % 7; // Sunday = 0
    final cells = lead + days;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
        child: Row(children: [
          Expanded(
              child: Text(monthName(m.month),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800))),
          Text('${m.year}',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: C.muted)),
        ]),
      ),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7, mainAxisExtent: 46),
        itemCount: cells,
        itemBuilder: (_, i) {
          if (i < lead) return const SizedBox();
          final d = DateTime(m.year, m.month, i - lead + 1);
          final off = d.isBefore(first);
          final sel = d == a || d == b;
          final mid = a != null && b != null && d.isAfter(a!) && d.isBefore(b!);
          final weekend = i % 7 >= 5;
          return GestureDetector(
            onTap: off ? null : () => _tap(d),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? C.navy : (mid ? C.blueSoft : null),
                borderRadius: BorderRadius.circular(12),
                border: d == today && !sel ? Border.all(color: C.gold) : null,
              ),
              child: Text('${d.day}',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      color: sel
                          ? Colors.white
                          : off
                              ? C.line
                              : weekend
                                  ? C.gold
                                  : C.ink)),
            ),
          );
        },
      ),
    ]);
  }
}

// ----------------------------------------------------------- travellers sheet

class Pax {
  Pax({this.adults = 1, this.children = 0, this.infants = 0, this.cabin = 0});
  int adults, children, infants, cabin;
  int get total => adults + children + infants;
  Pax copy() => Pax(
      adults: adults, children: children, infants: infants, cabin: cabin);

  static List<String> get cabins => [
        t('الاقتصادية', 'Economy'),
        t('رجال الأعمال', 'Business'),
        t('الدرجة الأولى', 'First Class')
      ];
  String get label =>
      '$total ${total == 1 ? t('مسافر', 'Traveler') : t('مسافرين', 'Travelers')}${t('،', ',')} ${cabins[cabin]}';
}

Future<Pax?> pickPax(BuildContext context, Pax current) {
  final p = current.copy();
  return showModalBottomSheet<Pax>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('المسافرون', 'Travelers'),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Counter(
                    title: t('بالغ', 'Adult'),
                    subtitle: t('أكبر من 12 سنة', 'More than 12 years'),
                    value: p.adults,
                    min: 1,
                    onChanged: (v) => set(() {
                          p.adults = v;
                          if (p.infants > v) p.infants = v;
                        })),
                Counter(
                    title: t('طفل', 'Child'),
                    subtitle: t('من 2 إلى 12 سنة', '2 to 12 years old'),
                    value: p.children,
                    onChanged: (v) => set(() => p.children = v)),
                Counter(
                    title: t('رضيع', 'Infant'),
                    subtitle: t('أقل من سنتين', 'Less than 2 years old'),
                    value: p.infants,
                    max: p.adults,
                    onChanged: (v) => set(() => p.infants = v)),
                const Divider(height: 24),
                Text(t('درجة السفر', 'Cabin class'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: ChoiceChip(
                          label: SizedBox(
                              width: double.infinity,
                              child: Text(Pax.cabins[i],
                                  textAlign: TextAlign.center)),
                          selected: p.cabin == i,
                          showCheckmark: false,
                          selectedColor: C.navy,
                          backgroundColor: C.bg,
                          side: BorderSide.none,
                          labelStyle: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: p.cabin == i ? Colors.white : C.ink),
                          onSelected: (_) => set(() => p.cabin = i),
                        ),
                      ),
                    )
                ]),
                const SizedBox(height: 18),
                PrimaryButton(t('تأكيد', 'Confirm'),
                    onTap: () => Navigator.pop(context, p)),
              ]),
        ),
      ),
    ),
  );
}
