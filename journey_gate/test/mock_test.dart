import 'package:flutter_test/flutter_test.dart';
import 'package:journey_gate/data/mock.dart';
import 'package:journey_gate/data/places.dart';

void main() {
  final day = DateTime(2026, 12, 31);

  test('the same search always returns the same flights', () {
    final a = genFlights('BGW', 'DAM', day);
    final b = genFlights('BGW', 'DAM', day);
    expect(a, isNotEmpty);
    expect(a.map((f) => '${f.number}${f.price}'),
        b.map((f) => '${f.number}${f.price}'));
  });

  test('flights are sorted by price and never stop at their own ends', () {
    for (final to in ['IST', 'NJF', 'LHR', 'KUL']) {
      final list = genFlights('BGW', to, day);
      for (var i = 1; i < list.length; i++) {
        expect(list[i].price, greaterThanOrEqualTo(list[i - 1].price));
      }
      for (final f in list) {
        expect(f.via, isNot(anyOf('BGW', to)));
        if (f.via != null) airportOf(f.via!);
      }
    }
  });

  test('same origin and destination has no flights', () {
    expect(genFlights('BGW', 'BGW', day), isEmpty);
  });

  test('every airport belongs to a known country', () {
    for (final a in airports) {
      countryOf(a.country);
    }
  });
}
