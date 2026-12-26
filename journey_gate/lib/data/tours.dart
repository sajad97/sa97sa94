import '../core/api.dart';
import '../core/app.dart';

class Departure {
  const Departure(this.date, this.seats, this.left);
  final DateTime date;
  final int seats, left;
}

class TourPhoto {
  const TourPhoto(this.url, this.credit, this.link);
  final String url, credit, link;
}

/// A tour the agency runs: a group with fixed departures, or a private trip
/// that starts on any date.
class Tour {
  Tour(this._j)
      : photos = [
          for (final p in (_j['photos'] ?? []) as List)
            TourPhoto('${Api.base}${p['src']}', '${p['credit'] ?? ''}',
                '${p['link'] ?? ''}')
        ],
        departures = [
          for (final d in (_j['departures'] ?? []) as List)
            Departure(DateTime.parse('${d['date']}'), d['seats'], d['left'])
        ];
  final Map<String, dynamic> _j;
  final List<TourPhoto> photos;
  final List<Departure> departures;

  // English is optional in the admin panel; Arabic stands in for it.
  String _text(String k) {
    final en = '${_j['${k}_en'] ?? ''}';
    return !app.isAr && en.isNotEmpty ? en : '${_j[k] ?? ''}';
  }

  List<String> _list(String k) {
    final en = List<String>.from(_j['${k}_en'] ?? []);
    return !app.isAr && en.isNotEmpty ? en : List<String>.from(_j[k] ?? []);
  }

  String get id => _j['id'];
  bool get group => _j['kind'] == 'group';
  String get title => _text('title');
  String get place => _text('place');
  String get from => _text('from');
  String get summary => _text('summary');
  String get hotel => _text('hotel');
  String get flag => '${_j['flag'] ?? ''}';
  int get days => _j['days'];
  int get nights => _j['nights'] ?? 0;
  int get price => _j['price'];
  int get child => _j['child'] ?? price;
  int get single => _j['single'] ?? 0;
  int get min => _j['min'] ?? 1;
  List<String> get includes => _list('includes');
  List<String> get excludes => _list('excludes');

  /// One entry per day: a title and, after "|", its details.
  List<(String, String)> get itinerary => [
        for (final x in _list('itinerary'))
          (x.split('|').first.trim(), x.split('|').skip(1).join('|').trim())
      ];

  String get length => t('$days ${days > 10 ? 'يوماً' : 'أيام'} · $nights ${nights > 10 ? 'ليلة' : 'ليالٍ'}',
      '$days days · $nights nights');
}
