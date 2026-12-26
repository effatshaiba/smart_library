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
  static final List<BookCategoryInfo> items = [
    const BookCategoryInfo(
      name: 'Literature',
      description: 'Novels, stories, poetry, and other literary books.',
      icon: Icons.auto_stories_outlined,
    ),
    const BookCategoryInfo(
      name: 'Academic',
      description:
          'All Engineering, CSE, School, College, University, and educational textbooks.',
      icon: Icons.school_outlined,
    ),
    const BookCategoryInfo(
      name: 'History',
      description: 'World History, Bangladesh History, and historical books.',
      icon: Icons.history_edu_outlined,
    ),
    const BookCategoryInfo(
      name: 'Science',
      description:
          'Physics, Chemistry, Biology, Mathematics, and other science-related books.',
      icon: Icons.science_outlined,
    ),
    const BookCategoryInfo(
      name: 'Business',
      description:
          'Management, Accounting, Finance, Marketing, and Business-related books.',
      icon: Icons.business_center_outlined,
    ),
    const BookCategoryInfo(
      name: 'Health',
      description: 'Medical, Healthcare, Nutrition, and Health-related books.',
      icon: Icons.health_and_safety_outlined,
    ),
  ];

  static List<String> get names =>
      items.map((category) => category.name).toList(growable: false);

  /// Adds a custom category if one with the same name doesn't already exist.
  static bool addCategory(String name, {String description = ''}) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return false;
    final exists = items.any(
      (c) => c.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (exists) return false;
    items.add(
      BookCategoryInfo(
        name: cleanName,
        description: description.trim().isNotEmpty
            ? description.trim()
            : 'Books in the $cleanName category.',
        icon: Icons.category_outlined,
      ),
    );
    return true;
  }

  /// Updates an existing category's name and/or description.
  static bool updateCategory(
    String oldName, {
    required String newName,
    String description = '',
  }) {
    final cleanNew = newName.trim();
    if (cleanNew.isEmpty) return false;
    final idx = items.indexWhere(
      (c) => c.name.toLowerCase() == oldName.trim().toLowerCase(),
    );
    if (idx == -1) return false;

    final duplicate = items.asMap().entries.any(
      (e) => e.key != idx && e.value.name.toLowerCase() == cleanNew.toLowerCase(),
    );
    if (duplicate) return false;

    final existing = items[idx];
    items[idx] = BookCategoryInfo(
      name: cleanNew,
      description: description.trim().isNotEmpty
          ? description.trim()
          : 'Books in the $cleanNew category.',
      icon: existing.icon,
    );
    return true;
  }

  /// Removes a category by name.
  static void removeCategory(String name) {
    items.removeWhere(
      (c) => c.name.toLowerCase() == name.trim().toLowerCase(),
    );
  }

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
