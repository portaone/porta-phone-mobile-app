import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/extensions/extensions.dart';

void main() {
  test('.initialism takes at most three initials, trims spaces and keeps emoji', () {
    expect('Aaa Bbb Ccc Ddd'.initialism, 'ABC');
    expect('Aaa Bbb Ccc'.initialism, 'ABC');
    expect('Aaa Bbb'.initialism, 'AB');
    expect('Aaa'.initialism, 'A');
    expect('  Aaa Bbb   Ccc Ddd  '.initialism, 'ABC');
    expect('  Aaa  Bbb   '.initialism, 'AB');
    expect(' Aaa '.initialism, 'A');
    expect('   '.initialism, '');
    expect('⭐️'.initialism, '⭐️');
    expect('❤️'.initialism, '❤️');
    expect('  ⭐  '.initialism, '⭐');
    expect('  ❤️  '.initialism, '❤️');
    expect('  ⭐  ❤️ '.initialism, '⭐❤️');
    expect('  ⭐️❤️ '.initialism, '⭐️');
  });
}
