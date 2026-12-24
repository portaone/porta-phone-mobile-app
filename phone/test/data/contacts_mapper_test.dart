import 'package:flutter_test/flutter_test.dart';

import 'package:theme_schema/models/models.dart';
import 'package:webtrit_phone/data/feature_access.dart';
import 'package:webtrit_phone/models/models.dart';

void main() {
  ContactDetailsConfig details(AppConfigContactDetailsActions actions) => ContactsMapper.map(
    AppConfig(
      contacts: AppConfigContacts(details: AppConfigContactDetails(actions: actions)),
    ),
  ).detailsConfig;

  test('a place with no list takes the actions of the app', () {
    final config = details(const AppConfigContactDetailsActions());

    expect(config.appBarActions, {ContactAction.chat});
    expect(config.emailTileActions, {ContactAction.sendEmail});
    expect(config.phoneTileActions, {...ContactAction.values}..remove(ContactAction.chat));
  });

  test('none leaves a place without actions', () {
    final config = details(
      const AppConfigContactDetailsActions(appBar: ['none'], phoneTile: ['none'], emailTile: ['none']),
    );

    expect(config.appBarActions, isEmpty);
    expect(config.phoneTileActions, isEmpty);
    expect(config.emailTileActions, isEmpty);
  });

  // Themes are stored with an empty list where nothing was chosen.
  test('an empty list and unknown words are not a choice', () {
    final config = details(const AppConfigContactDetailsActions(appBar: [], emailTile: ['telepathy']));

    expect(config.appBarActions, {ContactAction.chat});
    expect(config.emailTileActions, {ContactAction.sendEmail});
  });

  test('an action named beside none is still drawn', () {
    final config = details(const AppConfigContactDetailsActions(appBar: ['none', 'chat']));

    expect(config.appBarActions, {ContactAction.chat});
  });
}
