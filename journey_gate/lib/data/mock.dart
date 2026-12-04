// Sample data. Everything here is generated locally so the app can be used
// end to end without a booking backend; replace with real API calls later.
import 'dart:math';

import '../core/app.dart';
import 'places.dart';

// ------------------------------------------------------------------- flights

class Airline {
  const Airline(this.code, this.ar, this.en, this.hub, this.tint);
  final String code, ar, en, hub;
  final int tint;
  String get name => t(ar, en);
}

const airlines = [
  Airline('IA', 'الخطوط الجوية العراقية', 'Iraqi Airways', 'BGW', 0xFF2E7D5B),
  Airline('RJ', 'الملكية الأردنية', 'Royal Jordanian', 'AMM', 0xFF8C6B3F),
  Airline('TK', 'الخطوط التركية', 'Turkish Airlines', 'IST', 0xFFB8323A),
  Airline('G9', 'العربية للطيران', 'Air Arabia', 'SHJ', 0xFFC0473F),
  Airline('FZ', 'فلاي دبي', 'flydubai', 'DXB', 0xFF2F6FA8),
  Airline('QR', 'الخطوط القطرية', 'Qatar Airways', 'DOH', 0xFF6B2545),
  Airline('ME', 'طيران الشرق الأوسط', 'Middle East Airlines', 'BEY', 0xFF1F7A72),
  Airline('MS', 'مصر للطيران', 'EgyptAir', 'CAI', 0xFF1D3F65),
];

class Flight {
  Flight({
    required this.airline,
    required this.number,
    required this.from,
    required this.to,
    required this.dep,
    required this.minutes,
    required this.price,
    this.via,
    this.layover = 0,
    this.baggage = 30,
    this.refundable = true,
    this.seatsLeft = 9,
    this.offer,
    this.total,
    this.arrAt,
    this.bags,
    this.fare,
  });
  final Airline airline;
  final String number, from, to;
  final DateTime dep;
  final int minutes, price, layover, baggage, seatsLeft;
  final String? via;
  final bool refundable;

  /// Set for live fares: the supplier's offer id, the price in IQD for all
  /// travelers, the local arrival time, checked bags (pieces) and the
  /// supplier's own amount, kept for the agency.
  final String? offer;
  final int? total;
  final DateTime? arrAt;
  final int? bags;
  final Map<String, dynamic>? fare;
  bool get live => offer != null;

  String get baggageLabel => bags == null
      ? '$baggage ${t('كغ', 'kg')}'
      : bags == 0
          ? t('بدون حقيبة مسجّلة', 'No checked bag')
          : t('$bags حقيبة مسجّلة', '$bags checked bag${bags! > 1 ? 's' : ''}');

  DateTime get arr => arrAt ?? dep.add(Duration(minutes: minutes));
  bool get direct => via == null;
  int get dayShift => dateOnly(arr).difference(dateOnly(dep)).inDays;
}

const _tints = [0xFF1D3F65, 0xFF2E7D5B, 0xFF8C6B3F, 0xFFB8323A, 0xFF2F6FA8, 0xFF6B2545, 0xFF1F7A72];

/// A flight from the server's live search.
Flight liveFlight(Map<String, dynamic> j) {
  final code = '${j['airline']['code']}';
  final known = airlines.where((a) => a.code == code);
  final name = '${j['airline']['name']}';
  return Flight(
    airline: known.isNotEmpty
        ? known.first
        : Airline(code, name, name, '', _tints[code.hashCode % _tints.length]),
    number: j['number'],
    from: j['from'],
    to: j['to'],
    dep: DateTime.parse(j['dep']),
    arrAt: DateTime.parse(j['arr']),
    minutes: j['minutes'],
    price: j['total'],
    total: j['total'],
    via: j['via'],
    layover: j['layover'] ?? 0,
    bags: j['bags'],
    refundable: j['refundable'] == true,
    seatsLeft: 9,
    offer: j['offer'],
    fare: {
      'offer': j['offer'],
      'amount': j['amount'],
      'currency': j['currency'],
      'expires': j['expires'],
      'flight': j['number'],
    },
  );
}

int _seed(String a, String b, DateTime d) {
  var h = 17;
  for (final c in '$a$b${d.year}-${d.month}-${d.day}'.codeUnits) {
    h = (h * 31 + c) & 0x3fffffff;
  }
  return h;
}

/// 0 = domestic, 1 = regional, 2 = long haul.
int _haul(String from, String to) {
  final a = countryOf(airportOf(from).country);
  final b = countryOf(airportOf(to).country);
  if (a.code == b.code) return 0;
  if (a.region == 'me' && b.region == 'me') return 1;
  return 2;
}

List<Flight> genFlights(String from, String to, DateTime date) {
  if (from == to) return [];
  final r = Random(_seed(from, to, date));
  final haul = _haul(from, to);
  final base = [95000, 240000, 720000][haul] + r.nextInt([40, 120, 380][haul]) * 1000;
  final flyMin = [60, 150, 420][haul] + r.nextInt([25, 70, 180][haul]);
  final count = 5 + r.nextInt(5);
  final out = <Flight>[];
  for (var i = 0; i < count; i++) {
    final al = airlines[r.nextInt(airlines.length)];
    // Direct when the airline is based at either end, or on short hops.
    final canDirect = al.hub == from || al.hub == to || haul == 0;
    final direct = canDirect && (i == 0 || r.nextInt(3) > 0) && haul < 2;
    final via = direct || al.hub == from || al.hub == to ? null : al.hub;
    final isDirect = via == null;
    final layover = isDirect ? 0 : 45 + r.nextInt(18) * 30;
    final minutes = isDirect ? flyMin : flyMin + 70 + layover;
    final dep = DateTime(date.year, date.month, date.day, 4 + r.nextInt(19),
        r.nextInt(12) * 5);
    final price = base +
        i * (8 + r.nextInt(30)) * 1000 +
        (isDirect ? 0 : 20000 + r.nextInt(60) * 1000);
    out.add(Flight(
      airline: al,
      number: '${al.code}${100 + r.nextInt(880)}',
      from: from,
      to: to,
      dep: dep,
      minutes: minutes,
      price: (price ~/ 1000) * 1000,
      via: via,
      layover: layover,
      baggage: [20, 23, 30, 30][r.nextInt(4)],
      refundable: r.nextInt(4) > 0,
      seatsLeft: 2 + r.nextInt(12),
    ));
  }
  out.sort((a, b) => a.price.compareTo(b.price));
  return out;
}

int? cheapestOn(String from, String to, DateTime d) {
  final f = genFlights(from, to, d);
  return f.isEmpty ? null : f.first.price;
}

class Deal {
  const Deal(this.from, this.to, this.inDays);
  final String from, to;
  final int inDays;
}

const dealsBudget = [
  Deal('BGW', 'BSR', 5),
  Deal('BGW', 'IST', 5),
  Deal('NJF', 'BEY', 7),
  Deal('BGW', 'AMM', 9),
  Deal('EBL', 'DXB', 6),
];
const dealsSoon = [
  Deal('BGW', 'MCT', 1),
  Deal('BGW', 'ESB', 1),
  Deal('BSR', 'DXB', 1),
  Deal('NJF', 'MHD', 1),
];

// -------------------------------------------------------------------- hotels

class Hotel {
  Hotel(this.name, this.area, this.stars, this.rating, this.price, this.perks,
      this.tint);
  final String name, area;
  final int stars, price, tint;
  final double rating;
  final List<String> perks;
}

List<Hotel> genHotels(Airport city) {
  final r = Random(_seed(city.code, 'H', DateTime(2026)));
  final names = app.isAr
      ? ['فندق البوابة', 'القصر الذهبي', 'نُزل القنطرة', 'فندق الرحّالة',
          'ريزيدنس النخيل', 'فندق الواحة', 'جراند ${city.cityAr}', 'بيت المسافر']
      : ['Gate Hotel', 'Golden Palace', 'Arcade Inn', 'Voyager Hotel',
          'Palm Residence', 'Oasis Hotel', 'Grand ${city.cityEn}', 'Traveler House'];
  final areas = app.isAr
      ? ['مركز المدينة', 'قرب المطار', 'الحي القديم', 'الواجهة البحرية', 'حي الأعمال']
      : ['City center', 'Near airport', 'Old town', 'Waterfront', 'Business district'];
  final perks = app.isAr
      ? ['إفطار مجاني', 'واي فاي', 'مسبح', 'موقف سيارات', 'إلغاء مجاني', 'نقل من المطار']
      : ['Free breakfast', 'Wi-Fi', 'Pool', 'Parking', 'Free cancellation', 'Airport shuttle'];
  const tints = [0xFF1D3F65, 0xFF5C92C1, 0xFFA3915F, 0xFF2E6F73, 0xFF7A5C8E];
  return [
    for (var i = 0; i < names.length; i++)
      Hotel(
        names[i],
        areas[r.nextInt(areas.length)],
        3 + r.nextInt(3),
        7.2 + r.nextInt(26) / 10,
        (45 + r.nextInt(190)) * 1000,
        ([...perks]..shuffle(r)).take(3).toList(),
        tints[i % tints.length],
      )
  ]..sort((a, b) => a.price.compareTo(b.price));
}

// ---------------------------------------------------------------------- eSIM

class EsimPlan {
  const EsimPlan(this.gb, this.days, this.factor);
  final int gb, days;
  final double factor;
}

const esimPlans = [
  EsimPlan(1, 7, 1),
  EsimPlan(3, 15, 2.2),
  EsimPlan(5, 30, 3.2),
  EsimPlan(10, 30, 5),
  EsimPlan(20, 30, 8),
];

class EsimItem {
  const EsimItem(this.flag, this.ar, this.en, this.from, this.note);
  final String flag, ar, en, note;
  final int from;
  String get name => t(ar, en);
}

EsimItem _c(String code, int from) {
  final c = countryOf(code);
  return EsimItem(c.flag, c.ar, c.en, from, '');
}

final esimLocal = [
  _c('TR', 2500), _c('OM', 3500), _c('SA', 4500), _c('AE', 4000),
  _c('EG', 3000), _c('JO', 4500), _c('LB', 5500), _c('IR', 5000),
  _c('QA', 5000), _c('KW', 5500), _c('MY', 3000), _c('TH', 3000),
  _c('AZ', 4000), _c('GE', 3500), _c('DE', 4500), _c('GB', 4500),
  _c('FR', 4500), _c('US', 5000),
];
final esimPopular = [
  _c('TR', 2500), _c('OM', 3500), _c('SA', 4500), _c('TH', 3000),
  _c('AE', 4000), _c('EG', 3000),
];
const esimRegional = [
  EsimItem('🌍', 'الشرق الأوسط', 'Middle East', 9000, '12'),
  EsimItem('🌏', 'آسيا', 'Asia', 8000, '18'),
  EsimItem('🇪🇺', 'أوروبا', 'Europe', 7000, '39'),
  EsimItem('🌍', 'أفريقيا', 'Africa', 14000, '25'),
  EsimItem('🌎', 'الأمريكيتان', 'Americas', 12000, '20'),
];
const esimGlobal = [
  EsimItem('🌐', 'عالمي', 'Global', 2000, '120'),
  EsimItem('🌐', 'عالمي بلس', 'Global Plus', 6000, '150'),
];

const esimFaq = [
  ['هل يدعم هاتفي شريحة eSIM؟', 'Does my phone support eSIM?',
    'معظم الهواتف الحديثة تدعمها. تأكد من إعدادات الهاتف: الشبكة ← إضافة eSIM، أو اطلب *#06# وابحث عن رقم EID.',
    'Most recent phones do. Check Settings → Network → Add eSIM, or dial *#06# and look for an EID number.'],
  ['متى تبدأ الشريحة بالعمل؟', 'When does my eSIM actually start working?',
    'تبدأ مدة الباقة عند أول اتصال بشبكة في بلد الوجهة، وليس عند الشراء.',
    'The validity period starts on the first connection to a network at your destination, not at purchase.'],
  ['أين أجد الشريحة بعد الشراء؟', 'Where do I find my eSIM after I buy it?',
    'تظهر في تبويب «رحلاتي» ← eSIM مع رمز QR وتعليمات التفعيل.',
    'It appears under My Trips → eSIM with the QR code and activation steps.'],
  ['هل أستطيع إجراء المكالمات أو إرسال الرسائل؟', 'Can I use my eSIM to make calls or send texts?',
    'الباقات للبيانات فقط. يمكنك الاتصال عبر تطبيقات الإنترنت مثل واتساب.',
    'Plans are data only. You can call through internet apps such as WhatsApp.'],
];

// ---------------------------------------------------------------------- visa

class VisaOffer {
  const VisaOffer(this.country, this.typeAr, this.typeEn, this.days, this.price,
      this.stay);
  final String country, typeAr, typeEn;
  final int days, price, stay;
  String get type => t(typeAr, typeEn);
}

const visaOffers = [
  VisaOffer('EG', 'فيزا إلكترونية', 'E-Visa', 2, 143000, 30),
  VisaOffer('JO', 'فيزا سياحية', 'Tourist visa', 3, 110000, 30),
  VisaOffer('TR', 'فيزا إلكترونية', 'E-Visa', 1, 125000, 30),
  VisaOffer('AE', 'فيزا سياحية', 'Tourist visa', 3, 185000, 30),
  VisaOffer('IR', 'فيزا زيارة', 'Visit visa', 4, 65000, 30),
  VisaOffer('MY', 'فيزا إلكترونية', 'E-Visa', 5, 95000, 30),
  VisaOffer('AZ', 'فيزا إلكترونية', 'E-Visa', 3, 55000, 30),
  VisaOffer('TH', 'فيزا سياحية', 'Tourist visa', 7, 120000, 60),
  VisaOffer('IN', 'فيزا إلكترونية', 'E-Visa', 4, 80000, 30),
  VisaOffer('SA', 'فيزا عمرة', 'Umrah visa', 3, 210000, 90),
];
