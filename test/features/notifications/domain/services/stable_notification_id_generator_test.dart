import 'package:flutter_test/flutter_test.dart';
import 'package:savemate/features/notifications/domain/services/stable_notification_id_generator.dart';

void main() {
  const generator = Fnv1aNotificationIdGenerator();

  ReminderNotificationIdentity identity(String config, String occurrence) =>
      ReminderNotificationIdentity(
        reminderConfigurationId: config,
        occurrenceId: occurrence,
      );

  test(
    'IDs are deterministic and distinguish configurations and occurrences',
    () {
      final first = identity('config', 'occurrence');
      expect(generator.generate(first), generator.generate(first));
      expect(
        generator.generate(first),
        isNot(generator.generate(identity('other', 'occurrence'))),
      );
      expect(
        generator.generate(first),
        isNot(generator.generate(identity('config', 'other'))),
      );
    },
  );

  test('IDs fit plugin integer range and identity payload is unambiguous', () {
    final id = generator.generate(identity('a:b', 'c.d'));
    expect(id, inInclusiveRange(0, 0x7fffffff));
    expect(identity('a:b', 'c.d').value, isNot(identity('a', 'b:c.d').value));
  });
}
