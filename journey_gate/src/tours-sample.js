// Example tours a new database starts with, so the section is never empty.
// Prices, hotels and dates are samples for the owner to edit or delete.
// weeks: departures, counted in weeks after the first one.

import { PHOTOS } from './tours-photos.js';

const p = (id) => PHOTOS[id] || [];

const INCLUDED = ['تذاكر الطيران ذهاب وعودة', 'الفندق مع الإفطار', 'التنقلات بباص سياحي مكيّف', 'مرشد سياحي يتحدث العربية', 'الاستقبال والتوديع في المطار'];
const INCLUDED_EN = ['Return flights', 'Hotel with breakfast', 'Air-conditioned tour bus', 'Arabic-speaking guide', 'Airport pick-up and drop-off'];
const EXCLUDED = ['وجبات الغداء والعشاء', 'تذاكر دخول الأماكن الاختيارية', 'المصاريف الشخصية'];
const EXCLUDED_EN = ['Lunches and dinners', 'Tickets to optional sights', 'Personal expenses'];
const common = { includes: INCLUDED, includes_en: INCLUDED_EN, excludes: EXCLUDED, excludes_en: EXCLUDED_EN, min: 1 };

export const SAMPLE_TOURS = [
  {
    id: 'istanbul-bursa', kind: 'group', weeks: [0, 2, 4], seats: 40, ...common,
    title: 'كروب إسطنبول وبورصة', title_en: 'Istanbul & Bursa group', place: 'تركيا', place_en: 'Turkey', flag: '🇹🇷',
    from: 'بغداد', from_en: 'Baghdad', days: 7, nights: 6, price: 985000, child: 790000, single: 240000,
    hotel: 'فندق 4 نجوم في منطقة تقسيم', hotel_en: '4-star hotel in Taksim',
    summary: 'أسبوع بين جوامع السلطان أحمد ومضيق البوسفور وجبل أولوداغ، مع وقت حر للتسوق.',
    summary_en: 'A week of Sultanahmet, the Bosphorus and Mount Uludag, with free time to shop.',
    itinerary: ['الوصول إلى إسطنبول | الاستقبال في المطار والتوجه إلى الفندق', 'السلطان أحمد | آيا صوفيا والجامع الأزرق والسوق المسقوف', 'جولة البوسفور | رحلة بالباخرة بين آسيا وأوروبا وبرج غلاطة', 'بورصة | يوم كامل في الجامع الكبير وتلفريك جبل أولوداغ', 'جزيرة الأميرات | رحلة بحرية وجولة في بيوكادا', 'يوم حر | للتسوق في شارع الاستقلال والمولات', 'العودة | التوديع في المطار والعودة إلى بغداد'],
    itinerary_en: ['Arrival in Istanbul | Airport pick-up and hotel check-in', 'Sultanahmet | Hagia Sophia, the Blue Mosque and the Grand Bazaar', 'Bosphorus | A cruise between Asia and Europe, and Galata Tower', 'Bursa | A full day: the Grand Mosque and the Uludag cable car', 'Princes\' Islands | Boat trip and a walk around Buyukada', 'Free day | Shopping on Istiklal Street and in the malls', 'Return | Airport drop-off and the flight home'],
    photos: p('istanbul-bursa'),
  },
  {
    id: 'cappadocia', kind: 'group', weeks: [1, 5], seats: 30, ...common,
    title: 'كروب كبادوكيا وإسطنبول', title_en: 'Cappadocia & Istanbul group', place: 'تركيا', place_en: 'Turkey', flag: '🇹🇷',
    from: 'بغداد', from_en: 'Baghdad', days: 8, nights: 7, price: 1150000, child: 920000, single: 280000,
    hotel: 'فندق كهفي في كبادوكيا وفندق 4 نجوم في إسطنبول', hotel_en: 'Cave hotel in Cappadocia and a 4-star hotel in Istanbul',
    summary: 'شروق الشمس بين المناطيد والوديان الصخرية، ثم أيام في إسطنبول.',
    summary_en: 'Sunrise among the balloons and rock valleys, then days in Istanbul.',
    excludes: ['ركوب المنطاد (اختياري وحسب الطقس)', ...EXCLUDED], excludes_en: ['Balloon ride (optional, weather permitting)', ...EXCLUDED_EN],
    itinerary: ['الوصول إلى إسطنبول | الاستقبال في المطار والتوجه إلى الفندق', 'السلطان أحمد | آيا صوفيا والجامع الأزرق والسوق المسقوف', 'إلى كبادوكيا | رحلة داخلية والوصول إلى الفندق الكهفي', 'وديان كبادوكيا | مشاهدة المناطيد عند الشروق ومتحف غوريمه المفتوح', 'المدن تحت الأرض | ديرنكويو ووادي إهلارا', 'العودة إلى إسطنبول | رحلة داخلية وجولة في البوسفور', 'يوم حر | للتسوق والاستراحة', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Istanbul | Airport pick-up and hotel check-in', 'Sultanahmet | Hagia Sophia, the Blue Mosque and the Grand Bazaar', 'To Cappadocia | Domestic flight and cave hotel check-in', 'Cappadocia valleys | Balloons at sunrise and the Goreme open-air museum', 'Underground cities | Derinkuyu and the Ihlara valley', 'Back to Istanbul | Domestic flight and a Bosphorus cruise', 'Free day | Shopping and rest', 'Return | Airport drop-off'],
    photos: p('cappadocia'),
  },
  {
    id: 'georgia', kind: 'group', weeks: [0, 3], seats: 25, ...common,
    title: 'كروب جورجيا: تبليسي وكازبيجي', title_en: 'Georgia group: Tbilisi & Kazbegi', place: 'جورجيا', place_en: 'Georgia', flag: '🇬🇪',
    from: 'أربيل', from_en: 'Erbil', days: 6, nights: 5, price: 1090000, child: 870000, single: 230000,
    hotel: 'فندق 4 نجوم وسط تبليسي', hotel_en: '4-star hotel in central Tbilisi',
    summary: 'المدينة القديمة وحمّاماتها، وطريق القوقاز إلى جبل كازبيك.',
    summary_en: 'The old town and its baths, and the Caucasus road up to Mount Kazbek.',
    itinerary: ['الوصول إلى تبليسي | الاستقبال والتوجه إلى الفندق', 'تبليسي القديمة | قلعة ناريكالا وجسر السلام والتلفريك', 'كازبيجي | قلعة أنانوري وكنيسة جيرجيتي تحت جبل كازبيك', 'متسخيتا | العاصمة القديمة ودير جفاري', 'يوم حر | للتسوق أو جولة اختيارية', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Tbilisi | Pick-up and hotel check-in', 'Old Tbilisi | Narikala fortress, the Bridge of Peace and the cable car', 'Kazbegi | Ananuri fortress and Gergeti church below Mount Kazbek', 'Mtskheta | The old capital and Jvari monastery', 'Free day | Shopping or an optional tour', 'Return | Airport drop-off'],
    photos: p('georgia'),
  },
  {
    id: 'baku', kind: 'group', weeks: [2, 6], seats: 30, ...common,
    title: 'كروب أذربيجان: باكو وقبالا', title_en: 'Azerbaijan group: Baku & Gabala', place: 'أذربيجان', place_en: 'Azerbaijan', flag: '🇦🇿',
    from: 'بغداد', from_en: 'Baghdad', days: 6, nights: 5, price: 1050000, child: 840000, single: 220000,
    hotel: 'فندق 4 نجوم قرب البوليفارد', hotel_en: '4-star hotel near the Boulevard',
    summary: 'أبراج اللهب والمدينة القديمة على بحر قزوين، ويوم بين جبال قبالا.',
    summary_en: 'The Flame Towers and old city on the Caspian, and a day in the Gabala mountains.',
    itinerary: ['الوصول إلى باكو | الاستقبال والتوجه إلى الفندق', 'باكو | المدينة القديمة وبرج العذراء وأبراج اللهب', 'قبالا | بحيرة نوهور والتلفريك', 'قوبستان | النقوش الصخرية والجبل المشتعل', 'يوم حر | البوليفارد ومركز حيدر علييف', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Baku | Pick-up and hotel check-in', 'Baku | The old city, Maiden Tower and the Flame Towers', 'Gabala | Lake Nohur and the cable car', 'Gobustan | Rock carvings and the burning mountain', 'Free day | The Boulevard and the Heydar Aliyev Center', 'Return | Airport drop-off'],
    photos: p('baku'),
  },
  {
    id: 'dubai', kind: 'trip', ...common, min: 2,
    title: 'رحلة دبي السياحية', title_en: 'Dubai getaway', place: 'الإمارات', place_en: 'UAE', flag: '🇦🇪',
    from: 'بغداد', from_en: 'Baghdad', days: 5, nights: 4, price: 1250000, child: 980000, single: 350000,
    hotel: 'فندق 4 نجوم في دبي', hotel_en: '4-star hotel in Dubai',
    summary: 'برج خليفة وسفاري الصحراء ومارينا دبي، بالتاريخ الذي يناسبك.',
    summary_en: 'Burj Khalifa, a desert safari and Dubai Marina, on the dates you choose.',
    includes: ['تذاكر الطيران ذهاب وعودة', 'الفندق مع الإفطار', 'سفاري الصحراء مع العشاء', 'سيارة خاصة للجولات', 'الاستقبال والتوديع في المطار'],
    includes_en: ['Return flights', 'Hotel with breakfast', 'Desert safari with dinner', 'Private car for the tours', 'Airport pick-up and drop-off'],
    itinerary: ['الوصول إلى دبي | الاستقبال والتوجه إلى الفندق', 'وسط دبي | برج خليفة ودبي مول والنافورة', 'سفاري الصحراء | الكثبان والمخيم والعشاء', 'المارينا والنخلة | جولة بحرية وشاطئ جي بي آر', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Dubai | Pick-up and hotel check-in', 'Downtown | Burj Khalifa, Dubai Mall and the fountain', 'Desert safari | Dunes, camp and dinner', 'Marina & the Palm | A boat tour and JBR beach', 'Return | Airport drop-off'],
    photos: p('dubai'),
  },
  {
    id: 'malaysia', kind: 'trip', ...common, min: 2,
    title: 'رحلة ماليزيا: كوالالمبور ولنكاوي', title_en: 'Malaysia: Kuala Lumpur & Langkawi', place: 'ماليزيا', place_en: 'Malaysia', flag: '🇲🇾',
    from: 'بغداد', from_en: 'Baghdad', days: 9, nights: 8, price: 2150000, child: 1690000, single: 480000,
    hotel: 'فنادق 4 نجوم في كوالالمبور ولنكاوي', hotel_en: '4-star hotels in Kuala Lumpur and Langkawi',
    summary: 'مناسبة للعوائل والعرسان: أبراج بتروناس والمرتفعات وشواطئ لنكاوي.',
    summary_en: 'For families and newlyweds: the Petronas Towers, the highlands and Langkawi beaches.',
    includes: ['تذاكر الطيران الدولية والداخلية', 'الفنادق مع الإفطار', 'سيارة خاصة مع سائق', 'الاستقبال والتوديع في المطار'],
    includes_en: ['International and domestic flights', 'Hotels with breakfast', 'Private car with driver', 'Airport pick-up and drop-off'],
    itinerary: ['الوصول إلى كوالالمبور | الاستقبال والتوجه إلى الفندق', 'كوالالمبور | أبراج بتروناس وبرج المنارة', 'مرتفعات جنتنغ | التلفريك وكهوف باتو في الطريق', 'بوتراجايا | المسجد الوردي والبحيرة', 'إلى لنكاوي | رحلة داخلية والوصول إلى الفندق', 'لنكاوي | التلفريك والجسر المعلّق', 'جولة الجزر | قارب بين الجزر والشواطئ', 'يوم حر | للبحر والتسوق', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Kuala Lumpur | Pick-up and hotel check-in', 'Kuala Lumpur | The Petronas Towers and KL Tower', 'Genting Highlands | The cable car, with Batu Caves on the way', 'Putrajaya | The pink mosque and the lake', 'To Langkawi | Domestic flight and hotel check-in', 'Langkawi | The cable car and the Sky Bridge', 'Island hopping | By boat between islands and beaches', 'Free day | Beach and shopping', 'Return | Airport drop-off'],
    photos: p('malaysia'),
  },
  {
    id: 'egypt', kind: 'trip', ...common, min: 2,
    title: 'رحلة مصر: القاهرة وشرم الشيخ', title_en: 'Egypt: Cairo & Sharm El Sheikh', place: 'مصر', place_en: 'Egypt', flag: '🇪🇬',
    from: 'بغداد', from_en: 'Baghdad', days: 8, nights: 7, price: 1290000, child: 1010000, single: 310000,
    hotel: 'فندق 4 نجوم في القاهرة ومنتجع على البحر في شرم', hotel_en: '4-star hotel in Cairo and a beach resort in Sharm',
    summary: 'الأهرامات وخان الخليلي والنيل، ثم أيام على البحر الأحمر.',
    summary_en: 'The pyramids, Khan el-Khalili and the Nile, then days on the Red Sea.',
    itinerary: ['الوصول إلى القاهرة | الاستقبال والتوجه إلى الفندق', 'الجيزة | الأهرامات وأبو الهول والمتحف', 'القاهرة القديمة | الحسين وخان الخليلي والقلعة', 'إلى شرم الشيخ | الوصول إلى المنتجع', 'رأس محمد | رحلة بحرية وغوص سطحي', 'يوم حر | شاطئ المنتجع وخليج نعمة', 'العودة إلى القاهرة | عشاء على باخرة في النيل', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Cairo | Pick-up and hotel check-in', 'Giza | The pyramids, the Sphinx and the museum', 'Old Cairo | Al-Hussein, Khan el-Khalili and the Citadel', 'To Sharm El Sheikh | Resort check-in', 'Ras Mohammed | A boat trip and snorkelling', 'Free day | The resort beach and Naama Bay', 'Back to Cairo | Dinner on a Nile boat', 'Return | Airport drop-off'],
    photos: p('egypt'),
  },
  {
    id: 'paris', kind: 'trip', ...common, min: 2,
    title: 'رحلة باريس', title_en: 'Paris getaway', place: 'فرنسا', place_en: 'France', flag: '🇫🇷',
    from: 'بغداد', from_en: 'Baghdad', days: 6, nights: 5, price: 2490000, child: 1950000, single: 650000,
    hotel: 'فندق 3 نجوم قريب من المترو', hotel_en: '3-star hotel near the metro',
    summary: 'برج إيفل واللوفر ونهر السين، بالتاريخ الذي يناسبك.',
    summary_en: 'The Eiffel Tower, the Louvre and the Seine, on the dates you choose.',
    excludes: ['رسوم فيزا شنغن', ...EXCLUDED], excludes_en: ['Schengen visa fees', ...EXCLUDED_EN],
    itinerary: ['الوصول إلى باريس | الاستقبال والتوجه إلى الفندق', 'برج إيفل | البرج وساحة تروكاديرو وجولة في نهر السين', 'اللوفر | المتحف وحدائق التويلري والشانزليزيه', 'قصر فرساي | القصر والحدائق', 'يوم حر | للتسوق أو ديزني لاند', 'العودة | التوديع في المطار'],
    itinerary_en: ['Arrival in Paris | Pick-up and hotel check-in', 'Eiffel Tower | The tower, Trocadero and a Seine cruise', 'The Louvre | The museum, the Tuileries and the Champs-Elysees', 'Versailles | The palace and gardens', 'Free day | Shopping or Disneyland', 'Return | Airport drop-off'],
    photos: p('paris'),
  },
];
