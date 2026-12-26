import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../data/tours.dart';
import '../widgets/common.dart';
import 'checkout.dart';
import 'pickers.dart';
import 'support.dart';

/// A tour photo, with the brand arches while it loads or when it cannot.
class TourImage extends StatelessWidget {
  const TourImage(this.tour, {super.key, this.index = 0});
  final Tour tour;
  final int index;

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [C.navyDark, C.navy])),
      child: CustomPaint(
        painter: const ArchPainter(opacity: .12),
        child: Center(
            child: Text(tour.flag, style: const TextStyle(fontSize: 44))),
      ),
    );
    if (index >= tour.photos.length) return blank;
    return Image.network(tour.photos[index].url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: '${tour.title} ${index + 1}',
        frameBuilder: (_, child, frame, sync) =>
            frame == null && !sync ? blank : child,
        errorBuilder: (_, _, _) => blank);
  }
}

class ToursHome extends StatefulWidget {
  const ToursHome({super.key});
  @override
  State<ToursHome> createState() => _ToursHomeState();
}

class _ToursHomeState extends State<ToursHome> {
  // Kept between visits so coming back to the tab shows the list at once.
  static List<Tour>? _cache;
  static bool _linked = false;
  int kind = 0;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (failed) setState(() => failed = false);
    final list = await Api.tours();
    if (!mounted) return;
    setState(() {
      if (list != null) _cache = list;
      failed = list == null && _cache == null;
    });
    // The landing page links straight to one tour: ?service=tours&tour=<id>.
    final linked = list?.where((x) => x.id == launchParams['tour']).firstOrNull;
    if (linked != null && !_linked) {
      _linked = true;
      _open(linked);
    }
  }

  void _open(Tour tour) => Navigator.push(
          context, MaterialPageRoute(builder: (_) => TourPage(tour: tour)))
      .then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final all = _cache;
    final list = (all ?? [])
        .where((x) => kind == 0 || x.group == (kind == 1))
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Pills(
            labels: [
              t('الكل', 'All'),
              t('كروبات بموعد ثابت', 'Group departures'),
              t('رحلات خاصة', 'Private trips'),
            ],
            selected: kind,
            onSelect: (i) => setState(() => kind = i)),
        const SizedBox(height: 14),
        if (failed)
          EmptyState(
              icon: Icons.wifi_off_rounded,
              title: t('تعذّر تحميل الرحلات', 'Could not load the tours'),
              subtitle: t('تحقق من الاتصال بالإنترنت', 'Check your connection'),
              action: t('إعادة المحاولة', 'Try again'),
              onAction: _load)
        else if (all == null)
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 70),
              child: Center(child: CircularProgressIndicator()))
        else if (list.isEmpty)
          EmptyState(
              icon: Icons.tour_rounded,
              title: t('لا توجد رحلات حالياً', 'No tours at the moment')),
        for (final x in list)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: _card(x)),
      ]),
    );
  }

  Widget _card(Tour x) {
    final next = x.departures.where((d) => d.left > 0).firstOrNull;
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => _open(x),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 176,
          child: Stack(fit: StackFit.expand, children: [
            TourImage(x),
            PositionedDirectional(
              top: 12,
              start: 12,
              child: _tag(
                  x.group ? t('كروب', 'Group') : t('رحلة خاصة', 'Private trip'),
                  x.group ? C.navy : C.gold),
            ),
            if (next != null && next.left <= 5)
              PositionedDirectional(
                  top: 12,
                  end: 12,
                  child: _tag(
                      t('باقي ${next.left} مقاعد', '${next.left} seats left'),
                      C.red)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            _meta(Icons.schedule_rounded,
                '${x.length} · ${t('من', 'from')} ${x.from}'),
            const SizedBox(height: 4),
            _meta(
                Icons.event_rounded,
                !x.group
                    ? t('اختر التاريخ الذي يناسبك', 'Any date you choose')
                    : next != null
                        ? '${t('أقرب موعد', 'Next departure')}: ${fmtDate(next.date)}'
                        : x.departures.isEmpty
                            ? t('المواعيد القادمة قريباً', 'New dates coming soon')
                            : t('اكتملت المقاعد', 'Fully booked')),
            const Divider(height: 22),
            Row(children: [
              Expanded(
                child: Text(t('السعر للشخص', 'Per person'),
                    style: const TextStyle(fontSize: 12.5, color: C.muted)),
              ),
              Text(money(x.price),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800, color: C.navy)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _tag(String s, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration:
            BoxDecoration(color: c, borderRadius: BorderRadius.circular(9)),
        child: Text(s,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800)),
      );
}

Widget _meta(IconData i, String s) => Row(children: [
      Icon(i, size: 17, color: C.gold),
      const SizedBox(width: 7),
      Expanded(
          child: Text(s, style: const TextStyle(fontSize: 13, color: C.muted))),
    ]);

// ------------------------------------------------------------------ one tour

class TourPage extends StatefulWidget {
  const TourPage({super.key, required this.tour});
  final Tour tour;
  @override
  State<TourPage> createState() => _TourPageState();
}

class _TourPageState extends State<TourPage> {
  late Tour tour = widget.tour;
  late int adults = tour.group ? 1 : tour.min;
  int kids = 0, singles = 0, page = 0;
  DateTime? date;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    date = tour.departures.where((d) => d.left > 0).firstOrNull?.date;
  }

  Departure? get dep => tour.departures.where((d) => d.date == date).firstOrNull;
  bool get closed => tour.group && !tour.departures.any((d) => d.left > 0);
  int get people => adults + kids;
  int get total =>
      tour.price * adults + tour.child * kids + tour.single * singles;

  Future<void> _book() async {
    if (date == null) {
      return toast(context, t('اختر تاريخ الرحلة', 'Choose a date'));
    }
    if (!tour.group && people < tour.min) {
      return toast(
          context,
          t('أقل عدد لهذه الرحلة ${tour.min} أشخاص',
              'This trip needs at least ${tour.min} people'));
    }
    // Seats may have gone while the page was open, so ask again.
    setState(() => busy = true);
    final fresh = (await Api.tours())?.where((x) => x.id == tour.id).firstOrNull;
    if (!mounted) return;
    setState(() {
      busy = false;
      if (fresh != null) tour = fresh;
    });
    if (tour.group && (dep?.left ?? 0) < people) {
      return toast(
          context,
          (dep?.left ?? 0) == 0
              ? t('اكتملت مقاعد هذا الموعد، اختر موعداً آخر',
                  'This date is full, choose another')
              : t('المتبقي لهذا الموعد ${dep!.left} مقاعد فقط',
                  'Only ${dep!.left} seats are left on this date'));
    }
    final end = date!.add(Duration(days: tour.days - 1));
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PaymentPage(
                order: Order(
                    type: 'tour',
                    title: tour.title,
                    subtitle:
                        '${fmtDate(date!)} · ${t(people == 1 ? 'شخص واحد' : people == 2 ? 'شخصان' : '$people أشخاص', people == 1 ? '1 person' : '$people people')}',
                    date: date!,
                    amount: total,
                    lines: [
                      '${t('الانطلاق', 'Departure')}: ${fmtDate(date!)} · ${tour.from}',
                      '${t('العودة', 'Return')}: ${fmtDate(end)}',
                      '${t('المدة', 'Length')}: ${tour.length}',
                      '${t('البالغون', 'Adults')}: $adults${kids > 0 ? ' · ${t('الأطفال', 'Children')}: $kids' : ''}',
                      if (singles > 0)
                        '${t('غرف مفردة', 'Single rooms')}: $singles',
                      if (tour.hotel.isNotEmpty)
                        '${t('الإقامة', 'Stay')}: ${tour.hotel}',
                    ],
                    extra: {
                      'tour': {
                        'id': tour.id,
                        'date': ymd(date),
                        'adults': adults,
                        'children': kids,
                        'singles': singles,
                      }
                    }))));
  }

  @override
  Widget build(BuildContext context) {
    final credit = page < tour.photos.length ? tour.photos[page] : null;
    return Scaffold(
      appBar: AppBar(title: Text(tour.title)),
      body: ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: 250,
          child: Stack(fit: StackFit.expand, children: [
            PageView.builder(
                onPageChanged: (i) => setState(() => page = i),
                itemCount: tour.photos.isEmpty ? 1 : tour.photos.length,
                itemBuilder: (_, i) => TourImage(tour, index: i)),
            if (tour.photos.length > 1)
              Positioned(
                bottom: 12,
                left: 0,
                right: 0,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < tour.photos.length; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == page ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: Colors.white
                              .withValues(alpha: i == page ? 1 : .6),
                          borderRadius: BorderRadius.circular(4)),
                    )
                ]),
              ),
          ]),
        ),
        if (credit != null && credit.credit.isNotEmpty)
          InkWell(
            onTap: credit.link.isEmpty
                ? null
                : () => launchUrl(Uri.parse(credit.link),
                        mode: LaunchMode.externalApplication)
                    .catchError((_) => false),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text('${t('الصورة', 'Photo')}: ${credit.credit}',
                  style: const TextStyle(fontSize: 11, color: C.muted)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tour.flag} ${tour.title}',
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            _meta(Icons.schedule_rounded, tour.length),
            const SizedBox(height: 5),
            _meta(Icons.place_rounded,
                '${t('الانطلاق من', 'Leaves from')} ${tour.from}'),
            if (tour.hotel.isNotEmpty) ...[
              const SizedBox(height: 5),
              _meta(Icons.hotel_rounded, tour.hotel),
            ],
            if (tour.summary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(tour.summary,
                  style: const TextStyle(fontSize: 14.5, height: 1.7)),
            ],
            const SizedBox(height: 18),
            _dates(),
            if (!closed) ...[
              const SizedBox(height: 12),
              _travelers(),
            ],
            if (tour.itinerary.isNotEmpty) ...[
              const SizedBox(height: 12),
              _program(),
            ],
            if (tour.includes.isNotEmpty) ...[
              const SizedBox(height: 12),
              _checks(t('السعر يشمل', 'Included'), tour.includes,
                  Icons.check_circle_rounded, C.green),
            ],
            if (tour.excludes.isNotEmpty) ...[
              const SizedBox(height: 12),
              _checks(t('السعر لا يشمل', 'Not included'), tour.excludes,
                  Icons.remove_circle_outline_rounded, C.muted),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _ask,
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: C.navy,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: C.line),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
              icon: const Icon(Icons.support_agent_rounded),
              label: Text(t('اسألنا عن هذه الرحلة', 'Ask us about this tour'),
                  style: const TextStyle(
                      fontFamily: 'Almarai', fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: closed
          ? null
          : TotalBar(
              total: total,
              label: t('احجز الآن', 'Book now'),
              busy: busy,
              onTap: _book),
    );
  }

  void _ask() => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => SupportChatPage(
              about: t('بخصوص رحلة «${tour.title}»: ',
                  'About the tour "${tour.title}": '))));

  Widget _heading(String s) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(s,
            style:
                const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
      );

  Widget _dates() {
    if (!tour.group) {
      return AppCard(
        padding: EdgeInsets.zero,
        child: FieldTile(
            icon: Icons.calendar_month_rounded,
            label: t('تاريخ الانطلاق', 'Departure date'),
            value: date == null ? null : fmtDate(date!),
            onTap: () async {
              final r = await pickDates(context,
                  title: t('تاريخ الانطلاق', 'Departure date'),
                  start: date,
                  // Time to book the flights and the hotel.
                  notBefore:
                      dateOnly(DateTime.now()).add(const Duration(days: 7)));
              if (r != null) setState(() => date = r[0]);
            }),
      );
    }
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(t('مواعيد الانطلاق', 'Departure dates')),
        if (tour.departures.isEmpty)
          Text(
              t('لا توجد مواعيد معلنة حالياً. راسلنا لنبلغك بأقرب كروب.',
                  'No dates announced yet. Message us and we will tell you about the next group.'),
              style: const TextStyle(fontSize: 13.5, color: C.muted, height: 1.6)),
        for (final d in tour.departures)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              onTap: d.left == 0 ? null : () => setState(() => date = d.date),
              color: d.date == date ? C.blueSoft : Colors.white,
              border: d.date == date ? C.navy : null,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [
                Icon(
                    d.date == date
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: d.date == date ? C.navy : C.line),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(fmtDate(d.date),
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: d.left == 0 ? C.muted : C.ink)),
                ),
                Text(
                    d.left == 0
                        ? t('مكتمل', 'Full')
                        : t('باقي ${d.left} مقعد', '${d.left} seats left'),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: d.left == 0
                            ? C.muted
                            : d.left <= 5
                                ? C.red
                                : C.green)),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _travelers() => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          Counter(
              title: t('البالغون', 'Adults'),
              subtitle: money(tour.price),
              value: adults,
              min: 1,
              max: 20,
              onChanged: (v) => setState(() {
                    adults = v;
                    if (singles > v) singles = v;
                  })),
          const Divider(),
          Counter(
              title: t('الأطفال', 'Children'),
              subtitle: '${t('أقل من 12 سنة', 'Under 12')} · ${money(tour.child)}',
              value: kids,
              onChanged: (v) => setState(() => kids = v)),
          if (tour.single > 0) ...[
            const Divider(),
            Counter(
                title: t('غرفة مفردة', 'Single room'),
                subtitle: '+ ${money(tour.single)}',
                value: singles,
                max: adults,
                onChanged: (v) => setState(() => singles = v)),
          ],
        ]),
      );

  Widget _program() {
    final days = tour.itinerary;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(t('برنامج الرحلة', 'Day by day')),
        for (var i = 0; i < days.length; i++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      color: C.goldSoft, shape: BoxShape.circle),
                  child: Text('${i + 1}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: C.navy)),
                ),
                if (i < days.length - 1)
                  Expanded(child: Container(width: 2, color: C.goldSoft)),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3, bottom: 16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(days[i].$1,
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w800)),
                        if (days[i].$2.isNotEmpty)
                          Text(days[i].$2,
                              style: const TextStyle(
                                  fontSize: 13, color: C.muted, height: 1.6)),
                      ]),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _checks(String title, List<String> items, IconData icon, Color c) =>
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _heading(title),
          for (final x in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 18, color: c),
                const SizedBox(width: 9),
                Expanded(
                    child: Text(x,
                        style: const TextStyle(fontSize: 13.5, height: 1.4))),
              ]),
            ),
        ]),
      );
}
