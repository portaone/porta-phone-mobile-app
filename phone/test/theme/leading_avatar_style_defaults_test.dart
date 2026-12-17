import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/theme/factory/styles/styles.dart';
import 'package:webtrit_phone/theme/styles/styles.dart';

void main() {
  final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF1F618F));

  LeadingAvatarStyle resolved(LeadingAvatarStyleConfig? config) {
    final styles = LeadingAvatarStyleFactory(colors, config, null).create();
    return styles.primary!;
  }

  group('leading avatar appearance comes from the app', () {
    test('a theme that says nothing gets the app values', () {
      final style = resolved(null);

      expect(style.radius, 20);
      expect(style.backgroundColor, colors.secondaryContainer);
      expect(style.presenceBadge?.sizeFactor, 0.4);
      expect(style.presenceBadge?.availableColor, colors.tertiary);
      expect(style.presenceBadge?.unavailableColor, colors.onSurfaceVariant);
      expect(style.presenceBadge?.busyColor, colors.error);
      expect(style.presenceBadge?.iconColor, colors.surface);
      expect(style.registeredBadge?.sizeFactor, 0.4);
      expect(style.smartIndicator?.sizeFactor, 0.4);
      expect(style.nameColors?.enabled, isTrue);
    });

    test('a theme that names some values keeps the app values around them', () {
      // One value.
      final sized = resolved(const LeadingAvatarStyleConfig(presenceBadge: PresenceBadgeStyleConfig(sizeFactor: 0.35)));
      expect(sized.presenceBadge?.sizeFactor, 0.35);
      expect(sized.presenceBadge?.availableColor, colors.tertiary);
      expect(sized.radius, 20);
      expect(sized.registeredBadge?.sizeFactor, 0.4);

      // The busy fill on its own.
      final busy = resolved(
        const LeadingAvatarStyleConfig(presenceBadge: PresenceBadgeStyleConfig(busyColor: '#FF3300')),
      );
      expect(busy.presenceBadge?.busyColor, const Color(0xFFFF3300));
      expect(busy.presenceBadge?.availableColor, colors.tertiary);
      expect(busy.presenceBadge?.sizeFactor, 0.4);

      // A block with only colors leaves the size to the app.
      final coloured = resolved(
        const LeadingAvatarStyleConfig(presenceBadge: PresenceBadgeStyleConfig(availableColor: '#FF00FF')),
      );
      expect(coloured.presenceBadge?.availableColor, const Color(0xFFFF00FF));
      expect(coloured.presenceBadge?.sizeFactor, 0.4);
    });

    test('name colors stay on unless the theme turns them off', () {
      expect(resolved(const LeadingAvatarStyleConfig()).nameColors?.enabled, isTrue);
      expect(
        resolved(const LeadingAvatarStyleConfig(nameColors: NameColorsStyleConfig(enabled: false))).nameColors?.enabled,
        isFalse,
      );
    });
  });
}
