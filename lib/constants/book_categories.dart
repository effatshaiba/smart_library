import 'package:flutter/material.dart';

class BookCategoryInfo {
  final String name;
  final String description;
  final IconData icon;

  const BookCategoryInfo({
    required this.name,
    required this.description,
    required this.icon,
  });
}

class BookCategories {
  static const List<BookCategoryInfo> items = [
    BookCategoryInfo(
      name: 'Literature',
      description: 'Novels, stories, poetry, and other literary books.',
      icon: Icons.auto_stories_outlined,
    ),
    BookCategoryInfo(
      name: 'Academic',
      description:
          'All Engineering, CSE, School, College, University, and educational textbooks.',
      icon: Icons.school_outlined,
    ),
    BookCategoryInfo(
      name: 'History',
      description: 'World History, Bangladesh History, and historical books.',
      icon: Icons.history_edu_outlined,
    ),
    BookCategoryInfo(
      name: 'Science',
      description:
          'Physics, Chemistry, Biology, Mathematics, and other science-related books.',
      icon: Icons.science_outlined,
    ),
    BookCategoryInfo(
      name: 'Business',
      description:
          'Management, Accounting, Finance, Marketing, and Business-related books.',
      icon: Icons.business_center_outlined,
    ),
    BookCategoryInfo(
      name: 'Health',
      description: 'Medical, Healthcare, Nutrition, and Health-related books.',
      icon: Icons.health_and_safety_outlined,
    ),
  ];

  static final List<String> names =
      items.map((category) => category.name).toList(growable: false);

  /// Returns the canonical category name if [rawCategory] matches one of the
  /// 6 standard categories exactly (case-insensitive, trimmed), or null.
  static String? matchStandardCategory(Object? rawCategory) {
    final clean = (rawCategory ?? '').toString().trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final category in items) {
      if (category.name.toLowerCase() == clean) {
        return category.name;
      }
    }
    return null;
  }

  /// Exact category filter comparison (case-insensitive, trimmed) with no
  /// substring matching.
  static bool matchesFilter(Object? bookCategory, String? selectedCategory) {
    if (selectedCategory == null || selectedCategory.trim().isEmpty) {
      return true;
    }
    final cleanBook = (bookCategory ?? '').toString().trim().toLowerCase();
    final cleanSelected = selectedCategory.trim().toLowerCase();
    return cleanBook == cleanSelected;
  }
}
