import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/friend_ride/domain/services/friend_phone.dart';

void main() {
  test('accepts DDD 55 without confusing it with the country code', () {
    expect(brazilianFriendPhone('(55) 91234-5678'), '55912345678');
    expect(brazilianFriendPhone('+55 (55) 91234-5678'), '55912345678');
    expect(brazilianFriendPhone('55 55 91234-5678'), '55912345678');
    expect(brazilianFriendPhone('(81) 3123-4567'), '8131234567');
  });

  test('refuses incomplete numbers and unsupported country codes', () {
    expect(brazilianFriendPhone('91234-5678'), isNull);
    expect(brazilianFriendPhone('+1 (234) 555-0110'), isNull);
    expect(brazilianFriendPhone('abc (55) 91234-5678'), isNull);
  });
}
