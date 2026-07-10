import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/stats/reading_time.dart';

void main() {
  test('timeToRead: 40 pages/hour, half-hour rounding, ≈ always', () {
    expect(timeToRead(null), isNull);
    expect(timeToRead(0), isNull);
    expect(timeToRead(-5), isNull);
    expect(timeToRead(20), '≈ 30m');
    expect(timeToRead(2), '≈ 5m'); // floor so it never says "0m"
    expect(timeToRead(40), '≈ 1h');
    expect(timeToRead(48), '≈ 1h'); // 72m → nearest block
    expect(timeToRead(60), '≈ 1h 30m'); // 90m
    expect(timeToRead(80), '≈ 2h');
    expect(timeToRead(848), '≈ 21h'); // the doorstopper
  });

  test('timeLeft: remaining pages at the same pace', () {
    expect(timeLeft(pageCount: null, pagesLogged: 50), isNull);
    expect(timeLeft(pageCount: 0, pagesLogged: 0), isNull);
    expect(timeLeft(pageCount: 300, pagesLogged: 300), isNull); // done
    expect(timeLeft(pageCount: 300, pagesLogged: 400), isNull); // overshot
    expect(timeLeft(pageCount: 100, pagesLogged: 60), '≈ 1h left');
    expect(timeLeft(pageCount: 336, pagesLogged: 0), '≈ 8h 30m left');
  });
}
