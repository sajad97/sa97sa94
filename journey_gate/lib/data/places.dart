import '../core/app.dart';

class Region {
  const Region(this.id, this.ar, this.en);
  final String id, ar, en;
  String get name => t(ar, en);
}

const regions = [
  Region('me', 'الشرق الأوسط', 'Middle East'),
  Region('asia', 'آسيا', 'Asia'),
  Region('africa', 'أفريقيا', 'Africa'),
  Region('europe', 'أوروبا', 'Europe'),
  Region('na', 'أمريكا الشمالية', 'North America'),
  Region('sa', 'أمريكا الجنوبية', 'South America'),
  Region('oc', 'أوقيانوسيا', 'Oceania'),
];

class Country {
  const Country(this.code, this.ar, this.en, this.region);
  final String code, ar, en, region;
  String get name => t(ar, en);

  /// Flag emoji built from the ISO code.
  String get flag => String.fromCharCodes(
      code.codeUnits.map((c) => 0x1F1E6 + c - 0x41));
}

const countries = [
  Country('IQ', 'العراق', 'Iraq', 'me'),
  Country('TR', 'تركيا', 'Turkey', 'me'),
  Country('IR', 'إيران', 'Iran', 'me'),
  Country('AE', 'الإمارات', 'UAE', 'me'),
  Country('SA', 'السعودية', 'Saudi Arabia', 'me'),
  Country('JO', 'الأردن', 'Jordan', 'me'),
  Country('LB', 'لبنان', 'Lebanon', 'me'),
  Country('SY', 'سوريا', 'Syria', 'me'),
  Country('EG', 'مصر', 'Egypt', 'me'),
  Country('QA', 'قطر', 'Qatar', 'me'),
  Country('KW', 'الكويت', 'Kuwait', 'me'),
  Country('BH', 'البحرين', 'Bahrain', 'me'),
  Country('OM', 'عُمان', 'Oman', 'me'),
  Country('MY', 'ماليزيا', 'Malaysia', 'asia'),
  Country('TH', 'تايلاند', 'Thailand', 'asia'),
  Country('IN', 'الهند', 'India', 'asia'),
  Country('AZ', 'أذربيجان', 'Azerbaijan', 'asia'),
  Country('GE', 'جورجيا', 'Georgia', 'asia'),
  Country('CN', 'الصين', 'China', 'asia'),
  Country('PK', 'باكستان', 'Pakistan', 'asia'),
  Country('TN', 'تونس', 'Tunisia', 'africa'),
  Country('MA', 'المغرب', 'Morocco', 'africa'),
  Country('ET', 'إثيوبيا', 'Ethiopia', 'africa'),
  Country('DE', 'ألمانيا', 'Germany', 'europe'),
  Country('GB', 'بريطانيا', 'United Kingdom', 'europe'),
  Country('FR', 'فرنسا', 'France', 'europe'),
  Country('SE', 'السويد', 'Sweden', 'europe'),
  Country('NL', 'هولندا', 'Netherlands', 'europe'),
  Country('IT', 'إيطاليا', 'Italy', 'europe'),
  Country('RU', 'روسيا', 'Russia', 'europe'),
  Country('US', 'الولايات المتحدة', 'United States', 'na'),
  Country('CA', 'كندا', 'Canada', 'na'),
  Country('BR', 'البرازيل', 'Brazil', 'sa'),
  Country('AU', 'أستراليا', 'Australia', 'oc'),
];

Country countryOf(String code) => countries.firstWhere((c) => c.code == code);

class Airport {
  const Airport(this.code, this.cityAr, this.cityEn, this.airAr, this.airEn,
      this.country);
  final String code, cityAr, cityEn, airAr, airEn, country;
  String get city => t(cityAr, cityEn);
  String get airport => t(airAr, airEn);
}

const airports = [
  Airport('BGW', 'بغداد', 'Baghdad', 'مطار بغداد الدولي', 'Baghdad International Airport', 'IQ'),
  Airport('NJF', 'النجف', 'Najaf', 'مطار النجف الأشرف الدولي', 'Al Najaf International Airport', 'IQ'),
  Airport('EBL', 'أربيل', 'Erbil', 'مطار أربيل الدولي', 'Erbil International Airport', 'IQ'),
  Airport('BSR', 'البصرة', 'Basra', 'مطار البصرة الدولي', 'Basra International Airport', 'IQ'),
  Airport('ISU', 'السليمانية', 'Sulaymaniyah', 'مطار السليمانية الدولي', 'Sulaymaniyah International Airport', 'IQ'),
  Airport('KIK', 'كركوك', 'Kirkuk', 'مطار كركوك الدولي', 'Kirkuk International Airport', 'IQ'),
  Airport('IST', 'إسطنبول', 'Istanbul', 'مطار إسطنبول', 'Istanbul Airport', 'TR'),
  Airport('ESB', 'أنقرة', 'Ankara', 'مطار أنقرة إيسنبوغا', 'Ankara Esenboga Airport', 'TR'),
  Airport('AYT', 'أنطاليا', 'Antalya', 'مطار أنطاليا', 'Antalya Airport', 'TR'),
  Airport('TZX', 'طرابزون', 'Trabzon', 'مطار طرابزون', 'Trabzon Airport', 'TR'),
  Airport('IKA', 'طهران', 'Tehran', 'مطار الإمام الخميني الدولي', 'Imam Khomeini International Airport', 'IR'),
  Airport('MHD', 'مشهد', 'Mashhad', 'مطار مشهد الدولي', 'Mashhad International Airport', 'IR'),
  Airport('DXB', 'دبي', 'Dubai', 'مطار دبي الدولي', 'Dubai International Airport', 'AE'),
  Airport('AUH', 'أبوظبي', 'Abu Dhabi', 'مطار زايد الدولي', 'Zayed International Airport', 'AE'),
  Airport('SHJ', 'الشارقة', 'Sharjah', 'مطار الشارقة الدولي', 'Sharjah International Airport', 'AE'),
  Airport('JED', 'جدة', 'Jeddah', 'مطار الملك عبدالعزيز الدولي', 'King Abdulaziz International Airport', 'SA'),
  Airport('MED', 'المدينة المنورة', 'Medina', 'مطار الأمير محمد بن عبدالعزيز', 'Prince Mohammad bin Abdulaziz Airport', 'SA'),
  Airport('RUH', 'الرياض', 'Riyadh', 'مطار الملك خالد الدولي', 'King Khalid International Airport', 'SA'),
  Airport('AMM', 'عمّان', 'Amman', 'مطار الملكة علياء الدولي', 'Queen Alia International Airport', 'JO'),
  Airport('BEY', 'بيروت', 'Beirut', 'مطار رفيق الحريري الدولي', 'Rafic Hariri International Airport', 'LB'),
  Airport('DAM', 'دمشق', 'Damascus', 'مطار دمشق الدولي', 'Damascus International Airport', 'SY'),
  Airport('CAI', 'القاهرة', 'Cairo', 'مطار القاهرة الدولي', 'Cairo International Airport', 'EG'),
  Airport('DOH', 'الدوحة', 'Doha', 'مطار حمد الدولي', 'Hamad International Airport', 'QA'),
  Airport('KWI', 'الكويت', 'Kuwait City', 'مطار الكويت الدولي', 'Kuwait International Airport', 'KW'),
  Airport('BAH', 'المنامة', 'Manama', 'مطار البحرين الدولي', 'Bahrain International Airport', 'BH'),
  Airport('MCT', 'مسقط', 'Muscat', 'مطار مسقط الدولي', 'Muscat International Airport', 'OM'),
  Airport('KUL', 'كوالالمبور', 'Kuala Lumpur', 'مطار كوالالمبور الدولي', 'Kuala Lumpur International Airport', 'MY'),
  Airport('BKK', 'بانكوك', 'Bangkok', 'مطار سوفارنابومي', 'Suvarnabhumi Airport', 'TH'),
  Airport('DEL', 'نيودلهي', 'New Delhi', 'مطار إنديرا غاندي الدولي', 'Indira Gandhi International Airport', 'IN'),
  Airport('GYD', 'باكو', 'Baku', 'مطار حيدر علييف الدولي', 'Heydar Aliyev International Airport', 'AZ'),
  Airport('TBS', 'تبليسي', 'Tbilisi', 'مطار تبليسي الدولي', 'Tbilisi International Airport', 'GE'),
  Airport('CAN', 'غوانزو', 'Guangzhou', 'مطار غوانزو بايون الدولي', 'Guangzhou Baiyun International Airport', 'CN'),
  Airport('ISB', 'إسلام آباد', 'Islamabad', 'مطار إسلام آباد الدولي', 'Islamabad International Airport', 'PK'),
  Airport('TUN', 'تونس', 'Tunis', 'مطار تونس قرطاج الدولي', 'Tunis Carthage International Airport', 'TN'),
  Airport('CMN', 'الدار البيضاء', 'Casablanca', 'مطار محمد الخامس الدولي', 'Mohammed V International Airport', 'MA'),
  Airport('ADD', 'أديس أبابا', 'Addis Ababa', 'مطار بولي الدولي', 'Bole International Airport', 'ET'),
  Airport('FRA', 'فرانكفورت', 'Frankfurt', 'مطار فرانكفورت', 'Frankfurt Airport', 'DE'),
  Airport('LHR', 'لندن', 'London', 'مطار هيثرو', 'Heathrow Airport', 'GB'),
  Airport('CDG', 'باريس', 'Paris', 'مطار شارل ديغول', 'Charles de Gaulle Airport', 'FR'),
  Airport('ARN', 'ستوكهولم', 'Stockholm', 'مطار أرلاندا', 'Arlanda Airport', 'SE'),
  Airport('AMS', 'أمستردام', 'Amsterdam', 'مطار سخيبول', 'Schiphol Airport', 'NL'),
  Airport('FCO', 'روما', 'Rome', 'مطار فيوميتشينو', 'Fiumicino Airport', 'IT'),
  Airport('SVO', 'موسكو', 'Moscow', 'مطار شيريميتييفو', 'Sheremetyevo Airport', 'RU'),
  Airport('JFK', 'نيويورك', 'New York', 'مطار جون كينيدي الدولي', 'John F. Kennedy International Airport', 'US'),
  Airport('YYZ', 'تورونتو', 'Toronto', 'مطار بيرسون الدولي', 'Pearson International Airport', 'CA'),
  Airport('GRU', 'ساو باولو', 'Sao Paulo', 'مطار غواروليوس الدولي', 'Guarulhos International Airport', 'BR'),
  Airport('SYD', 'سيدني', 'Sydney', 'مطار كينغسفورد سميث', 'Kingsford Smith Airport', 'AU'),
];

Airport airportOf(String code) => airports.firstWhere((a) => a.code == code);

const popularFrom = ['BGW', 'NJF', 'BSR', 'EBL', 'KIK', 'IST'];
const popularTo = ['BGW', 'BSR', 'IST', 'CAI', 'BEY', 'DAM'];
