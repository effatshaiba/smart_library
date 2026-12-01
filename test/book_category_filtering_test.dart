import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/add_book.dart';
import 'package:smart_library/book_catalog_admin.dart';
import 'package:smart_library/constants/book_categories.dart';

void main() {
  group('BookCategories', () {
    test('contains exactly the 6 required categories', () {
      expect(
        BookCategories.names,
        [
          'Literature',
          'Academic',
          'History',
          'Science',
          'Business',
          'Health',
        ],
      );
    });

    test('matchesFilter uses exact matching without substring leaks', () {
      expect(BookCategories.matchesFilter('Literature', 'Literature'), isTrue);
      expect(BookCategories.matchesFilter(' literature ', 'Literature'), isTrue);
      expect(BookCategories.matchesFilter('Science', 'Science'), isTrue);
      expect(
        BookCategories.matchesFilter('Computer Science', 'Science'),
        isFalse,
      );
      expect(
        BookCategories.matchesFilter('Art History', 'History'),
        isFalse,
      );
      expect(BookCategories.matchesFilter('Other', null), isTrue);
      expect(BookCategories.matchesFilter('Other', 'Literature'), isFalse);
    });
  });

  group('BookCatalogScreen Category Filtering & Actions', () {
    final sampleBooks = <Map<String, dynamic>>[
      {
        'id': 1,
        'title': 'Satkahon',
        'author': 'Samaresh Majumdar',
        'category': 'Literature',
        'shelf_number': 'BH-CD-03',
        'total_copies': 2,
        'available_copies': 2,
        'circulation': 0,
      },
      {
        'id': 2,
        'title': 'Database Systems',
        'author': 'Elmasri',
        'category': 'Academic',
        'shelf_number': 'CS-A1-01',
        'total_copies': 4,
        'available_copies': 4,
        'circulation': 0,
      },
      {
        'id': 3,
        'title': 'Quantum Physics',
        'author': 'Griffiths',
        'category': 'Science',
        'shelf_number': 'SC-B1-02',
        'total_copies': 3,
        'available_copies': 3,
        'circulation': 0,
      },
      {
        'id': 4,
        'title': 'Computer Science Guide',
        'author': 'Legacy Author',
        'category': 'Computer Science',
        'shelf_number': 'LG-01',
        'total_copies': 1,
        'available_copies': 1,
        'circulation': 0,
      },
      {
        'id': 5,
        'title': 'Legacy Misc Book',
        'author': 'Sumaiya Shobnom',
        'category': 'Other',
        'shelf_number': 'OT-01',
        'total_copies': 5,
        'available_copies': 5,
        'circulation': 0,
      },
    ];

    testWidgets(
        'Categories chip opens 6-category sheet, filters accurately, combines with search, and resets on All Books',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BookCatalogScreen(
            fetchBooks: () async => sampleBooks,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially All Books shows all 5 books including legacy category records.
      expect(find.text('Satkahon'), findsOneWidget);
      expect(find.text('Database Systems'), findsOneWidget);
      expect(find.text('Quantum Physics'), findsOneWidget);
      expect(find.text('Computer Science Guide'), findsOneWidget);
      expect(find.text('Legacy Misc Book'), findsOneWidget);

      // Tap Categories chip.
      await tester.tap(find.text('Categories'));
      await tester.pumpAndSettle();

      // Verify bottom sheet shows all 6 categories.
      expect(find.text('Select Book Category'), findsOneWidget);
      for (final name in BookCategories.names) {
        expect(find.text(name), findsOneWidget);
      }

      // Select Science — must match 'Science' and NOT 'Computer Science'.
      await tester.tap(find.text('Science'));
      await tester.pumpAndSettle();

      expect(find.text('Select Book Category'), findsNothing);
      expect(find.text('Categories: Science'), findsOneWidget);
      expect(find.text('Quantum Physics'), findsOneWidget);
      expect(find.text('Satkahon'), findsNothing);
      expect(find.text('Database Systems'), findsNothing);
      expect(find.text('Computer Science Guide'), findsNothing);
      expect(find.text('Legacy Misc Book'), findsNothing);

      // Switch to Literature via the active Categories chip.
      await tester.tap(find.text('Categories: Science'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Literature'));
      await tester.pumpAndSettle();

      expect(find.text('Categories: Literature'), findsOneWidget);
      expect(find.text('Satkahon'), findsOneWidget);
      expect(find.text('Quantum Physics'), findsNothing);

      // Search within Literature category.
      await tester.enterText(find.byType(TextField), 'Nonexistent');
      await tester.pumpAndSettle();
      expect(find.text('Satkahon'), findsNothing);
      expect(find.text('No books found'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Satkahon');
      await tester.pumpAndSettle();
      expect(find.text('Samaresh Majumdar'), findsOneWidget);

      // Clear search and tap All Books to reset category filter.
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Books'));
      await tester.pumpAndSettle();

      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Satkahon'), findsOneWidget);
      expect(find.text('Legacy Misc Book'), findsOneWidget);
    });

    testWidgets('Delete button on book card confirms and deletes book',
        (WidgetTester tester) async {
      dynamic deletedId;
      var books = List<Map<String, dynamic>>.from(sampleBooks.take(2));

      await tester.pumpWidget(
        MaterialApp(
          home: BookCatalogScreen(
            fetchBooks: () async => books,
            deleteBook: (id) async {
              deletedId = id;
              books = books.where((b) => b['id'] != id).toList();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Delete').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').first);
      await tester.pumpAndSettle();

      expect(find.text('Delete Book'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(deletedId, 1);
      expect(find.text('Satkahon'), findsNothing);
      expect(find.text('Database Systems'), findsOneWidget);
    });
  });

  group('AddBookScreen Category Dropdown, Edit & Delete', () {
    testWidgets('Add mode saves selected category from the 6 categories',
        (WidgetTester tester) async {
      Map<String, dynamic>? savedBook;

      await tester.pumpWidget(
        MaterialApp(
          home: AddBookScreen(
            onSave: (data) async {
              savedBook = data;
            },
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter book title'),
        'Principles of Economics',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter author name'),
        'Mankiw',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. CS-B2-04'),
        'BUS-01',
      );

      // Open category dropdown and verify all 6 categories exist.
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<String>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      for (final name in BookCategories.names) {
        expect(find.text(name), findsWidgets);
      }

      await tester.tap(find.text('Business').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save Book'));
      await tester.tap(find.text('Save Book'));
      await tester.pumpAndSettle();

      expect(savedBook, isNotNull);
      expect(savedBook!['category'], 'Business');
      expect(savedBook!['title'], 'Principles of Economics');
    });

    testWidgets(
        'Edit mode pre-fills category, handles legacy category, updates, and supports Delete',
        (WidgetTester tester) async {
      Map<String, dynamic>? updatedPayload;
      dynamic updatedId;
      dynamic deletedId;

      await tester.pumpWidget(
        MaterialApp(
          home: AddBookScreen(
            initialBook: const {
              'id': 42,
              'title': 'Legacy Book',
              'author': 'Author X',
              'category': 'Other',
              'total_copies': 3,
              'circulation': 1,
              'shelf_number': 'SH-09',
            },
            onUpdate: (id, data) async {
              updatedId = id;
              updatedPayload = data;
            },
            onDelete: (id) async {
              deletedId = id;
            },
          ),
        ),
      );

      expect(find.text('Edit Book'), findsOneWidget);
      expect(
        find.textContaining('Existing category: "Other"'),
        findsOneWidget,
      );
      expect(find.text('Delete Book'), findsOneWidget);

      // Select a standard category and update.
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<String>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Health').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Update Book'));
      await tester.tap(find.text('Update Book'));
      await tester.pumpAndSettle();

      expect(updatedId, 42);
      expect(updatedPayload, isNotNull);
      expect(updatedPayload!['category'], 'Health');
      expect(updatedPayload!['available_copies'], 2);
      expect(updatedPayload!['circulation'], 1);
    });

    testWidgets('Edit mode Delete Book button confirms and calls onDelete',
        (WidgetTester tester) async {
      dynamic deletedId;

      await tester.pumpWidget(
        MaterialApp(
          home: AddBookScreen(
            initialBook: const {
              'id': 42,
              'title': 'Legacy Book',
              'author': 'Author X',
              'category': 'History',
              'total_copies': 3,
              'circulation': 0,
              'shelf_number': 'SH-09',
            },
            onDelete: (id) async {
              deletedId = id;
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text('Delete Book'));
      await tester.tap(find.text('Delete Book'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(deletedId, 42);
    });
  });
}
