import 'package:finbud/utils/categories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CategoryInfo lookups', () {
    test('built-in categories return their configured icons', () {
      expect(CategoryInfo.iconFor('Groceries'), Icons.shopping_basket_outlined);
      expect(CategoryInfo.iconFor('Rent'), Icons.house_outlined);
      expect(CategoryInfo.iconFor('Transport'), Icons.directions_car_outlined);
      expect(CategoryInfo.iconFor('Splitwise'), Icons.group_outlined);
    });

    test('unknown or null category names fall back to the generic label icon', () {
      expect(CategoryInfo.iconFor('Decoration'), Icons.label_outline);
      expect(CategoryInfo.iconFor('Zebra stuff'), Icons.label_outline);
      expect(CategoryInfo.iconFor(null), Icons.label_outline);
    });

    test('byName returns null for unknown names and colorFor falls back', () {
      expect(CategoryInfo.byName('Unknown'), isNull);
      expect(CategoryInfo.byName(null), isNull);
      expect(CategoryInfo.colorFor('Unknown'), const Color(0xFF8A8F98));
      expect(CategoryInfo.colorFor('Groceries'), const Color(0xFF2E9E6B));
    });
  });
}
