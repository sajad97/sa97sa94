import 'package:flutter/material.dart';

import '../core/app.dart';
import '../data/mock.dart';
import '../data/places.dart';
import '../widgets/common.dart';
import 'checkout.dart';
import 'flights.dart' show arrow;
import 'home.dart';
import 'pickers.dart';

// -------------------------------------------------------------------- hotels

class HotelsHome extends StatefulWidget {
  const HotelsHome({super.key});
  @override
  State<HotelsHome> createState() => _HotelsHomeState();
}

class _HotelsHomeState extends State<HotelsHome> {
  Airport? city;
  DateTime? checkIn, checkOut;
  int adults = 2, kids = 0, rooms = 1;

  @override
  void initState() {
    super.initState();
    // Prefill from the landing page's search box.
    final code = launchParams['city'];
    city = airports.where((a) => a.code == code).firstOrNull;
    checkIn = launchDate('date');
    final out = launchDate('ret');
    if (checkIn != null && out != null && out.isAfter(checkIn!)) {
      checkOut = out;
    } else {
      checkIn = null;
    }
  }

  String get guests =>
      '$adults ${t('بالغ', 'Adults')}${kids > 0 ? '، $kids ${t('طفل', 'Children')}' : ''} · $rooms ${t('غرفة', rooms == 1 ? 'Room' : 'Rooms')}';

  Future<void> _guests() async {
    var a = adults, k = kids, r = rooms;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Counter(
                  title: t('البالغون', 'Adults'),
                  subtitle: t('أكبر من 12 سنة', 'More than 12 years'),
                  value: a,
                  min: 1,
                  onChanged: (v) => set(() => a = v)),
              Counter(
                  title: t('الأطفال', 'Children'),
                  subtitle: t('حتى 12 سنة', 'Up to 12 years'),
                  value: k,
                  onChanged: (v) => set(() => k = v)),
              Counter(
                  title: t('الغرف', 'Rooms'),
                  subtitle: t('عدد الغرف المطلوبة', 'Number of rooms'),
                  value: r,
                  min: 1,
                  max: 5,
                  onChanged: (v) => set(() => r = v)),
              const SizedBox(height: 12),
              PrimaryButton(t('تأكيد', 'Confirm'),
                  onTap: () => Navigator.pop(context, true)),
            ]),
          ),
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        adults = a;
        kids = k;
        rooms = r;
      });
    }
  }

  void _search() {
    if (city == null) {
      return toast(context, t('اختر الوجهة', 'Choose a destination'));
    }
    if (checkIn == null || checkOut == null) {
      return toast(context, t('اختر تواريخ الإقامة', 'Choose your stay dates'));
    }
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => HotelResults(
                city: city!,
                checkIn: checkIn!,
                checkOut: checkOut!,
                rooms: rooms,
                guests: guests)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              FieldTile(
                  icon: Icons.place_rounded,
                  label: t('إلى أين تذهب؟', 'Where are you going?'),
                  value: city == null
                      ? null
                      : '${city!.city}، ${countryOf(city!.country).name}',
                  onTap: () async {
                    final a = await pickAirport(context,
                        origin: false, cityOnly: true);
                    if (a != null) setState(() => city = a);
                  }),
              const Divider(indent: 64),
              FieldTile(
                  icon: Icons.date_range_rounded,
                  label: t('تواريخ الإقامة', 'Select dates'),
                  value: checkIn == null || checkOut == null
                      ? null
                      : '${fmtShort(checkIn!)} $arrow ${fmtShort(checkOut!)} · ${checkOut!.difference(checkIn!).inDays} ${t('ليالٍ', 'nights')}',
                  onTap: () async {
                    final r = await pickDates(context,
                        title: t('تواريخ الإقامة', 'Stay dates'),
                        range: true,
                        start: checkIn,
                        end: checkOut);
                    if (r != null) {
                      setState(() {
                        checkIn = r[0];
                        checkOut = r[1];
                      });
                    }
                  }),
              const Divider(indent: 64),
              FieldTile(
                  icon: Icons.group_rounded,
                  label: t('الضيوف', 'Guests'),
                  value: guests,
                  onTap: _guests),
            ]),
          ),
          const SizedBox(height: 14),
          PrimaryButton(t('ابحث عن فنادق', 'Search hotels'),
              icon: Icons.search_rounded, onTap: _search),
        ]),
      ),
      const PromoBanners(),
    ]);
  }
}

class HotelResults extends StatefulWidget {
  const HotelResults(
      {super.key,
      required this.city,
      required this.checkIn,
      required this.checkOut,
      required this.rooms,
      required this.guests});
  final Airport city;
  final DateTime checkIn, checkOut;
  final int rooms;
  final String guests;
  @override
  State<HotelResults> createState() => _HotelResultsState();
}

class _HotelResultsState extends State<HotelResults> {
  bool loading = true;
  late final hotels = genHotels(widget.city);
  int get nights => widget.checkOut.difference(widget.checkIn).inDays;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t('فنادق', 'Hotels in')} ${widget.city.city}'),
          Text(
              '${fmtShort(widget.checkIn)} $arrow ${fmtShort(widget.checkOut)} · ${widget.guests}',
              style: const TextStyle(
                  fontSize: 12, color: C.muted, fontWeight: FontWeight.w500)),
        ]),
      ),
      body: loading
          ? const Skeleton()
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: hotels.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _card(hotels[i]),
            ),
    );
  }

  Widget _card(Hotel h) {
    final total = h.price * nights * widget.rooms;
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => PaymentPage(
                  order: Order(
                      type: 'hotel',
                      title: '${h.name} · ${widget.city.city}',
                      subtitle:
                          '${fmtDate(widget.checkIn)} · $nights ${t('ليالٍ', 'nights')}',
                      date: widget.checkOut,
                      amount: total,
                      lines: [
                        '${t('الدخول', 'Check-in')}: ${fmtDate(widget.checkIn)}',
                        '${t('الخروج', 'Check-out')}: ${fmtDate(widget.checkOut)}',
                        widget.guests,
                      ])))),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 96,
            color: Color(h.tint),
            child: CustomPaint(
              painter: const ArchPainter(opacity: .16),
              child: const Center(
                  child: Icon(Icons.apartment_rounded,
                      size: 40, color: Colors.white)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(h.name,
                            style: const TextStyle(
                                fontSize: 15.5, fontWeight: FontWeight.w800)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                            color: C.navy,
                            borderRadius: BorderRadius.circular(7)),
                        child: Text(h.rating.toStringAsFixed(1),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800)),
                      ),
                    ]),
                    Row(children: [
                      for (var i = 0; i < h.stars; i++)
                        const Icon(Icons.star_rounded, size: 15, color: C.gold),
                      const SizedBox(width: 6),
                      Text(h.area,
                          style:
                              const TextStyle(fontSize: 12, color: C.muted)),
                    ]),
                    const SizedBox(height: 6),
                    Text(h.perks.join(' · '),
                        style: const TextStyle(fontSize: 11.5, color: C.green)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: Text(
                            '${money(h.price)} / ${t('ليلة', 'night')}',
                            style:
                                const TextStyle(fontSize: 12, color: C.muted)),
                      ),
                      Text(money(total),
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: C.navy)),
                    ]),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------- eSIM

class EsimHome extends StatefulWidget {
  const EsimHome({super.key});
  @override
  State<EsimHome> createState() => _EsimHomeState();
}

class _EsimHomeState extends State<EsimHome> {
  int tab = 0;
  String q = '';

  void _plans(EsimItem item) {
    var pick = 1;
    showModalBottomSheet(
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
                  Row(children: [
                    Text(item.flag, style: const TextStyle(fontSize: 26)),
                    const SizedBox(width: 10),
                    Text('eSIM · ${item.name}',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 4),
                  Text(t('اختر الباقة المناسبة', 'Choose your data package'),
                      style: const TextStyle(color: C.muted, fontSize: 13)),
                  const SizedBox(height: 12),
                  for (var i = 0; i < esimPlans.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        onTap: () => set(() => pick = i),
                        border: pick == i ? C.navy : null,
                        color: pick == i ? C.blueSoft : Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        child: Row(children: [
                          Icon(
                              pick == i
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              color: pick == i ? C.navy : C.line),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                                _planLabel(esimPlans[i]),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ),
                          Text(money(_price(item, esimPlans[i])),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, color: C.navy)),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 8),
                  PrimaryButton(t('شراء الباقة', 'Buy package'), onTap: () {
                    final p = esimPlans[pick];
                    Navigator.pop(context);
                    Navigator.push(
                        this.context,
                        MaterialPageRoute(
                            builder: (_) => PaymentPage(
                                order: Order(
                                    type: 'esim',
                                    title: 'eSIM · ${item.name}',
                                    subtitle: _planLabel(p),
                                    date: dateOnly(DateTime.now())
                                        .add(Duration(days: p.days)),
                                    amount: _price(item, p),
                                    lines: [
                                      t('بيانات فقط، تُفعَّل عند أول اتصال',
                                          'Data only, starts on first connection')
                                    ]))));
                  }),
                ]),
          ),
        ),
      ),
    );
  }

  String _planLabel(EsimPlan p) => t('${p.gb} جيجابايت · ${p.days} يوماً',
      '${p.gb} GB · ${p.days} days');

  int _price(EsimItem item, EsimPlan p) =>
      (item.from * p.factor / 500).round() * 500;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      t('محلية', 'Local'),
      t('إقليمية', 'Regional'),
      t('عالمية', 'Global'),
      t('الأكثر طلباً', 'Popular')
    ];
    final heads = [
      (t('شرائح eSIM محلية', 'Local eSIMs'),
          t('ابقَ متصلاً في بلد واحد بباقات تبدأ من السعر الظاهر.',
              'Stay connected in one country, with packages starting at the price shown.')),
      (t('شرائح eSIM إقليمية', 'Regional eSIMs'),
          t('شريحة واحدة تغطي عدة دول في المنطقة نفسها.',
              'One eSIM covering several countries in the same region.')),
      (t('شرائح eSIM عالمية', 'Global eSIMs'),
          t('تغطية عالمية بشريحة واحدة، بباقات تبدأ من السعر الظاهر.',
              'Worldwide coverage on a single eSIM, with packages starting at the price shown.')),
      (t('الشرائح الأكثر طلباً', 'Popular eSIMs'),
          t('الوجهات التي يختارها المسافرون أكثر.',
              'The destinations travellers pick most.')),
    ];
    final source = [esimLocal, esimRegional, esimGlobal, esimPopular][tab];
    final list = source
        .where((e) =>
            q.isEmpty || e.ar.contains(q) || e.en.toLowerCase().contains(q))
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Pills(
            labels: tabs,
            selected: tab,
            onSelect: (i) => setState(() => tab = i)),
        const SizedBox(height: 14),
        Text(heads[tab].$1,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(heads[tab].$2,
            style: const TextStyle(fontSize: 13, color: C.muted, height: 1.5)),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
          decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
              hintText: t('إلى أين تذهب؟', 'Where are you going?')),
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(22),
                child: Text(t('لا توجد نتائج', 'No results'),
                    style: const TextStyle(color: C.muted)),
              ),
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const Divider(indent: 56),
              ListTile(
                onTap: () => _plans(list[i]),
                leading:
                    Text(list[i].flag, style: const TextStyle(fontSize: 24)),
                title: Text(list[i].name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                subtitle: list[i].note.isEmpty
                    ? null
                    : Text('${list[i].note} ${t('دولة', 'countries')}',
                        style: const TextStyle(fontSize: 12, color: C.muted)),
                trailing: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '${t('من', 'From')} ',
                        style: const TextStyle(color: C.muted, fontSize: 12)),
                    TextSpan(
                        text: money(list[i].from),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: C.navy)),
                  ]),
                ),
              ),
            ]
          ]),
        ),
        const SizedBox(height: 22),
        Text(t('الأسئلة الشائعة', 'Frequently asked questions'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Column(children: [
              for (final f in esimFaq)
                ExpansionTile(
                  iconColor: C.navy,
                  collapsedIconColor: C.muted,
                  title: Text(t(f[0], f[1]),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedAlignment: AlignmentDirectional.centerStart,
                  children: [
                    Text(t(f[2], f[3]),
                        style: const TextStyle(
                            fontSize: 13, color: C.muted, height: 1.6))
                  ],
                )
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------- visa

class VisaHome extends StatefulWidget {
  const VisaHome({super.key});
  @override
  State<VisaHome> createState() => _VisaHomeState();
}

class _VisaHomeState extends State<VisaHome> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final list = visaOffers.where((v) {
      final c = countryOf(v.country);
      return q.isEmpty || c.ar.contains(q) || c.en.toLowerCase().contains(q);
    }).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
          decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
              hintText: t('إلى أين تذهب؟', 'Where are you going?')),
        ),
        const SizedBox(height: 18),
        Text(t('الوجهات الأكثر طلباً', 'Frequent destinations'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (list.isEmpty)
          EmptyState(
              icon: Icons.travel_explore_rounded,
              title: t('لا توجد نتائج', 'No results')),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 218),
          itemCount: list.length,
          itemBuilder: (_, i) => _card(list[i], i),
        ),
      ]),
    );
  }

  Widget _card(VisaOffer v, int i) {
    final c = countryOf(v.country);
    const tints = [C.navy, C.blue, C.gold];
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => VisaPage(offer: v))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          height: 84,
          width: double.infinity,
          color: tints[i % 3],
          child: CustomPaint(
            painter: const ArchPainter(opacity: .16),
            child: Center(
                child: Text(c.flag, style: const TextStyle(fontSize: 40))),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  Text(v.type,
                      style: const TextStyle(fontSize: 12.5, color: C.muted)),
                  Text(
                      '${t('الإنجاز خلال', 'Process time')} ${v.days} ${t('أيام عمل', 'working days')}',
                      style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  const Spacer(),
                  Text(t('يبدأ من', 'Prices start from'),
                      style: const TextStyle(fontSize: 11, color: C.muted)),
                  Text(money(v.price),
                      style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: C.navy)),
                ]),
          ),
        ),
      ]),
    );
  }
}

class VisaPage extends StatefulWidget {
  const VisaPage({super.key, required this.offer});
  final VisaOffer offer;
  @override
  State<VisaPage> createState() => _VisaPageState();
}

class _VisaPageState extends State<VisaPage> {
  int count = 1;
  DateTime? travel;

  @override
  Widget build(BuildContext context) {
    final v = widget.offer;
    final c = countryOf(v.country);
    final reqs = [
      t('صورة جواز السفر (صالح 6 أشهر على الأقل)',
          'Passport copy (valid for at least 6 months)'),
      t('صورة شخصية حديثة بخلفية بيضاء',
          'Recent personal photo with a white background'),
      t('حجز طيران وفندق (نساعدك بتأمينهما)',
          'Flight and hotel booking (we can arrange both)'),
    ];
    Widget fact(IconData i, String a, String b) => Expanded(
          child: Column(children: [
            Icon(i, color: C.gold),
            const SizedBox(height: 6),
            Text(b,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
            Text(a,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: C.muted)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text('${t('فيزا', 'Visa')} ${c.name}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          height: 130,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient:
                  const LinearGradient(colors: [C.navyDark, C.navy])),
          child: CustomPaint(
            painter: const ArchPainter(opacity: .1),
            child: Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(c.flag, style: const TextStyle(fontSize: 46)),
                const SizedBox(width: 14),
                Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800)),
                      Text(v.type,
                          style: const TextStyle(color: C.gold, fontSize: 14)),
                    ]),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Row(children: [
            fact(Icons.schedule_rounded, t('مدة الإنجاز', 'Process time'),
                '${v.days} ${t('أيام عمل', 'working days')}'),
            fact(Icons.event_available_rounded, t('مدة الإقامة', 'Stay'),
                '${v.stay} ${t('يوماً', 'days')}'),
            fact(Icons.login_rounded, t('الدخول', 'Entry'),
                t('دخول واحد', 'Single entry')),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('المستندات المطلوبة', 'Required documents'),
                style:
                    const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final r in reqs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_outline_rounded,
                          size: 18, color: C.green),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(r,
                              style: const TextStyle(
                                  fontSize: 13.5, height: 1.4))),
                    ]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: Column(children: [
            Counter(
                title: t('عدد المتقدمين', 'Applicants'),
                subtitle: t('السعر للشخص الواحد', 'Price is per person'),
                value: count,
                min: 1,
                onChanged: (x) => setState(() => count = x)),
            const Divider(),
            FieldTile(
                icon: Icons.calendar_month_rounded,
                label: t('تاريخ السفر المتوقع', 'Expected travel date'),
                value: travel == null ? null : fmtDate(travel!),
                onTap: () async {
                  final r = await pickDates(context,
                      title: t('تاريخ السفر', 'Travel date'),
                      start: travel,
                      notBefore: dateOnly(DateTime.now())
                          .add(Duration(days: v.days + 1)));
                  if (r != null) setState(() => travel = r[0]);
                }),
          ]),
        ),
      ]),
      bottomNavigationBar: TotalBar(
          total: v.price * count,
          label: t('تقديم الطلب', 'Apply'),
          onTap: () {
            if (travel == null) {
              return toast(
                  context, t('اختر تاريخ السفر', 'Choose your travel date'));
            }
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => PaymentPage(
                        order: Order(
                            type: 'visa',
                            title: '${t('فيزا', 'Visa')} ${c.name} · ${v.type}',
                            subtitle:
                                '$count ${t('متقدم', 'applicant(s)')} · ${fmtDate(travel!)}',
                            date: travel!,
                            amount: v.price * count,
                            lines: [
                              '${t('مدة الإنجاز', 'Process time')}: ${v.days} ${t('أيام عمل', 'working days')}',
                            ]))));
          }),
    );
  }
}
