import 'package:appcraft_test_bundle_flutter/src/bundle/plan.dart';
import 'package:test/test.dart';

import '../integration/support/project.dart';

void main() {
  test(
    'only a synchronous top-level main without arguments can be grouped',
    () {
      final project = Project();
      for (final (source, reason) in [
        ('void main() {}', null),
        ('void register() {} main() => register();', null),
        (
          'Future<void> registerAsync() async {} main() => registerAsync();',
          'incompatibleMain',
        ),
        ('main() => imported();', 'incompatibleMain'),
        ('void /* comment */ main() { print("}"); }', null),
        ('// void main() {}', 'incompatibleMain'),
        ('/* /* nested */ void main() {} */', 'incompatibleMain'),
        ('const text = "void main() {}";', 'incompatibleMain'),
        (r'''const text = "${{'key': 'main() {}'}}";''', 'incompatibleMain'),
        ('void main() { /* unclosed', 'incompatibleMain'),
        ('void main() { "unclosed', 'incompatibleMain'),
        ('class Nested { void main() {} }', 'incompatibleMain'),
        ('void outer() { void main() {} }', 'incompatibleMain'),
        ('void main(List<String> args) {}', 'incompatibleMain'),
        ('Future<void> main() async {}', 'incompatibleMain'),
        ('void main() async {}', 'incompatibleMain'),
      ]) {
        project.write(price, source);
        expect(planFile(project.root, price).reason, reason, reason: source);
      }
    },
  );

  test('preserves supported library annotations and ignores lookalikes', () {
    final project = Project()
      ..write(price, r'''
// @Skip("comment")
@Tags(['catalog', 'flutter'])
@Timeout(Duration(seconds: 8))
@Skip('separate environment')
@TestOn('vm')
library;

const text = "@Timeout(Duration(days: 1))";
void main() {}
''');

    final plan = planFile(project.root, price);
    expect(plan.reason, isNull);
    expect(
      plan.arguments.keys,
      unorderedEquals(['tags', 'timeout', 'skip', 'testOn']),
    );
    expect(
      plan.arguments['tags'],
      allOf(contains('catalog'), contains('flutter')),
    );
    expect(plan.arguments['timeout'], contains('8'));
    expect(plan.arguments['skip'], contains('separate environment'));
    expect(plan.arguments['testOn'], contains('vm'));
  });

  test(
    'does not copy arbitrary expressions or unknown metadata into a bundle',
    () {
      final project = Project();
      for (final annotation in [
        '@Tags(sharedTags)',
        '@Timeout(customTimeout)',
        '@Retry(2)',
        '@Skip() @Skip()',
        '@Timeout.factor(multiplier)',
        '@Timeout(Duration(seconds: imported))',
        r"@Skip('$reason')",
        "@TestOn(platform)",
      ]) {
        project.write(price, '$annotation\nlibrary;\nvoid main() {}');
        expect(
          planFile(project.root, price).reason,
          'incompatibleAnnotation',
          reason: annotation,
        );
      }
    },
  );

  test('isolates nested configuration and direct comparator replacement', () {
    final project = Project()
      ..write('$catalog/flutter_test_config.dart', '')
      ..write(price, 'void main() { goldenFileComparator = custom; }');
    for (final path in [price, title]) {
      expect(
        planFile(project.root, path).reason,
        'incompatibleConfig',
        reason: path,
      );
    }
  });
}
