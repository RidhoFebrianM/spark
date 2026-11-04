import 'package:flutter_test/flutter_test.dart';
import 'package:spark/features/rooms/domain/room.dart';

void main() {
  String? check({int? min = 1, int? max = 10, int open = 420, int close = 1020, int? setup = 0, int? cleanup = 0}) =>
      roomFormError(
        minCapacity: min,
        maxCapacity: max,
        openMinutes: open,
        closeMinutes: close,
        setupBuffer: setup,
        cleanupBuffer: cleanup,
      );

  test('roomFormError mirrors the rooms check constraints', () {
    expect(check(), isNull);
    expect(check(min: 0), isNotNull);
    expect(check(min: null), isNotNull);
    expect(check(min: 10, max: 9), isNotNull);
    expect(check(min: 10, max: 10), isNull);
    expect(check(open: 600, close: 600), isNotNull);
    expect(check(setup: null), isNotNull);
  });

  test('Room.fromJson reads admin fields with defaults', () {
    final base = {'id': 'r', 'name': 'UBP', 'code': 'UBP', 'min_capacity': 1, 'max_capacity': 50};
    final plain = Room.fromJson(base);
    expect(plain.isActive, isTrue);
    expect(plain.configurationType, 'standalone');
    expect(plain.setupBufferMinutes, 0);

    final full = Room.fromJson({
      ...base,
      'is_active': false,
      'configuration_type': 'full',
      'allow_concurrent_children': true,
      'setup_buffer_minutes': 15,
      'cleanup_buffer_minutes': 10,
      'open_time': '07:30:00',
    });
    expect(full.isActive, isFalse);
    expect(full.allowConcurrentChildren, isTrue);
    expect(full.cleanupBufferMinutes, 10);
    expect(full.openHour, 7.5);
  });
}
