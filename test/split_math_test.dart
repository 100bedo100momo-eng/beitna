import 'package:baytna/core/ledger/split_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('equal split distributes the remainder deterministically', () {
    final splits = allocateEqually(101, ['b', 'a', 'c']);
    expect(splits.length, 3);
    expect(splits.fold<int>(0, (sum, item) => sum + item.amountMinor), 101);
    // الفئة «a» تأتي أولًا بعد الترتيب، وتحصل على الكلمة الإضافية.
    expect(splits.map((item) => item.categoryId).toList(), ['a', 'b', 'c']);
    expect(splits.first.amountMinor, 34);
    expect(splits[1].amountMinor, 34);
    expect(splits[2].amountMinor, 33);
  });

  test('weighted split keeps the total exact', () {
    final splits = allocateByWeights(100, [
      const WeightedCategory(categoryId: 'a', weight: 3),
      const WeightedCategory(categoryId: 'b', weight: 1),
    ]);
    expect(splits.firstWhere((item) => item.categoryId == 'a').amountMinor, 75);
    expect(splits.firstWhere((item) => item.categoryId == 'b').amountMinor, 25);
  });

  test('weighted split of 101 keeps the total exact', () {
    final splits = allocateByWeights(101, [
      const WeightedCategory(categoryId: 'a', weight: 3),
      const WeightedCategory(categoryId: 'b', weight: 1),
    ]);
    expect(splits.fold<int>(0, (sum, item) => sum + item.amountMinor), 101);
    expect(splits.firstWhere((item) => item.categoryId == 'a').amountMinor, 76);
    expect(splits.firstWhere((item) => item.categoryId == 'b').amountMinor, 25);
  });

  test('rejects weights that are not positive', () {
    expect(
      () => allocateByWeights(100, const [WeightedCategory(categoryId: 'a', weight: 0)]),
      throwsArgumentError,
    );
  });

  test('validation catches sums that do not match', () {
    expect(
      () => assertSplitsValid(
        const [Split(categoryId: 'a', amountMinor: 60)],
        100,
        const {'a'},
      ),
      throwsArgumentError,
    );
    expect(
      () => assertSplitsValid(
        const [Split(categoryId: 'a', amountMinor: 50), Split(categoryId: 'b', amountMinor: 50)],
        100,
        const {'a', 'b'},
      ),
      returnsNormally,
    );
  });
}
